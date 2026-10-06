import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../../core/helpers/logger.dart';
import '../models/category_model.dart';
import '../models/collection_model.dart';
import '../models/content_model.dart';
import '../models/festival_model.dart';
import '../models/learning_model.dart';
import '../models/video_model.dart';

/// A single verse shown in the Home screen's "Daily Quote" card.
class DailyQuote {
  const DailyQuote({
    required this.text,
    required this.transliteration,
    required this.hindi,
    required this.gujarati,
    required this.source,
  });

  final String text;
  final String transliteration;
  final String hindi;
  final String gujarati;
  final String source;

  factory DailyQuote.fromJson(Map<String, dynamic> json) => DailyQuote(
        text: json['text'] as String? ?? '',
        transliteration: json['translit'] as String? ?? '',
        hindi: json['hindi'] as String? ?? '',
        gujarati: json['gujarati'] as String? ?? '',
        source: json['source'] as String? ?? '',
      );
}

/// Reads the scripture bundled into the app binary.
///
/// This is the app's floor: even with no network, no Firebase project and an
/// empty cache, [SeedDataSource] guarantees a complete Library. Firestore
/// content is layered *on top* of this, never instead of it — which is why a
/// brand-new install is useful in airplane mode on first launch.
///
/// Results are memoised; the JSON is parsed at most once per process.
class SeedDataSource {
  SeedDataSource();

  static const String _categoriesAsset = 'assets/data/categories.json';
  static const String _quotesAsset = 'assets/data/daily_quotes.json';
  static const String _collectionsAsset = 'assets/data/collections.json';
  static const String _festivalsAsset = 'assets/data/festivals.json';
  static const String _wordByWordAsset = 'assets/data/word_by_word.json';
  static const String _pronunciationAsset = 'assets/data/pronunciation.json';
  static const String _kidsAsset = 'assets/data/kids.json';
  static const String _videosAsset = 'assets/data/videos.json';
  static const String _contentDir = 'assets/data/content';

  /// Content files, one per category. Kept as an explicit list rather than
  /// discovered from the asset manifest so a malformed or half-added file
  /// fails loudly at review time instead of silently disappearing.
  static const List<String> _contentFiles = <String>[
    'bhagavad_gita',
    'shiva',
    'hanuman',
    'krishna',
    'rama',
    'vishnu',
    'ganesha',
    'lakshmi',
    'saraswati',
    'devi_shakti',
    'gayatri',
    'navagraha',
    'daily_prayers',
    'khodiyar',
  ];

  List<CategoryModel>? _categoriesCache;
  List<ContentModel>? _contentCache;
  List<DailyQuote>? _quotesCache;
  List<CollectionModel>? _collectionsCache;
  List<FestivalModel>? _festivalsCache;
  Map<String, WordByWord>? _wordByWordCache;
  PronunciationGuide? _pronunciationCache;
  List<KidsEntry>? _kidsCache;
  List<VideoAttachment>? _videosCache;

  /// All Phase 1 categories, sorted by their authored order, with
  /// [CategoryModel.contentCount] filled in from the actual content files so
  /// the Library never advertises a count that does not match reality.
  Future<List<CategoryModel>> loadCategories() async {
    if (_categoriesCache != null) return _categoriesCache!;

    final String raw = await rootBundle.loadString(_categoriesAsset);
    final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;

    final List<ContentModel> allContent = await loadContent();
    final Map<String, int> counts = <String, int>{};
    for (final ContentModel item in allContent) {
      counts[item.categoryId] = (counts[item.categoryId] ?? 0) + 1;
    }

    final List<CategoryModel> categories = decoded
        .map((dynamic e) => CategoryModel.fromJson((e as Map<dynamic, dynamic>).cast<String, dynamic>()))
        .map((CategoryModel c) => c.copyWith(contentCount: counts[c.id] ?? 0))
        .toList()
      ..sort((CategoryModel a, CategoryModel b) => a.order.compareTo(b.order));

    Log.i('Seed: loaded ${categories.length} categories');
    return _categoriesCache = List<CategoryModel>.unmodifiable(categories);
  }

  /// Every bundled shloka across all categories.
  Future<List<ContentModel>> loadContent() async {
    if (_contentCache != null) return _contentCache!;

    final List<ContentModel> all = <ContentModel>[];

    for (final String file in _contentFiles) {
      try {
        final String raw = await rootBundle.loadString('$_contentDir/$file.json');
        final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
        all.addAll(
          decoded.map(
            (dynamic e) =>
                ContentModel.fromJson((e as Map<dynamic, dynamic>).cast<String, dynamic>()),
          ),
        );
      } on Object catch (error, stack) {
        // One corrupt file must not take down the whole Library — log it and
        // carry on with the categories that did parse.
        Log.e('Seed: failed to load $file.json', error: error, stackTrace: stack);
      }
    }

    all.sort((ContentModel a, ContentModel b) {
      final int byCategory = a.categoryId.compareTo(b.categoryId);
      return byCategory != 0 ? byCategory : a.order.compareTo(b.order);
    });

    Log.i('Seed: loaded ${all.length} content items');
    return _contentCache = List<ContentModel>.unmodifiable(all);
  }

  Future<List<DailyQuote>> loadQuotes() async {
    if (_quotesCache != null) return _quotesCache!;

    try {
      final String raw = await rootBundle.loadString(_quotesAsset);
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      return _quotesCache = List<DailyQuote>.unmodifiable(
        decoded.map(
          (dynamic e) => DailyQuote.fromJson((e as Map<dynamic, dynamic>).cast<String, dynamic>()),
        ),
      );
    } on Object catch (error, stack) {
      Log.e('Seed: failed to load quotes', error: error, stackTrace: stack);
      return _quotesCache = const <DailyQuote>[];
    }
  }

  /// Curated collections, sorted by their authored order.
  ///
  /// Ids referencing missing content are *not* filtered here — that is the
  /// repository's job, because only it knows the merged seed + Firestore
  /// corpus. A collection referencing a shloka that only exists in Firestore
  /// must still resolve once that document syncs.
  Future<List<CollectionModel>> loadCollections() async {
    if (_collectionsCache != null) return _collectionsCache!;

    try {
      final String raw = await rootBundle.loadString(_collectionsAsset);
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;

      final List<CollectionModel> collections = decoded
          .map(
            (dynamic e) => CollectionModel.fromJson(
              (e as Map<dynamic, dynamic>).cast<String, dynamic>(),
            ),
          )
          .toList()
        ..sort((CollectionModel a, CollectionModel b) => a.order.compareTo(b.order));

      Log.i('Seed: loaded ${collections.length} collections');
      return _collectionsCache = List<CollectionModel>.unmodifiable(collections);
    } on Object catch (error, stack) {
      Log.e('Seed: failed to load collections', error: error, stackTrace: stack);
      return _collectionsCache = const <CollectionModel>[];
    }
  }

  /// Festivals, sorted by their authored order (roughly the festival year).
  ///
  /// Like collections, ids referencing missing content are not filtered here —
  /// that is the repository's job. Unlike collections, a festival with *no*
  /// resolvable verses is still worth showing: it is a calendar entry first and
  /// a reading list second.
  Future<List<FestivalModel>> loadFestivals() async {
    if (_festivalsCache != null) return _festivalsCache!;

    try {
      final String raw = await rootBundle.loadString(_festivalsAsset);
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;

      final List<FestivalModel> festivals = decoded
          .map(
            (dynamic e) => FestivalModel.fromJson(
              (e as Map<dynamic, dynamic>).cast<String, dynamic>(),
            ),
          )
          .toList()
        ..sort((FestivalModel a, FestivalModel b) => a.order.compareTo(b.order));

      Log.i('Seed: loaded ${festivals.length} festivals');
      return _festivalsCache = List<FestivalModel>.unmodifiable(festivals);
    } on Object catch (error, stack) {
      Log.e('Seed: failed to load festivals', error: error, stackTrace: stack);
      return _festivalsCache = const <FestivalModel>[];
    }
  }

  // ---------------------------------------------------------------------
  // The learning layer
  // ---------------------------------------------------------------------

  /// Word-by-word glosses, keyed by content id.
  ///
  /// Returned as a map because every caller asks the same question — "does
  /// *this* verse have one?" — and the answer is no for the overwhelming
  /// majority. A list would make the common case a linear scan for nothing.
  Future<Map<String, WordByWord>> loadWordByWord() async {
    if (_wordByWordCache != null) return _wordByWordCache!;

    try {
      final String raw = await rootBundle.loadString(_wordByWordAsset);
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;

      final Map<String, WordByWord> byId = <String, WordByWord>{};
      for (final dynamic entry in decoded) {
        if (entry is! Map<dynamic, dynamic>) continue;
        final WordByWord parsed = WordByWord.fromJson(entry.cast<String, dynamic>());
        // A gloss with no words is worse than no gloss: it opens a section on
        // an empty list.
        if (parsed.contentId.isNotEmpty && !parsed.isEmpty) {
          byId[parsed.contentId] = parsed;
        }
      }

      Log.i('Seed: loaded word-by-word for ${byId.length} verses');
      return _wordByWordCache = Map<String, WordByWord>.unmodifiable(byId);
    } on Object catch (error, stack) {
      Log.e('Seed: failed to load word-by-word', error: error, stackTrace: stack);
      return _wordByWordCache = const <String, WordByWord>{};
    }
  }

  Future<PronunciationGuide> loadPronunciation() async {
    if (_pronunciationCache != null) return _pronunciationCache!;

    try {
      final String raw = await rootBundle.loadString(_pronunciationAsset);
      final Map<String, dynamic> decoded =
          (jsonDecode(raw) as Map<dynamic, dynamic>).cast<String, dynamic>();

      final PronunciationGuide guide = PronunciationGuide.fromJson(decoded);
      Log.i('Seed: loaded ${guide.groups.length} articulation groups');
      return _pronunciationCache = guide;
    } on Object catch (error, stack) {
      Log.e('Seed: failed to load pronunciation', error: error, stackTrace: stack);
      return _pronunciationCache = const PronunciationGuide.empty();
    }
  }

  /// The children's selection, in authored order.
  ///
  /// Entries missing a title, a meaning or a line to learn are dropped rather
  /// than shown half-filled — a card in a children's section that says nothing
  /// is worse than one card fewer.
  Future<List<KidsEntry>> loadKids() async {
    if (_kidsCache != null) return _kidsCache!;

    try {
      final String raw = await rootBundle.loadString(_kidsAsset);
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;

      final List<KidsEntry> entries = <KidsEntry>[
        for (final dynamic e in decoded)
          if (e is Map<dynamic, dynamic>) KidsEntry.fromJson(e.cast<String, dynamic>()),
      ].where((KidsEntry e) => e.isUsable).toList(growable: false);

      Log.i('Seed: loaded ${entries.length} kids entries');
      return _kidsCache = List<KidsEntry>.unmodifiable(entries);
    } on Object catch (error, stack) {
      Log.e('Seed: failed to load kids content', error: error, stackTrace: stack);
      return _kidsCache = const <KidsEntry>[];
    }
  }

  /// Every video attachment, in authored order.
  ///
  /// A flat list rather than a map because an attachment can now name either a
  /// shloka or a category, and two maps would mean every caller remembering to
  /// ask both. The providers index it whichever way they need.
  ///
  /// Rows whose id does not parse are dropped rather than kept as an unplayable
  /// entry, and so are rows naming neither target or both. A mistyped URL then
  /// shows up as a missing section — and as a failing test — instead of as a
  /// player that renders black and never loads.
  Future<List<VideoAttachment>> loadVideos() async {
    if (_videosCache != null) return _videosCache!;

    try {
      final String raw = await rootBundle.loadString(_videosAsset);
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;

      final List<VideoAttachment> parsed = <VideoAttachment>[];
      for (final dynamic entry in decoded) {
        if (entry is! Map<dynamic, dynamic>) continue;
        final Map<String, dynamic> map = entry.cast<String, dynamic>();
        // The authoring template at the top of the file documents the format
        // and is not a record.
        if (map.containsKey('_comment')) continue;

        final VideoAttachment attachment = VideoAttachment.fromJson(map);
        if (attachment.isUsable) parsed.add(attachment);
      }

      Log.i('Seed: loaded ${parsed.length} video attachments');
      return _videosCache = List<VideoAttachment>.unmodifiable(parsed);
    } on Object catch (error, stack) {
      Log.e('Seed: failed to load videos', error: error, stackTrace: stack);
      return _videosCache = const <VideoAttachment>[];
    }
  }

  /// Bumped whenever the bundled JSON changes. The cache layer compares this
  /// against the persisted value and re-seeds Hive when it differs, so an app
  /// update that ships new scripture reaches existing installs.
  static const int seedVersion = 3;
}
