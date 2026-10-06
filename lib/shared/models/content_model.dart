import 'package:flutter/foundation.dart';

import '../../core/constants/app_constants.dart';
import '../../core/extensions/string_extensions.dart';

/// What language a piece of content is *written in*.
///
/// Deliberately a separate enum from [AppLanguage] rather than a reuse of it.
/// They answer different questions: [AppLanguage] is *which meaning the reader
/// wants*, and this is *what the original text actually is*. Conflating them
/// would make "show me Gujarati meanings" and "this verse is in Gujarati" the
/// same value, which they are not — a Gujarati aarti still needs a Gujarati
/// explanation, and the two are different text.
///
/// ## Why this exists at all
///
/// The app was built assuming every original is Sanskrit, and the reader hard-
/// coded the heading `संस्कृत · Original Sanskrit` to match. That assumption
/// was already wrong before any new content arrived: the Hanuman Chalisa is
/// Awadhi, and has been sitting under a Sanskrit heading since Phase 1.
///
/// It becomes untenable with Gujarati folk devotion — Khodiyar, Ashapura,
/// Bahuchara — where the aarti and the chhand *are* the primary text and there
/// is no Sanskrit original to point at. Labelling those "Original Sanskrit"
/// would be a visible falsehood on every one of those screens, and no test
/// could catch it because the data would be perfectly well-formed.
enum SourceLanguage {
  sanskrit('sanskrit', 'संस्कृत', 'Sanskrit', SourceScript.devanagari),

  /// The language of the Ramcharitmanas and the Hanuman Chalisa. Written in
  /// Devanagari and often loosely called Sanskrit, which it is not.
  awadhi('awadhi', 'अवधी', 'Awadhi', SourceScript.devanagari),

  hindi('hindi', 'हिंदी', 'Hindi', SourceScript.devanagari),
  gujarati('gujarati', 'ગુજરાતી', 'Gujarati', SourceScript.gujarati);

  const SourceLanguage(this.id, this.nativeLabel, this.englishLabel, this.script);

  final String id;

  /// Rendered in the language's own script as the section heading.
  final String nativeLabel;

  final String englishLabel;

  /// Which face the original has to be set in. Getting this wrong is not a
  /// styling nit — Gujarati set in a Devanagari font is missing glyphs.
  final SourceScript script;

  /// The reader's sub-heading, e.g. `Original Gujarati`.
  String get sectionLabel => 'Original $englishLabel';

  static SourceLanguage fromId(String? id) => SourceLanguage.values.firstWhere(
        (SourceLanguage e) => e.id == id,
        // Defaulting to Sanskrit keeps every existing record and every existing
        // JSON file correct without touching one of them.
        orElse: () => SourceLanguage.sanskrit,
      );
}

/// Which writing system a source language uses, and therefore which font.
enum SourceScript { devanagari, gujarati }

/// The three-script rendering of a single piece of scripture.
///
/// Held as its own value object because the reader screen, the share-sheet and
/// the search index each need a different subset, and because Firestore stores
/// it as a nested `translations` map.
@immutable
class Translations {
  const Translations({
    required this.sanskrit,
    required this.hindiMeaning,
    required this.gujaratiMeaning,
    this.transliteration,
  });

  /// The original verse in Devanagari. Never paraphrased.
  final String sanskrit;

  /// Plain-language Hindi meaning — explanatory, not a literal word gloss.
  final String hindiMeaning;

  /// Plain-language Gujarati meaning.
  final String gujaratiMeaning;

  /// Optional IAST romanisation, shown to readers who cannot read Devanagari.
  final String? transliteration;

  /// Returns the text for [language], or an empty string when that translation
  /// has not been authored yet.
  String forLanguage(AppLanguage language) => switch (language) {
        AppLanguage.sanskrit => sanskrit,
        AppLanguage.hindi => hindiMeaning,
        AppLanguage.gujarati => gujaratiMeaning,
      };

  bool hasLanguage(AppLanguage language) => forLanguage(language).isNotBlank;

  factory Translations.fromJson(Map<String, dynamic> json) => Translations(
        sanskrit: json['sanskrit'] as String? ?? '',
        hindiMeaning: json['hindiMeaning'] as String? ?? '',
        gujaratiMeaning: json['gujaratiMeaning'] as String? ?? '',
        transliteration: json['transliteration'] as String?,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sanskrit': sanskrit,
        'hindiMeaning': hindiMeaning,
        'gujaratiMeaning': gujaratiMeaning,
        if (transliteration != null) 'transliteration': transliteration,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Translations &&
          other.sanskrit == sanskrit &&
          other.hindiMeaning == hindiMeaning &&
          other.gujaratiMeaning == gujaratiMeaning &&
          other.transliteration == transliteration;

  @override
  int get hashCode => Object.hash(sanskrit, hindiMeaning, gujaratiMeaning, transliteration);
}

/// Where a verse sits inside a longer work.
///
/// Present only on verses that belong to a structured text — the Gita, an
/// Upanishad — and null on a standalone stotra, which has no chapter to be in.
@immutable
class ScripturePosition {
  const ScripturePosition({
    required this.workId,
    required this.chapter,
    required this.verse,
    this.speaker,
  });

  /// Foreign key into the scripture index.
  final String workId;

  final int chapter;

  /// The verse label, as a string rather than an int on purpose: the Gita
  /// merges verses into ranges — `12-13`, `42-43` — and forcing those into a
  /// number would either lose the second verse or invent a false position for
  /// it.
  final String verse;

  /// Who is speaking, where the text names them: `Krishna`, `Arjuna`,
  /// `Sanjaya`, `Dhritarashtra`. The Gita is a dialogue, and a reader who
  /// cannot tell who is talking is reading a different book.
  final String? speaker;

  /// `2.47` — the citation form used throughout the UI.
  String get reference => '$chapter.$verse';

  /// Sort key. Verse ranges sort by their first number, so `12-13` lands
  /// between `11` and `14` rather than lexicographically after `119`.
  int get sortKey {
    final Match? leading = RegExp(r'^\d+').firstMatch(verse);
    return leading == null ? 0 : int.parse(leading.group(0)!);
  }

  factory ScripturePosition.fromJson(Map<String, dynamic> json) => ScripturePosition(
        workId: json['workId'] as String? ?? '',
        chapter: (json['chapter'] as num?)?.toInt() ?? 0,
        verse: '${json['verse'] ?? ''}',
        speaker: json['speaker'] as String?,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'workId': workId,
        'chapter': chapter,
        'verse': verse,
        if (speaker != null) 'speaker': speaker,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScripturePosition &&
          other.workId == workId &&
          other.chapter == chapter &&
          other.verse == verse &&
          other.speaker == speaker;

  @override
  int get hashCode => Object.hash(workId, chapter, verse, speaker);
}

/// A single mantra, shloka, stotra or prayer.
///
/// Mirrors a document in the Firestore `content` collection.
///
/// ## Why scripture verses are also [ContentModel]s
///
/// A verse of the Gita could have been its own type, with its own reader,
/// favourite button, audio queue and history entry. It is not, because every
/// one of those would have been a second implementation of something that
/// already works. Instead a verse is a [ContentModel] carrying a [position],
/// and the whole existing stack — reader, favourites, downloads, statistics —
/// operates on it without knowing scripture exists.
///
/// The one thing that differs is *loading*: standalone content is bundled and
/// held in memory, while verses are loaded a chapter at a time. That difference
/// lives in the repository, which is where it belongs.
@immutable
class ContentModel {
  const ContentModel({
    required this.id,
    required this.categoryId,
    required this.title,
    required this.subtitle,
    required this.translations,
    required this.order,
    this.audioUrl,
    this.thumbnail,
    this.tags = const <String>[],
    this.isFeatured = false,
    this.isPopular = false,
    this.isDaily = false,
    this.updatedAt,
    this.position,
    this.scriptureRef,
    this.originalLanguage = SourceLanguage.sanskrit,
  });

  final String id;

  /// Foreign key into `categories`.
  final String categoryId;

  final String title;

  /// Short context line, e.g. `40 verses · Tulsidas` or `Chapter 2, Verse 47`.
  final String subtitle;

  final Translations translations;

  /// Sort position within its category.
  final int order;

  /// Firebase Storage download URL. Null while audio is still being recorded —
  /// the UI must degrade gracefully rather than assume audio exists.
  final String? audioUrl;

  final String? thumbnail;
  final List<String> tags;

  final bool isFeatured;
  final bool isPopular;

  /// Eligible for the "Today's Shloka" rotation.
  final bool isDaily;

  final DateTime? updatedAt;

  /// Set when this item is a verse inside a structured work.
  final ScripturePosition? position;

  /// For a curated extract, the id of the same verse inside the full text.
  ///
  /// This is what lets the reader offer "read this in context" from the
  /// hand-picked `bg_2_47` to its place in the complete Chapter 2 — and it is
  /// why the curated items were left alone rather than folded into the
  /// scripture library. Collections and festivals point at those ids; breaking
  /// them to avoid a duplicated verse would have been a bad trade.
  final String? scriptureRef;

  /// What [Translations.sanskrit] is actually written in.
  ///
  /// Defaults to Sanskrit, so every record authored before this existed stays
  /// correct without being touched. The JSON key that holds the original text
  /// is still named `sanskrit` — renaming it would mean rewriting thirteen
  /// content files and seven hundred Gita verses to fix a label, and the field
  /// has always meant "the original", whatever that original is.
  final SourceLanguage originalLanguage;

  bool get hasAudio => (audioUrl ?? '').isNotBlank;

  bool get isScripture => position != null;

  /// Everything a search query is matched against, pre-folded.
  ///
  /// Includes the Devanagari and Gujarati text so a user typing in their own
  /// script finds results too.
  String get searchHaystack => <String>[
        title,
        subtitle,
        categoryId.replaceAll('_', ' '),
        ...tags,
        translations.sanskrit,
        translations.transliteration ?? '',
        position?.reference ?? '',
        position?.speaker ?? '',
      ].join(' ').searchKey;

  /// Preview line used in list rows and share cards.
  String get preview {
    final String source = translations.sanskrit.isNotBlank
        ? translations.sanskrit
        : translations.hindiMeaning;
    return source.firstLine.truncate(70);
  }

  factory ContentModel.fromJson(Map<String, dynamic> json) => ContentModel(
        id: json['id'] as String,
        categoryId: json['categoryId'] as String? ?? '',
        title: json['title'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        translations: Translations.fromJson(
          (json['translations'] as Map<dynamic, dynamic>?)?.cast<String, dynamic>() ??
              const <String, dynamic>{},
        ),
        order: (json['order'] as num?)?.toInt() ?? 0,
        audioUrl: json['audioUrl'] as String?,
        thumbnail: json['thumbnail'] as String?,
        tags: (json['tags'] as List<dynamic>?)?.cast<String>() ?? const <String>[],
        isFeatured: json['isFeatured'] as bool? ?? false,
        isPopular: json['isPopular'] as bool? ?? false,
        isDaily: json['isDaily'] as bool? ?? false,
        updatedAt: switch (json['updatedAt']) {
          final String s => DateTime.tryParse(s),
          final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
          _ => null,
        },
        position: switch (json['position']) {
          final Map<dynamic, dynamic> p =>
            ScripturePosition.fromJson(p.cast<String, dynamic>()),
          _ => null,
        },
        scriptureRef: json['scriptureRef'] as String?,
        originalLanguage: SourceLanguage.fromId(json['originalLanguage'] as String?),
      );

  factory ContentModel.fromFirestore(String id, Map<String, dynamic> data) =>
      ContentModel.fromJson(<String, dynamic>{...data, 'id': id});

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'categoryId': categoryId,
        'title': title,
        'subtitle': subtitle,
        'translations': translations.toJson(),
        'order': order,
        'audioUrl': audioUrl,
        'thumbnail': thumbnail,
        'tags': tags,
        'isFeatured': isFeatured,
        'isPopular': isPopular,
        'isDaily': isDaily,
        'updatedAt': updatedAt?.toIso8601String(),
        if (position != null) 'position': position!.toJson(),
        if (scriptureRef != null) 'scriptureRef': scriptureRef,
        // Written only when it is not the default, so the thirteen bundled
        // content files and the whole scripture corpus round-trip byte-for-byte
        // rather than gaining a field that says what was already assumed.
        if (originalLanguage != SourceLanguage.sanskrit)
          'originalLanguage': originalLanguage.id,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContentModel &&
          other.id == id &&
          other.title == title &&
          other.order == order &&
          other.translations == translations &&
          other.audioUrl == audioUrl &&
          other.position == position &&
          other.scriptureRef == scriptureRef;

  @override
  int get hashCode =>
      Object.hash(id, title, order, translations, audioUrl, position, scriptureRef);

  @override
  String toString() => 'ContentModel($id, $title)';
}
