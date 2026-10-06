import 'package:flutter/foundation.dart';

/// One day's reading activity.
///
/// Phase 1 tracked cumulative totals only, which cannot answer "how much did I
/// read *this week*". This is the per-day aggregate the dashboard needs, kept
/// deliberately small — one short record per active day, so a decade of daily
/// use is still a few hundred kilobytes.
@immutable
class DailyActivity {
  const DailyActivity({
    required this.date,
    this.seconds = 0,
    this.opens = 0,
    this.completions = 0,
  });

  /// Local calendar date, normalised to midnight.
  ///
  /// Local rather than UTC on purpose: someone reading at 11pm expects it to
  /// count for today, not tomorrow.
  final DateTime date;

  final int seconds;

  /// How many shlokas were opened. Distinct from [completions] because opening
  /// and finishing are different acts.
  final int opens;
  final int completions;

  bool get isEmpty => seconds == 0 && opens == 0;

  /// `2026-03-12` — the storage key. Sorts lexicographically as it sorts
  /// chronologically, which is what makes range queries trivial.
  String get key => keyFor(date);

  static String keyFor(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  /// Midnight-normalised local date for [time].
  static DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

  DailyActivity copyWith({int? seconds, int? opens, int? completions}) => DailyActivity(
        date: date,
        seconds: seconds ?? this.seconds,
        opens: opens ?? this.opens,
        completions: completions ?? this.completions,
      );

  /// This device's figures plus every other device's, for the same day.
  ///
  /// Reading time is the one statistic here that cannot be merged by picking a
  /// winner. Twelve minutes on a phone and five on a tablet is seventeen
  /// minutes; "12" and "5" are both wrong, and taking the larger — the obvious
  /// last-write-wins fix — quietly loses the smaller every time.
  ///
  /// So each device reports only its own share, into its own slot, and the
  /// total is this sum. That makes it correct *and* idempotent: running a sync
  /// twice rewrites the same slot with the same number rather than adding it
  /// again, which a running total could never survive.
  ///
  /// [others] holds the per-device maps as stored. This device's own entry must
  /// not be among them, or its reading is counted twice.
  static DailyActivity sumAcrossDevices({
    required DailyActivity own,
    required Iterable<Object?> others,
  }) {
    DailyActivity total = own;

    for (final Object? entry in others) {
      if (entry is! Map<dynamic, dynamic>) continue;
      total = total.copyWith(
        seconds: total.seconds + ((entry['seconds'] as num?)?.toInt() ?? 0),
        opens: total.opens + ((entry['opens'] as num?)?.toInt() ?? 0),
        completions: total.completions + ((entry['completions'] as num?)?.toInt() ?? 0),
      );
    }
    return total;
  }

  factory DailyActivity.fromJson(Map<String, dynamic> json) => DailyActivity(
        date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
        seconds: (json['seconds'] as num?)?.toInt() ?? 0,
        opens: (json['opens'] as num?)?.toInt() ?? 0,
        completions: (json['completions'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'date': DateTime(date.year, date.month, date.day).toIso8601String(),
        'seconds': seconds,
        'opens': opens,
        'completions': completions,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyActivity &&
          other.key == key &&
          other.seconds == seconds &&
          other.opens == opens &&
          other.completions == completions;

  @override
  int get hashCode => Object.hash(key, seconds, opens, completions);
}

/// A contiguous window of days, gaps filled with zero-value entries.
///
/// Filling the gaps in the *model* rather than the chart is what keeps the
/// painter simple: it can assume one bar per day and index by position, with no
/// date arithmetic and no missing-column special case.
@immutable
class ActivityWindow {
  const ActivityWindow({required this.days});

  /// Oldest first.
  final List<DailyActivity> days;

  /// Builds a window of [length] days ending on [endingOn] (default today).
  factory ActivityWindow.build({
    required Map<String, DailyActivity> byKey,
    required int length,
    DateTime? endingOn,
  }) {
    final DateTime end = DailyActivity.dayOf(endingOn ?? DateTime.now());

    return ActivityWindow(
      days: <DailyActivity>[
        for (int i = length - 1; i >= 0; i--)
          () {
            final DateTime day = end.subtract(Duration(days: i));
            return byKey[DailyActivity.keyFor(day)] ?? DailyActivity(date: day);
          }(),
      ],
    );
  }

  int get totalSeconds =>
      days.fold(0, (int sum, DailyActivity d) => sum + d.seconds);

  int get totalOpens => days.fold(0, (int sum, DailyActivity d) => sum + d.opens);

  int get activeDays => days.where((DailyActivity d) => !d.isEmpty).length;

  /// The busiest day's seconds, used to scale the chart.
  ///
  /// Returns at least 1 so a window of all-zero days cannot divide by zero and
  /// produce NaN bar heights.
  int get peakSeconds {
    int peak = 0;
    for (final DailyActivity day in days) {
      if (day.seconds > peak) peak = day.seconds;
    }
    return peak == 0 ? 1 : peak;
  }

  bool get isEmpty => days.every((DailyActivity d) => d.isEmpty);

  /// Mean seconds across *active* days only.
  ///
  /// Averaging over all days would punish someone who reads deeply twice a week
  /// with a number that looks like failure. This answers "when I read, how long
  /// for", which is the more useful and more encouraging question.
  int get averageActiveSeconds {
    final int active = activeDays;
    return active == 0 ? 0 : totalSeconds ~/ active;
  }
}

/// Reading time attributed to one category.
@immutable
class CategoryActivity {
  const CategoryActivity({
    required this.categoryId,
    required this.title,
    required this.emoji,
    required this.seconds,
    required this.items,
  });

  final String categoryId;
  final String title;
  final String emoji;
  final int seconds;

  /// Distinct shlokas read from this category.
  final int items;
}
