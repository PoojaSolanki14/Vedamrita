import 'package:flutter/foundation.dart';

/// One entry in the reader's history.
///
/// Powers three separate features from a single record: "Continue Reading"
/// (the most recent entry with `progress < 1`), "Recently Viewed" (ordered by
/// [lastReadAt]) and the reading-time statistic on the profile.
@immutable
class ReadingHistoryEntry {
  const ReadingHistoryEntry({
    required this.contentId,
    required this.categoryId,
    required this.title,
    required this.subtitle,
    required this.lastReadAt,
    this.progress = 0,
    this.secondsRead = 0,
    this.openCount = 1,
    this.pendingSync = false,
  });

  final String contentId;
  final String categoryId;
  final String title;
  final String subtitle;
  final DateTime lastReadAt;

  /// Scroll position through the shloka, `0.0`–`1.0`.
  final double progress;

  /// Cumulative seconds spent on this shloka across all opens.
  final int secondsRead;

  final int openCount;
  final bool pendingSync;

  /// True once the reader has scrolled to (or near) the end.
  ///
  /// The 0.95 threshold rather than 1.0 accounts for bottom padding — a reader
  /// who has seen the last line of a verse has finished it, even if a few
  /// pixels of whitespace remain below.
  bool get isComplete => progress >= 0.95;

  ReadingHistoryEntry copyWith({
    DateTime? lastReadAt,
    double? progress,
    int? secondsRead,
    int? openCount,
    bool? pendingSync,
  }) =>
      ReadingHistoryEntry(
        contentId: contentId,
        categoryId: categoryId,
        title: title,
        subtitle: subtitle,
        lastReadAt: lastReadAt ?? this.lastReadAt,
        // Progress only ever moves forward: re-opening a finished shloka and
        // reading the first line again must not reset it to 5%.
        progress: progress == null ? this.progress : (progress > this.progress ? progress : this.progress),
        secondsRead: secondsRead ?? this.secondsRead,
        openCount: openCount ?? this.openCount,
        pendingSync: pendingSync ?? this.pendingSync,
      );

  factory ReadingHistoryEntry.fromJson(Map<String, dynamic> json) => ReadingHistoryEntry(
        contentId: json['contentId'] as String,
        categoryId: json['categoryId'] as String? ?? '',
        title: json['title'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        lastReadAt: DateTime.tryParse(json['lastReadAt'] as String? ?? '') ?? DateTime.now(),
        progress: (json['progress'] as num?)?.toDouble() ?? 0,
        secondsRead: (json['secondsRead'] as num?)?.toInt() ?? 0,
        openCount: (json['openCount'] as num?)?.toInt() ?? 1,
        pendingSync: json['pendingSync'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'contentId': contentId,
        'categoryId': categoryId,
        'title': title,
        'subtitle': subtitle,
        'lastReadAt': lastReadAt.toIso8601String(),
        'progress': progress,
        'secondsRead': secondsRead,
        'openCount': openCount,
        'pendingSync': pendingSync,
      };

  Map<String, dynamic> toFirestore() => <String, dynamic>{
        'contentId': contentId,
        'categoryId': categoryId,
        'title': title,
        'subtitle': subtitle,
        'lastReadAt': lastReadAt.toIso8601String(),
        'progress': progress,
        'secondsRead': secondsRead,
        'openCount': openCount,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReadingHistoryEntry &&
          other.contentId == contentId &&
          other.lastReadAt == lastReadAt &&
          other.progress == progress &&
          other.secondsRead == secondsRead;

  @override
  int get hashCode => Object.hash(contentId, lastReadAt, progress, secondsRead);
}
