import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/extensions/string_extensions.dart';
import '../../core/helpers/formatters.dart';
import '../../core/helpers/logger.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/firebase_service.dart';
import '../../core/services/local_storage_service.dart';
import '../models/category_model.dart';
import '../models/collection_model.dart';
import '../models/content_model.dart';
import '../models/festival_model.dart';
import 'scripture_repository.dart';
import 'seed_data_source.dart';

/// The single source of scripture for the whole app.
///
/// ## Read strategy — three layers, always in this order
///
/// 1. **Seed** (bundled JSON): guaranteed to exist, guaranteed to be complete.
/// 2. **Hive cache**: everything ever fetched from Firestore, persisted.
/// 3. **Firestore**: the live source, fetched opportunistically.
///
/// A read *never blocks on the network*. It resolves from layers 1+2 merged,
/// returns immediately, and — if the cache is stale and the device is online —
/// kicks off a background refresh that repopulates layer 2 and notifies
/// listeners. This is what makes the app feel instant on a cold start and on a
/// train with no signal.
///
/// Firestore content overrides seed content of the same id, which is how a
/// typo in a bundled verse can be corrected without shipping an app update.
class ContentRepository {
  ContentRepository({
    required this._seed,
    required this._scripture,
    required this._storage,
    required this._firebase,
    required this._connectivity,
  });

  final SeedDataSource _seed;
  final ScriptureRepository _scripture;
  final LocalStorageService _storage;
  final FirebaseService _firebase;
  final ConnectivityService _connectivity;

  /// In-memory merged view. Rebuilt whenever the cache changes; read on every
  /// list, search and detail lookup, so it must stay cheap.
  List<CategoryModel>? _categories;
  List<ContentModel>? _content;
  Map<String, ContentModel>? _contentById;

  /// Fires after a background refresh lands new data, so providers can
  /// invalidate themselves without polling.
  final StreamController<void> _changes = StreamController<void>.broadcast();
  Stream<void> get onChanged => _changes.stream;

  Future<void>? _inFlightRefresh;
  Future<void>? _inFlightFestivals;

  // =====================================================================
  // Public reads
  // =====================================================================

  Future<List<CategoryModel>> getCategories({bool forceRefresh = false}) async {
    await _ensureLoaded();
    if (forceRefresh) {
      await _refreshFromRemote(force: true);
    } else {
      _maybeRefreshInBackground();
    }
    return _categories!;
  }

  Future<CategoryModel?> getCategory(String id) async {
    await _ensureLoaded();
    for (final CategoryModel c in _categories!) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Content for one category, ordered by [ContentModel.order].
  ///
  /// [limit] and [offset] implement the pagination used by the category
  /// screen's lazy list. Paginating in memory rather than by Firestore cursor
  /// is the right call here: the full corpus is small enough to hold, and it
  /// means paging works identically offline.
  Future<List<ContentModel>> getContentByCategory(
    String categoryId, {
    int? limit,
    int offset = 0,
  }) async {
    await _ensureLoaded();
    _maybeRefreshInBackground();

    final List<ContentModel> all = _content!
        .where((ContentModel c) => c.categoryId == categoryId)
        .toList(growable: false);

    if (offset >= all.length) return const <ContentModel>[];
    final int end = limit == null ? all.length : (offset + limit).clamp(0, all.length);
    return all.sublist(offset, end);
  }

  /// Resolves any content id, curated or scripture.
  ///
  /// The in-memory corpus is tried first because it answers instantly and holds
  /// almost every id the app asks about. Only an id it does not recognise falls
  /// through to the scripture repository, which loads the one chapter that
  /// could contain it.
  ///
  /// This single fallback is what lets the reader, favourites, history, audio
  /// and downloads work on a Gita verse without any of them knowing scripture
  /// is loaded differently from everything else.
  Future<ContentModel?> getContentById(String id) async {
    await _ensureLoaded();
    return _contentById![id] ?? await _scripture.getVerse(id);
  }

  /// Resolves several ids at once, preserving the order of [ids] and skipping
  /// any that no longer exist. Used by Favorites and Recently Viewed, whose
  /// stored ids can outlive the content they point at.
  Future<List<ContentModel>> getContentByIds(List<String> ids) async {
    await _ensureLoaded();

    final List<ContentModel> resolved = <ContentModel>[];
    for (final String id in ids) {
      final ContentModel? local = _contentById![id];
      if (local != null) {
        resolved.add(local);
        continue;
      }

      // A favourited verse. Costs one chapter load, and only for ids the
      // curated corpus does not hold.
      final ContentModel? verse = await _scripture.getVerse(id);
      if (verse != null) resolved.add(verse);
    }
    return resolved;
  }

  Future<List<ContentModel>> getAllContent() async {
    await _ensureLoaded();
    return _content!;
  }

  Future<List<ContentModel>> getFeatured() async {
    await _ensureLoaded();
    return _content!.where((ContentModel c) => c.isFeatured).toList(growable: false);
  }

  Future<List<ContentModel>> getPopular({int limit = 10}) async {
    await _ensureLoaded();
    final List<ContentModel> popular =
        _content!.where((ContentModel c) => c.isPopular).toList(growable: false);
    return popular.length <= limit ? popular : popular.sublist(0, limit);
  }

  /// The verse of the day.
  ///
  /// Chosen by a date-derived index over the `isDaily` pool, so every user sees
  /// the same shloka on the same day and the choice is stable across app
  /// restarts — with no server call and no stored state.
  Future<ContentModel?> getTodaysShloka({DateTime? now}) async {
    await _ensureLoaded();

    final List<ContentModel> pool =
        _content!.where((ContentModel c) => c.isDaily).toList(growable: false);
    final List<ContentModel> source = pool.isNotEmpty ? pool : _content!;
    if (source.isEmpty) return null;

    return source[Formatters.dailyIndex(now ?? DateTime.now(), source.length)];
  }

  /// A random shloka, for the "Surprise me" action.
  Future<ContentModel?> getRandomShloka() async {
    await _ensureLoaded();
    if (_content!.isEmpty) return null;
    final int index = DateTime.now().microsecondsSinceEpoch % _content!.length;
    return _content![index];
  }

  // ---------------------------------------------------------------------
  // Collections
  // ---------------------------------------------------------------------

  /// Curated collections, with any that resolve to nothing dropped.
  ///
  /// A collection whose content ids have all been removed would render as an
  /// empty card promising verses that do not exist, so it is filtered out
  /// rather than shown broken.
  Future<List<CollectionModel>> getCollections() async {
    await _ensureLoaded();

    final List<CollectionModel> all = await _seed.loadCollections();
    return all
        .where(
          (CollectionModel c) =>
              c.contentIds.any((String id) => _contentById!.containsKey(id)),
        )
        .toList(growable: false);
  }

  Future<CollectionModel?> getCollection(String id) async {
    for (final CollectionModel collection in await getCollections()) {
      if (collection.id == id) return collection;
    }
    return null;
  }

  /// Resolves a collection's content, preserving its editorial order and
  /// skipping ids that no longer exist.
  Future<List<ContentModel>> getCollectionContent(String collectionId) async {
    final CollectionModel? collection = await getCollection(collectionId);
    if (collection == null) return const <ContentModel>[];
    return getContentByIds(collection.contentIds);
  }

  // ---------------------------------------------------------------------
  // Festivals
  // ---------------------------------------------------------------------

  /// Every festival in the calendar, bundled table merged with any overrides.
  ///
  /// Deliberately *not* filtered the way [getCollections] is. A collection with
  /// no resolvable verses is a broken promise; a festival with none is still a
  /// date, a description and a set of observances, all of which stand on their
  /// own. The detail screen renders the verse list as optional for exactly this
  /// reason.
  ///
  /// The override layer exists for one concrete reason: the date table is
  /// authored per year and currently runs out after 2027. Without a server-side
  /// path, extending it to 2028 would need an app release that every user has
  /// to install — for data that is a single line of JSON per festival. A
  /// festival document in Firestore replaces its bundled counterpart entirely,
  /// which is why the admin editor loads the live version rather than the
  /// bundled one before making an edit.
  Future<List<FestivalModel>> getFestivals() async {
    await _ensureLoaded();
    _maybeRefreshFestivals();

    final List<FestivalModel> seeded = await _seed.loadFestivals();
    final Map<String, FestivalModel> byId = <String, FestivalModel>{
      for (final FestivalModel f in seeded) f.id: f,
    };

    for (final Map<String, dynamic> json in _storage.getAll(HiveBoxes.festivals)) {
      try {
        final FestivalModel cached = FestivalModel.fromJson(json);
        byId[cached.id] = cached;
      } on Object catch (error) {
        // A malformed override must not take the bundled festival down with
        // it — the seeded entry stays in the map and the calendar keeps its
        // date.
        Log.w('Skipping malformed cached festival: $error');
      }
    }

    final List<FestivalModel> merged = byId.values.toList()
      ..sort((FestivalModel a, FestivalModel b) => a.order.compareTo(b.order));

    return List<FestivalModel>.unmodifiable(merged);
  }

  /// Ids of festivals whose live value comes from Firestore rather than the
  /// bundle. Read by the admin panel to label a row "Edited" or "Added".
  Set<String> get overriddenFestivalIds =>
      _storage.keys(HiveBoxes.festivals).toSet();

  Future<FestivalModel?> getFestival(String id) async {
    for (final FestivalModel festival in await getFestivals()) {
      if (festival.id == id) return festival;
    }
    return null;
  }

  /// A festival's verses, in authored order, skipping ids that no longer exist.
  Future<List<ContentModel>> getFestivalContent(String festivalId) async {
    final FestivalModel? festival = await getFestival(festivalId);
    if (festival == null) return const <ContentModel>[];
    return getContentByIds(festival.contentIds);
  }

  Future<DailyQuote?> getDailyQuote({DateTime? now}) async {
    final List<DailyQuote> quotes = await _seed.loadQuotes();
    if (quotes.isEmpty) return null;
    return quotes[Formatters.dailyIndex(now ?? DateTime.now(), quotes.length)];
  }

  /// Instant local search across title, subtitle, category, tags, Sanskrit and
  /// transliteration.
  ///
  /// Runs against the in-memory corpus rather than Firestore because Firestore
  /// cannot do substring or multi-field text search without a paid add-on, and
  /// because search must keep working offline.
  Future<List<ContentModel>> search(String query, {int limit = 40}) async {
    await _ensureLoaded();

    final String key = query.searchKey;
    if (key.isEmpty) return const <ContentModel>[];

    final List<String> terms = key.split(' ');
    final List<(int score, ContentModel item)> scored = <(int, ContentModel)>[];

    for (final ContentModel item in _content!) {
      final String haystack = item.searchHaystack;
      final String titleKey = item.title.searchKey;

      // Every term must appear somewhere, so "hanuman chalisa" does not match
      // an item that only mentions Hanuman.
      if (!terms.every(haystack.contains)) continue;

      // Rank: exact title > title prefix > title contains > body match.
      final int score = switch (titleKey) {
        final String t when t == key => 0,
        final String t when t.startsWith(key) => 1,
        final String t when t.contains(key) => 2,
        _ => 3,
      };
      scored.add((score, item));
    }

    scored.sort(((int, ContentModel) a, (int, ContentModel) b) {
      final int byScore = a.$1.compareTo(b.$1);
      return byScore != 0 ? byScore : a.$2.title.compareTo(b.$2.title);
    });

    final List<ContentModel> results =
        scored.map(((int, ContentModel) e) => e.$2).toList(growable: false);
    return results.length <= limit ? results : results.sublist(0, limit);
  }

  /// Festivals matching a query — shown as a separate section in search.
  ///
  /// Matches on the English name, the Devanagari name, the description and the
  /// lunar rule, so "diwali", "दीपावली" and "purnima" all land somewhere
  /// sensible. Without this a reader searching for a festival by name gets
  /// whichever shlokas happen to carry it as a tag, which for most of the
  /// calendar is none.
  Future<List<FestivalModel>> searchFestivals(String query) async {
    final String key = query.searchKey;
    if (key.isEmpty) return const <FestivalModel>[];

    return (await getFestivals())
        .where((FestivalModel f) => f.searchHaystack.contains(key))
        .toList(growable: false);
  }

  /// Categories matching a query — shown as a separate section in search.
  Future<List<CategoryModel>> searchCategories(String query) async {
    await _ensureLoaded();
    final String key = query.searchKey;
    if (key.isEmpty) return const <CategoryModel>[];

    return _categories!
        .where((CategoryModel c) => c.searchHaystack.contains(key))
        .toList(growable: false);
  }

  // =====================================================================
  // Loading & merging
  // =====================================================================

  Future<void> _ensureLoaded() async {
    if (_content != null) return;

    final List<CategoryModel> seedCategories = await _seed.loadCategories();
    final List<ContentModel> seedContent = await _seed.loadContent();

    // Re-seed Hive when the bundled data version changes, so an app update
    // that ships corrected verses does not sit behind a stale cache.
    final int storedVersion = _storage.getInt(PrefKeys.seedVersion, defaultValue: -1);
    if (storedVersion != SeedDataSource.seedVersion) {
      await _storage.clearBox(HiveBoxes.categories);
      await _storage.clearBox(HiveBoxes.content);
      await _storage.setInt(PrefKeys.seedVersion, SeedDataSource.seedVersion);
      Log.i('Seed version changed -> cleared content cache');
    }

    _rebuild(seedCategories, seedContent);
  }

  /// Merges seed + cache into the in-memory view.
  void _rebuild(List<CategoryModel> seedCategories, List<ContentModel> seedContent) {
    // --- Content ---
    final Map<String, ContentModel> contentById = <String, ContentModel>{
      for (final ContentModel c in seedContent) c.id: c,
    };

    for (final Map<String, dynamic> json in _storage.getAll(HiveBoxes.content)) {
      try {
        final ContentModel cached = ContentModel.fromJson(json);
        contentById[cached.id] = cached; // Remote wins over seed.
      } on Object catch (error) {
        Log.w('Skipping malformed cached content: $error');
      }
    }

    final List<ContentModel> content = contentById.values.toList()
      ..sort((ContentModel a, ContentModel b) {
        final int byCategory = a.categoryId.compareTo(b.categoryId);
        return byCategory != 0 ? byCategory : a.order.compareTo(b.order);
      });

    // --- Categories ---
    final Map<String, CategoryModel> categoryById = <String, CategoryModel>{
      for (final CategoryModel c in seedCategories) c.id: c,
    };

    for (final Map<String, dynamic> json in _storage.getAll(HiveBoxes.categories)) {
      try {
        final CategoryModel cached = CategoryModel.fromJson(json);
        categoryById[cached.id] = cached;
      } on Object catch (error) {
        Log.w('Skipping malformed cached category: $error');
      }
    }

    // Recompute counts from the merged corpus. A cached count from Firestore
    // could disagree with what the user can actually open.
    final Map<String, int> counts = <String, int>{};
    for (final ContentModel item in content) {
      counts[item.categoryId] = (counts[item.categoryId] ?? 0) + 1;
    }

    final List<CategoryModel> categories = categoryById.values
        .map((CategoryModel c) => c.copyWith(contentCount: counts[c.id] ?? 0))
        .toList()
      ..sort((CategoryModel a, CategoryModel b) => a.order.compareTo(b.order));

    _categories = List<CategoryModel>.unmodifiable(categories);
    _content = List<ContentModel>.unmodifiable(content);
    _contentById = Map<String, ContentModel>.unmodifiable(contentById);
  }

  // =====================================================================
  // Remote sync
  // =====================================================================

  bool get _canReachRemote => _firebase.isAvailable && _connectivity.isOnline;

  bool get _isCacheStale {
    final DateTime? syncedAt = _storage.getDateTime(PrefKeys.contentSyncedAt);
    if (syncedAt == null) return true;
    return DateTime.now().difference(syncedAt) > AppConstants.cacheTtl;
  }

  /// Starts a refresh if one is warranted, without awaiting it.
  void _maybeRefreshInBackground() {
    if (!_canReachRemote || !_isCacheStale || _inFlightRefresh != null) return;
    unawaited(_refreshFromRemote());
  }

  bool get _areFestivalsStale {
    final DateTime? syncedAt = _storage.getDateTime(PrefKeys.festivalsSyncedAt);
    if (syncedAt == null) return true;
    return DateTime.now().difference(syncedAt) > AppConstants.cacheTtl;
  }

  void _maybeRefreshFestivals() {
    if (!_canReachRemote || !_areFestivalsStale || _inFlightFestivals != null) {
      return;
    }
    unawaited(refreshFestivals());
  }

  /// Pulls the festival overrides.
  ///
  /// Kept separate from [_doRefresh] rather than folded into it, because the
  /// two answer to different clocks: content is read constantly and its TTL is
  /// about staleness, while a festival edit is usually a date correction that
  /// wants to land before the festival does. Sharing one in-flight guard would
  /// also mean a content refresh in progress silently skipped the festivals.
  Future<void> refreshFestivals() {
    if (_inFlightFestivals != null) return _inFlightFestivals!;
    if (!_canReachRemote) return Future<void>.value();

    final Future<void> refresh = _doRefreshFestivals().whenComplete(() {
      _inFlightFestivals = null;
    });
    return _inFlightFestivals = refresh;
  }

  Future<void> _doRefreshFestivals() async {
    final FirebaseFirestore? db = _firebase.firestore;
    if (db == null) return;

    try {
      final QuerySnapshot<Map<String, dynamic>> snapshot =
          await db.collection(FirestorePaths.festivals).get();

      // An empty collection is the normal state of a project nobody has edited
      // festivals in, and it must not be mistaken for "every override was
      // deleted" — clearing the box on an empty read would do exactly that on
      // a project that simply has no overrides yet.
      final Map<String, Map<String, dynamic>> incoming =
          <String, Map<String, dynamic>>{
        for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snapshot.docs)
          doc.id: FestivalModel.fromJson(
            <String, dynamic>{...doc.data(), 'id': doc.id},
          ).toJson(),
      };

      if (incoming.isNotEmpty) {
        await _storage.putAll(HiveBoxes.festivals, incoming);
      }

      // A festival that was overridden and has since been reverted must lose
      // its cached copy, or the device keeps showing the deleted override
      // forever. Only ever done against a successful read.
      final List<String> stale = _storage
          .keys(HiveBoxes.festivals)
          .where((String id) => !incoming.containsKey(id))
          .toList(growable: false);
      if (stale.isNotEmpty) {
        await _storage.deleteAll(HiveBoxes.festivals, stale);
      }

      await _storage.setDateTime(PrefKeys.festivalsSyncedAt, DateTime.now());
      if (!_changes.isClosed) _changes.add(null);

      Log.i('Synced ${incoming.length} festival overrides');
    } on Object catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'Festival sync failed');
    }
  }

  /// Pulls categories and content from Firestore into the Hive cache.
  ///
  /// Failures are swallowed by design: a refresh is an optimisation, and the
  /// caller already has usable data from seed + cache. Surfacing a network
  /// error over content the user can already read would be a regression.
  Future<void> _refreshFromRemote({bool force = false}) {
    if (_inFlightRefresh != null) return _inFlightRefresh!;
    if (!_canReachRemote) return Future<void>.value();
    if (!force && !_isCacheStale) return Future<void>.value();

    final Future<void> refresh = _doRefresh().whenComplete(() {
      _inFlightRefresh = null;
    });
    return _inFlightRefresh = refresh;
  }

  Future<void> _doRefresh() async {
    final FirebaseFirestore? db = _firebase.firestore;
    if (db == null) return;

    try {
      final QuerySnapshot<Map<String, dynamic>> categorySnap =
          await db.collection(FirestorePaths.categories).get();

      final QuerySnapshot<Map<String, dynamic>> contentSnap =
          await db.collection(FirestorePaths.content).get();

      if (categorySnap.docs.isNotEmpty) {
        await _storage.putAll(
          HiveBoxes.categories,
          <String, Map<String, dynamic>>{
            for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in categorySnap.docs)
              doc.id: CategoryModel.fromFirestore(doc.id, doc.data()).toJson(),
          },
        );
      }

      if (contentSnap.docs.isNotEmpty) {
        await _storage.putAll(
          HiveBoxes.content,
          <String, Map<String, dynamic>>{
            for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in contentSnap.docs)
              doc.id: ContentModel.fromFirestore(doc.id, doc.data()).toJson(),
          },
        );
      }

      await _storage.setDateTime(PrefKeys.contentSyncedAt, DateTime.now());

      _rebuild(await _seed.loadCategories(), await _seed.loadContent());
      if (!_changes.isClosed) _changes.add(null);

      Log.i(
        'Synced ${categorySnap.docs.length} categories, '
        '${contentSnap.docs.length} content docs',
      );
    } on Object catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'Content sync failed');
    }
  }

  /// Forces a sync — wired to pull-to-refresh.
  Future<void> refresh() async {
    await _ensureLoaded();
    await _refreshFromRemote(force: true);
  }

  /// Pulls everything the admin panel can have changed, and tells listeners.
  ///
  /// Called right after a save so the editor's own device shows the edit
  /// immediately instead of waiting out a 12-hour TTL — an admin who cannot see
  /// their own change has no way to tell a successful save from a silent
  /// failure.
  Future<void> refreshAfterAdminWrite() async {
    await _ensureLoaded();
    await Future.wait<void>(<Future<void>>[
      _refreshFromRemote(force: true),
      refreshFestivals(),
    ]);
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<void> dispose() async {
    await _changes.close();
  }
}
