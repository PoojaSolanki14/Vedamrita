import 'dart:collection';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../core/constants/firestore_paths.dart';
import '../../core/extensions/string_extensions.dart';
import '../../core/helpers/logger.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/firebase_service.dart';
import '../../core/services/local_storage_service.dart';
import '../models/content_model.dart';
import '../models/scripture_model.dart';
import '../models/user_model.dart';
import 'syncable.dart';

/// The complete-texts half of the library.
///
/// ## Why this is not just more seed data
///
/// [SeedDataSource] parses every bundled file on first access and holds the
/// result forever. That is exactly right for 65 curated shlokas — 328 KB, one
/// parse, instant lookups from then on. It is exactly wrong for scripture: the
/// Gita alone is ~1.8 MB across 700 verses, and the principal Upanishads are
/// several times that. Parsing it all to show a chapter list would put hundreds
/// of milliseconds on a cold start to produce data almost none of which the
/// reader is about to look at.
///
/// So this repository splits the corpus in two:
///
/// * **The index** — works and chapter summaries — is small, bundled, and
///   loaded once. Everything the browsing UI needs (titles, verse counts,
///   progress) comes from here, with no verse parsed.
/// * **Chapter bodies** are loaded on demand, one file per chapter, and held in
///   a bounded LRU cache. Reading straight through the Gita touches eighteen
///   files and never holds more than [_maxCachedChapters] of them.
///
/// ## Verse ids are structural
///
/// A verse id is `<workId>_<chapter>_<verse>` — `bhagavad_gita_2_47`. That is a
/// convention, not a coincidence: it is what lets [getVerse] resolve any id
/// straight to the one file that could contain it, with no id-to-chapter map to
/// build, bundle or keep in sync. A test enforces it, because the day it stops
/// being true every deep link and every favourite silently stops resolving.
class ScriptureRepository implements Syncable {
  ScriptureRepository({
    required this._storage,
    this._firebase,
    this._connectivity,
  });

  final LocalStorageService _storage;

  /// Null in tests that only exercise the bundled corpus, which is most of
  /// them — the reading half of this repository has no business needing a
  /// Firebase project to be constructed.
  final FirebaseService? _firebase;
  final ConnectivityService? _connectivity;

  static const String _indexAsset = 'assets/data/scripture/index.json';

  /// How many chapter bodies stay in memory.
  ///
  /// Six is enough that paging back and forth across a chapter boundary never
  /// re-reads from the bundle, and small enough that the cache stays a fraction
  /// of what loading the whole work would cost.
  static const int _maxCachedChapters = 6;

  List<ScriptureWork>? _works;

  /// Chapter bodies, most-recently-used last. A [LinkedHashMap] preserves
  /// insertion order, which is all an LRU needs given re-inserting on hit.
  final LinkedHashMap<String, List<ContentModel>> _chapters =
      LinkedHashMap<String, List<ContentModel>>();

  /// De-duplicates concurrent loads of the same chapter. Without it, a screen
  /// that asks for a chapter while its prefetch is still in flight parses the
  /// same file twice.
  final Map<String, Future<List<ContentModel>>> _inFlight =
      <String, Future<List<ContentModel>>>{};

  // =====================================================================
  // Index
  // =====================================================================

  Future<List<ScriptureWork>> getWorks() async {
    if (_works != null) return _works!;

    try {
      final String raw = await rootBundle.loadString(_indexAsset);
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;

      final List<ScriptureWork> works = decoded
          .map(
            (dynamic e) => ScriptureWork.fromJson(
              (e as Map<dynamic, dynamic>).cast<String, dynamic>(),
            ),
          )
          .toList()
        ..sort((ScriptureWork a, ScriptureWork b) => a.order.compareTo(b.order));

      Log.i('Scripture: ${works.length} works, '
          '${works.fold(0, (int s, ScriptureWork w) => s + w.verseCount)} verses indexed');
      return _works = List<ScriptureWork>.unmodifiable(works);
    } on Object catch (error, stack) {
      // A missing or malformed index costs the scripture library, not the app —
      // the curated corpus is a separate source and is unaffected.
      Log.e('Scripture: failed to load index', error: error, stackTrace: stack);
      return _works = const <ScriptureWork>[];
    }
  }

  Future<ScriptureWork?> getWork(String id) async {
    for (final ScriptureWork work in await getWorks()) {
      if (work.id == id) return work;
    }
    return null;
  }

  // =====================================================================
  // Chapter bodies
  // =====================================================================

  /// The verses of one chapter, in authored order.
  Future<List<ContentModel>> getChapter(String workId, int chapter) {
    final String key = '$workId/$chapter';

    final List<ContentModel>? cached = _chapters.remove(key);
    if (cached != null) {
      _chapters[key] = cached; // Re-insert: most recently used.
      return Future<List<ContentModel>>.value(cached);
    }

    final Future<List<ContentModel>>? pending = _inFlight[key];
    if (pending != null) return pending;

    final Future<List<ContentModel>> load = _loadChapter(workId, chapter)
      ..whenComplete(() => _inFlight.remove(key));
    return _inFlight[key] = load;
  }

  Future<List<ContentModel>> _loadChapter(String workId, int chapter) async {
    final ScriptureWork? work = await getWork(workId);
    final ChapterSummary? summary = work?.chapter(chapter);
    if (summary == null) return const <ContentModel>[];

    try {
      final String raw = await rootBundle.loadString(summary.assetPath);
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;

      final List<ContentModel> verses = decoded
          .map(
            (dynamic e) => ContentModel.fromJson(
              (e as Map<dynamic, dynamic>).cast<String, dynamic>(),
            ),
          )
          .toList()
        ..sort((ContentModel a, ContentModel b) {
          final int byPosition =
              (a.position?.sortKey ?? a.order).compareTo(b.position?.sortKey ?? b.order);
          return byPosition != 0 ? byPosition : a.order.compareTo(b.order);
        });

      _cache('$workId/$chapter', verses);
      return verses;
    } on Object catch (error, stack) {
      Log.e(
        'Scripture: failed to load ${summary.assetPath}',
        error: error,
        stackTrace: stack,
      );
      return const <ContentModel>[];
    }
  }

  void _cache(String key, List<ContentModel> verses) {
    _chapters[key] = List<ContentModel>.unmodifiable(verses);
    while (_chapters.length > _maxCachedChapters) {
      _chapters.remove(_chapters.keys.first);
    }
  }

  // =====================================================================
  // Verse lookup
  // =====================================================================

  /// Resolves a verse id to its verse, loading only the chapter it is in.
  ///
  /// Returns null for an id that is not a scripture id at all, which is the
  /// normal case — [ContentRepository] calls this as a fallback for every id it
  /// does not recognise.
  Future<ContentModel?> getVerse(String id) async {
    final ({String workId, int chapter})? location = await locate(id);
    if (location == null) return null;

    for (final ContentModel verse
        in await getChapter(location.workId, location.chapter)) {
      if (verse.id == id) return verse;
    }
    return null;
  }

  /// Parses `<workId>_<chapter>_<verse>` against the known works.
  ///
  /// Matched against real work ids rather than by splitting on underscores,
  /// because work ids contain them — `bhagavad_gita_2_47` splits four ways and
  /// only one of them is right.
  Future<({String workId, int chapter})?> locate(String id) async {
    for (final ScriptureWork work in await getWorks()) {
      final String prefix = '${work.id}_';
      if (!id.startsWith(prefix)) continue;

      final String remainder = id.substring(prefix.length);
      final int separator = remainder.indexOf('_');
      if (separator <= 0) continue;

      final int? chapter = int.tryParse(remainder.substring(0, separator));
      if (chapter == null) continue;

      return (workId: work.id, chapter: chapter);
    }
    return null;
  }

  /// The verse before or after [id] within its work, crossing chapter
  /// boundaries.
  ///
  /// Crossing the boundary is the point. A reader who reaches the end of
  /// Chapter 1 has not reached the end of the Gita, and a "next" button that
  /// stops there would make the text feel like eighteen separate documents.
  Future<ContentModel?> adjacentVerse(String id, {required int offset}) async {
    final ({String workId, int chapter})? location = await locate(id);
    if (location == null) return null;

    final ScriptureWork? work = await getWork(location.workId);
    if (work == null) return null;

    final List<ContentModel> verses = await getChapter(location.workId, location.chapter);
    final int index = verses.indexWhere((ContentModel v) => v.id == id);
    if (index == -1) return null;

    final int target = index + offset;
    if (target >= 0 && target < verses.length) return verses[target];

    // Off the end of this chapter — step into the neighbouring one.
    final ChapterSummary? neighbour = offset > 0
        ? work.chapterAfter(location.chapter)
        : work.chapterBefore(location.chapter);
    if (neighbour == null) return null;

    final List<ContentModel> adjacent = await getChapter(work.id, neighbour.number);
    if (adjacent.isEmpty) return null;

    return offset > 0 ? adjacent.first : adjacent.last;
  }

  // =====================================================================
  // Search
  // =====================================================================

  /// Works and chapters matching [query].
  ///
  /// Runs entirely against the index, so it is instant and costs no verse
  /// parsing. This is what the global search screen uses.
  Future<({List<ScriptureWork> works, List<ChapterSummary> chapters})> searchIndex(
    String query,
  ) async {
    final String key = query.searchKey;
    if (key.isEmpty) {
      return (works: const <ScriptureWork>[], chapters: const <ChapterSummary>[]);
    }

    final List<ScriptureWork> works = await getWorks();

    return (
      works: works
          .where((ScriptureWork w) => w.searchHaystack.contains(key))
          .toList(growable: false),
      chapters: <ChapterSummary>[
        for (final ScriptureWork work in works)
          for (final ChapterSummary chapter in work.chapters)
            if (chapter.searchHaystack.contains(key)) chapter,
      ],
    );
  }

  /// Full-text search of the verses of **one** work.
  ///
  /// Scoped to a single work on purpose. Searching every verse of every text
  /// would mean parsing the entire corpus on a keystroke, which is the cost the
  /// lazy loading exists to avoid — so the global search offers works and
  /// chapters, and searching inside a text is a deliberate act with a bounded
  /// price: one work, loaded once, then cached.
  ///
  /// Loads chapters sequentially rather than in parallel so a long work does
  /// not spike memory by holding every chapter at once.
  Future<List<ContentModel>> searchWithin(String workId, String query,
      {int limit = 60}) async {
    final String key = query.searchKey;
    if (key.isEmpty) return const <ContentModel>[];

    final ScriptureWork? work = await getWork(workId);
    if (work == null) return const <ContentModel>[];

    final List<ContentModel> hits = <ContentModel>[];

    for (final ChapterSummary chapter in work.chapters) {
      for (final ContentModel verse in await getChapter(workId, chapter.number)) {
        if (!verse.searchHaystack.contains(key)) continue;
        hits.add(verse);
        if (hits.length >= limit) return hits;
      }
    }
    return hits;
  }

  // =====================================================================
  // Progress
  // =====================================================================

  /// Marks a verse as read, if it is one. Safe to call with any content id.
  Future<void> recordVerseRead(ContentModel content) async {
    final ScripturePosition? position = content.position;
    if (position == null) return;

    final Map<String, dynamic>? existing =
        _storage.get(HiveBoxes.scriptureProgress, position.workId);

    final Set<String> read = <String>{
      ...?(existing?['verseIds'] as List<dynamic>?)?.cast<String>(),
      content.id,
    };

    await _storage.put(HiveBoxes.scriptureProgress, position.workId, <String, dynamic>{
      'verseIds': read.toList(growable: false),
      'lastChapter': position.chapter,
      'lastVerseId': content.id,
      'updatedAt': DateTime.now().toIso8601String(),
      'pendingSync': true,
    });
  }

  /// Progress through [workId]. Cheap — reads one Hive record and the index.
  Future<WorkProgress> progressFor(String workId) async {
    final ScriptureWork? work = await getWork(workId);
    final Map<String, dynamic>? stored =
        _storage.get(HiveBoxes.scriptureProgress, workId);

    final List<String> read =
        (stored?['verseIds'] as List<dynamic>?)?.cast<String>() ?? const <String>[];

    return WorkProgress(
      workId: workId,
      versesRead: read.length,
      totalVerses: work?.verseCount ?? 0,
      lastChapter: (stored?['lastChapter'] as num?)?.toInt(),
      lastVerseId: stored?['lastVerseId'] as String?,
    );
  }

  /// Which verses of a chapter have been read, for the tick marks on the verse
  /// list.
  Set<String> readVerseIds(String workId) {
    final Map<String, dynamic>? stored =
        _storage.get(HiveBoxes.scriptureProgress, workId);
    return <String>{
      ...?(stored?['verseIds'] as List<dynamic>?)?.cast<String>(),
    };
  }

  Future<void> clearProgress() => _storage.clearBox(HiveBoxes.scriptureProgress);

  /// Drops cached chapter bodies. Called under memory pressure — the index is
  /// kept, because it is small and losing it would blank the browsing UI.
  void evictChapters() => _chapters.clear();

  // =====================================================================
  // Sync
  //
  // Progress is a *set of verse ids*, which makes the merge the easy case for
  // once: union. Two devices cannot conflict, because neither can un-read a
  // verse — there is no removal to lose and no order to disagree about. This is
  // the one collection here that needs no tie-breaking at all.
  //
  // `lastChapter` and `lastVerseId` are the exception, since "where I was" is
  // genuinely single-valued. Those resolve on `updatedAt`, most recent wins.
  // =====================================================================

  @override
  String get syncId => 'scripture_progress';

  bool get _canSync =>
      (_firebase?.isAvailable ?? false) && (_connectivity?.isOnline ?? false);

  CollectionReference<Map<String, dynamic>>? _collection(AppUser user) {
    if (user.isGuest || !(_firebase?.isAvailable ?? false)) return null;
    return _firebase?.firestore
        ?.collection(FirestorePaths.userScriptureProgress(user.uid));
  }

  @override
  int get pendingCount {
    int pending = 0;
    for (final Map<String, dynamic> record
        in _storage.getAll(HiveBoxes.scriptureProgress)) {
      if (record['pendingSync'] == true) pending++;
    }
    return pending;
  }

  @override
  Future<void> syncPending(AppUser user) async {
    final CollectionReference<Map<String, dynamic>>? collection = _collection(user);
    if (collection == null || !_canSync) return;

    for (final String workId in _storage.keys(HiveBoxes.scriptureProgress)) {
      final Map<String, dynamic>? record =
          _storage.get(HiveBoxes.scriptureProgress, workId);
      if (record == null || record['pendingSync'] != true) continue;
      await _pushWork(collection, workId, record);
    }
  }

  Future<void> _pushWork(
    CollectionReference<Map<String, dynamic>> collection,
    String workId,
    Map<String, dynamic> record,
  ) async {
    final List<String> verseIds =
        (record['verseIds'] as List<dynamic>?)?.cast<String>() ?? const <String>[];

    // arrayUnion rather than set: another device may have added verses since
    // this one last pulled, and overwriting the array would drop them. The
    // union is applied server-side, so it is correct even if two devices push
    // at the same moment.
    await collection.doc(workId).set(<String, dynamic>{
      'verseIds': FieldValue.arrayUnion(verseIds),
      'lastChapter': record['lastChapter'],
      'lastVerseId': record['lastVerseId'],
      'updatedAt': record['updatedAt'] ?? DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));

    await _storage.put(HiveBoxes.scriptureProgress, workId, <String, dynamic>{
      ...record,
      'pendingSync': false,
    });
  }

  /// Combines one work's local and remote progress.
  ///
  /// The verse set is a **union**, which makes this the one collection in the
  /// app that cannot conflict: no device can un-read a verse, so there is no
  /// removal to lose and no order to disagree about. Two devices that have both
  /// been reading offline for a week both come back richer.
  ///
  /// `lastChapter` and `lastVerseId` are the exception — "where I left off" is
  /// genuinely single-valued, and the most recent answer wins. Getting that
  /// wrong costs a reader one tap on a chapter list; getting the union wrong
  /// would cost them progress they earned.
  ///
  /// Pure and static so the rule can be tested without a Firestore project,
  /// which is the only reason it is not inlined.
  static Map<String, dynamic> mergeProgress({
    required Map<String, dynamic>? local,
    required Map<String, dynamic> remote,
  }) {
    final Set<String> merged = <String>{
      ...?(local?['verseIds'] as List<dynamic>?)?.cast<String>(),
      ...?(remote['verseIds'] as List<dynamic>?)?.cast<String>(),
    };

    final DateTime? localAt = DateTime.tryParse(local?['updatedAt'] as String? ?? '');
    final DateTime? remoteAt = DateTime.tryParse(remote['updatedAt'] as String? ?? '');

    // No local timestamp means this device has nothing to defend, so the remote
    // position stands.
    final bool remoteWins =
        localAt == null || (remoteAt != null && remoteAt.isAfter(localAt));

    return <String, dynamic>{
      'verseIds': merged.toList(growable: false),
      'lastChapter': remoteWins ? remote['lastChapter'] : local?['lastChapter'],
      'lastVerseId': remoteWins ? remote['lastVerseId'] : local?['lastVerseId'],
      'updatedAt': (remoteWins ? remoteAt : localAt)?.toIso8601String(),
      'pendingSync': false,
    };
  }

  @override
  Future<void> syncAll(AppUser user) async {
    final CollectionReference<Map<String, dynamic>>? collection = _collection(user);
    if (collection == null || !_canSync) return;

    try {
      await syncPending(user);

      final QuerySnapshot<Map<String, dynamic>> snapshot = await collection.get();

      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snapshot.docs) {
        await _storage.put(
          HiveBoxes.scriptureProgress,
          doc.id,
          mergeProgress(
            local: _storage.get(HiveBoxes.scriptureProgress, doc.id),
            remote: doc.data(),
          ),
        );
      }

      Log.i('Scripture progress synced: ${snapshot.docs.length} works');
    } on Object catch (error, stack) {
      await _firebase?.recordError(error, stack, reason: 'Scripture sync failed');
      rethrow;
    }
  }
}
