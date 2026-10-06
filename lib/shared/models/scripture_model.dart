import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/extensions/string_extensions.dart';
import '../../core/theme/app_colors.dart';

/// One chapter's metadata — everything the UI needs *before* the verses load.
///
/// This is the half of the scripture library that is always in memory. It is
/// deliberately small: a title, a count, and where to find the body. A reader
/// can browse all eighteen chapters of the Gita, see how long each is and how
/// far through they are, without a single verse having been parsed.
@immutable
class ChapterSummary {
  const ChapterSummary({
    required this.workId,
    required this.number,
    required this.title,
    required this.sanskritTitle,
    required this.summary,
    required this.verseCount,
    this.subtitle = '',
  });

  final String workId;
  final int number;

  final String title;
  final String sanskritTitle;

  /// One-line gloss, e.g. `The Yoga of Despondency`.
  final String subtitle;

  /// A paragraph on what happens in this chapter, shown on the work screen.
  final String summary;

  /// Verses in this chapter. Authored in the index rather than derived from the
  /// body, precisely so it can be read without loading the body — and a test
  /// asserts the two agree, which is what stops it drifting into a lie.
  final int verseCount;

  /// `assets/data/scripture/bhagavad_gita/02.json`
  String get assetPath =>
      'assets/data/scripture/$workId/${number.toString().padLeft(2, '0')}.json';

  String get searchHaystack =>
      <String>[title, sanskritTitle, subtitle, summary].join(' ').searchKey;

  factory ChapterSummary.fromJson(String workId, Map<String, dynamic> json) =>
      ChapterSummary(
        workId: workId,
        number: (json['number'] as num?)?.toInt() ?? 0,
        title: json['title'] as String? ?? '',
        sanskritTitle: json['sanskritTitle'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        summary: json['summary'] as String? ?? '',
        verseCount: (json['verseCount'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'number': number,
        'title': title,
        'sanskritTitle': sanskritTitle,
        'subtitle': subtitle,
        'summary': summary,
        'verseCount': verseCount,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChapterSummary &&
          other.workId == workId &&
          other.number == number &&
          other.verseCount == verseCount;

  @override
  int get hashCode => Object.hash(workId, number, verseCount);
}

/// A complete text — the Bhagavad Gita, an Upanishad.
///
/// Distinct from a `CategoryModel`, which groups verses by *deity*. A work is a
/// single composition with an order that matters: you can read the Shiva
/// category in any sequence you like, but Chapter 2 of the Gita answers a
/// question Chapter 1 asks.
@immutable
class ScriptureWork {
  const ScriptureWork({
    required this.id,
    required this.title,
    required this.sanskritTitle,
    required this.subtitle,
    required this.description,
    required this.emoji,
    required this.order,
    required this.chapters,
    this.categoryId,
    this.chapterNoun = 'Chapter',
    this.source = '',
    this.gradient = const <Color>[],
    this.isComplete = false,
    this.authoredChapterCount,
    this.authoredVerseCount,
  });

  final String id;
  final String title;
  final String sanskritTitle;
  final String subtitle;
  final String description;
  final String emoji;
  final int order;

  final List<ChapterSummary> chapters;

  /// The deity category this work sits under, when it has one.
  final String? categoryId;

  /// What a division is called here. The Gita has chapters; an Upanishad may
  /// have a *khanda*, a *valli* or a *mundaka*, and calling those "Chapter 1"
  /// would be a small but real act of flattening.
  final String chapterNoun;

  /// Where the Sanskrit is reproduced from. Shown on the work screen — a
  /// scripture app that will not say where its text came from is asking for
  /// trust it has not earned.
  final String source;

  final List<Color> gradient;

  /// False while chapters are still being added. Drives an honest "17 of 18
  /// chapters" line instead of quietly presenting a partial text as whole.
  final bool isComplete;

  /// How many chapters the finished work has, when that differs from how many
  /// are indexed here.
  ///
  /// This is the denominator of "2 of 18". Authored rather than derived,
  /// because it is a fact about the Gita and not a fact about this app's
  /// current data — and the number a reader needs is the one that tells them
  /// how much of the text is missing, which a count of what is present cannot.
  ///
  /// Null on a complete work, where [chapters] *is* the whole text.
  final int? authoredChapterCount;

  /// The same, for verses — 700 for the Gita.
  final int? authoredVerseCount;

  int get chapterCount => chapters.length;

  /// Total verses across every chapter, from the index — no bodies loaded.
  int get verseCount =>
      chapters.fold(0, (int sum, ChapterSummary c) => sum + c.verseCount);

  /// Chapters in the finished work. Falls back to what is indexed, so a work
  /// that forgets to declare it reads as complete rather than as `0 of null`.
  int get fullChapterCount => authoredChapterCount ?? chapterCount;

  int get fullVerseCount => authoredVerseCount ?? verseCount;

  /// True when chapters are genuinely missing, as opposed to merely flagged.
  ///
  /// Checked against the counts rather than trusting [isComplete] alone: the
  /// two disagreeing is an authoring slip, and the safer reading of a
  /// disagreement is that something is missing.
  bool get isPartial => !isComplete || fullChapterCount > chapterCount;

  List<Color> get colors => gradient.length >= 2
      ? gradient
      : (categoryId != null ? AppColors.gradientFor(categoryId!) : AppColors.defaultGradient);

  ChapterSummary? chapter(int number) {
    for (final ChapterSummary c in chapters) {
      if (c.number == number) return c;
    }
    return null;
  }

  /// The chapter after [number], or null at the end of the work.
  ChapterSummary? chapterAfter(int number) {
    ChapterSummary? best;
    for (final ChapterSummary c in chapters) {
      if (c.number <= number) continue;
      if (best == null || c.number < best.number) best = c;
    }
    return best;
  }

  ChapterSummary? chapterBefore(int number) {
    ChapterSummary? best;
    for (final ChapterSummary c in chapters) {
      if (c.number >= number) continue;
      if (best == null || c.number > best.number) best = c;
    }
    return best;
  }

  String get searchHaystack =>
      <String>[title, sanskritTitle, subtitle, description].join(' ').searchKey;

  factory ScriptureWork.fromJson(Map<String, dynamic> json) {
    final String id = json['id'] as String;

    final List<ChapterSummary> chapters = <ChapterSummary>[
      for (final dynamic entry in (json['chapters'] as List<dynamic>?) ?? const <dynamic>[])
        if (entry is Map<dynamic, dynamic>)
          ChapterSummary.fromJson(id, entry.cast<String, dynamic>()),
    ]..sort((ChapterSummary a, ChapterSummary b) => a.number.compareTo(b.number));

    return ScriptureWork(
      id: id,
      title: json['title'] as String? ?? '',
      sanskritTitle: json['sanskritTitle'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      description: json['description'] as String? ?? '',
      emoji: json['emoji'] as String? ?? '📜',
      order: (json['order'] as num?)?.toInt() ?? 0,
      chapters: List<ChapterSummary>.unmodifiable(chapters),
      categoryId: json['categoryId'] as String?,
      chapterNoun: json['chapterNoun'] as String? ?? 'Chapter',
      source: json['source'] as String? ?? '',
      gradient: _parseGradient(json['gradient']),
      isComplete: json['isComplete'] as bool? ?? false,
      authoredChapterCount: (json['authoredChapterCount'] as num?)?.toInt(),
      authoredVerseCount: (json['authoredVerseCount'] as num?)?.toInt(),
    );
  }

  static List<Color> _parseGradient(Object? raw) {
    if (raw is! List<dynamic>) return const <Color>[];

    final List<Color> parsed = <Color>[];
    for (final dynamic value in raw) {
      if (value is! String) continue;
      final String hex = value.replaceFirst('#', '');
      if (hex.length != 6) continue;
      final int? rgb = int.tryParse(hex, radix: 16);
      if (rgb != null) parsed.add(Color(0xFF000000 | rgb));
    }
    return parsed.length >= 2 ? parsed : const <Color>[];
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'sanskritTitle': sanskritTitle,
        'subtitle': subtitle,
        'description': description,
        'emoji': emoji,
        'order': order,
        'categoryId': categoryId,
        'chapterNoun': chapterNoun,
        'source': source,
        'isComplete': isComplete,
        if (authoredChapterCount != null) 'authoredChapterCount': authoredChapterCount,
        if (authoredVerseCount != null) 'authoredVerseCount': authoredVerseCount,
        'chapters': chapters.map((ChapterSummary c) => c.toJson()).toList(growable: false),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScriptureWork &&
          other.id == id &&
          listEquals(other.chapters, chapters);

  @override
  int get hashCode => Object.hash(id, chapters.length);
}

/// How far a reader has got through one work.
///
/// Counts *distinct verses opened*, not a percentage of time spent, and never
/// decreases. Scripture is not a progress bar to be completed — but "you have
/// read 63 of the 700" is a genuinely useful thing to be told, and it is the
/// only number here that could not be derived from the reader's own memory.
@immutable
class WorkProgress {
  const WorkProgress({
    required this.workId,
    required this.versesRead,
    required this.totalVerses,
    this.lastChapter,
    this.lastVerseId,
  });

  final String workId;
  final int versesRead;
  final int totalVerses;

  /// Where to resume.
  final int? lastChapter;
  final String? lastVerseId;

  bool get hasStarted => versesRead > 0;

  /// Clamped to 1.0: a work whose chapter list shrank in an update must not
  /// report 112%.
  double get fraction =>
      totalVerses <= 0 ? 0 : (versesRead / totalVerses).clamp(0.0, 1.0);

  int get percent => (fraction * 100).round();
}
