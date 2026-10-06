import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/extensions/string_extensions.dart';
import '../../core/theme/app_colors.dart';

/// One way a festival is traditionally observed.
///
/// Kept as structured pairs rather than one prose blob so the detail screen can
/// render them as a list, and so a reader skimming for "what do I actually do
/// today" finds it without reading three paragraphs.
@immutable
class FestivalObservance {
  const FestivalObservance({required this.title, required this.description});

  final String title;
  final String description;

  factory FestivalObservance.fromJson(Map<String, dynamic> json) => FestivalObservance(
        title: json['title'] as String? ?? '',
        description: json['description'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'description': description,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FestivalObservance &&
          other.title == title &&
          other.description == description;

  @override
  int get hashCode => Object.hash(title, description);
}

/// A festival in the Hindu calendar, with the verses that belong to it.
///
/// ## Why dates are a table and not a formula
///
/// Almost every festival here falls on a *tithi* in a lunisolar calendar, not
/// on a fixed Gregorian date — Mahashivratri is Phalguna Krishna Chaturdashi,
/// which lands somewhere in February or March depending on the year. Deriving
/// that correctly needs a full panchang computation: true lunar longitudes,
/// sunrise at the observer's latitude, and a regional convention for which day
/// "owns" a tithi that spans two sunrises. Approximating it would produce
/// dates that are wrong by a day, occasionally, unpredictably — the single
/// worst failure mode for this feature, because a wrong date is indistinguishable
/// from a right one until the user misses the festival.
///
/// So dates are authored, one row per year, in `assets/data/festivals.json`.
/// The table is finite by construction, which the whole feature is built to
/// handle: past the last authored year a festival still appears with its
/// description, its verses and its [lunarRule], and simply shows no countdown.
/// See [nextOccurrence] returning null — that is a supported state, not an
/// error path.
@immutable
class FestivalModel {
  const FestivalModel({
    required this.id,
    required this.title,
    required this.sanskritTitle,
    required this.subtitle,
    required this.description,
    required this.emoji,
    required this.order,
    required this.lunarRule,
    required this.dates,
    this.durationDays = 1,
    this.categoryId,
    this.contentIds = const <String>[],
    this.observances = const <FestivalObservance>[],
    this.greeting = '',
    this.gradient = const <Color>[],
  });

  final String id;
  final String title;

  /// The name in Devanagari, e.g. `महाशिवरात्रि`.
  final String sanskritTitle;

  final String subtitle;
  final String description;
  final String emoji;

  /// Position in the festival year, authored roughly chronologically. Used only
  /// for the "all festivals" listing; the upcoming rail sorts by real date.
  final int order;

  /// The rule in the traditional calendar, e.g. `Phalguna · Krishna Chaturdashi`.
  ///
  /// This is what stays true when the date table runs out, and it is the thing
  /// a reader can take to a panchang to look the year up themselves.
  final String lunarRule;

  /// Start date per Gregorian year, at local midnight. Sparse by design.
  final Map<int, DateTime> dates;

  /// How many days the festival runs, inclusive of the start. Navratri is 9,
  /// Diwali is 5, most are 1.
  final int durationDays;

  /// The deity category this festival belongs to, when it has one. Drives the
  /// gradient fallback and gives the detail screen somewhere to send a reader
  /// who wants more than the festival's own selection.
  final String? categoryId;

  /// Verses for the day, in reading order.
  final List<String> contentIds;

  final List<FestivalObservance> observances;

  /// A traditional greeting, shown in Devanagari on the detail header.
  final String greeting;

  /// The authored pair from `festivals.json`, or empty to inherit the
  /// category's gradient via [colors].
  final List<Color> gradient;

  int get itemCount => contentIds.length;

  bool get isMultiDay => durationDays > 1;

  List<Color> get colors => gradient.length >= 2
      ? gradient
      : (categoryId != null ? AppColors.gradientFor(categoryId!) : AppColors.defaultGradient);

  String get searchHaystack =>
      <String>[title, sanskritTitle, subtitle, description, lunarRule].join(' ').searchKey;

  /// Years the table covers, ascending.
  List<int> get knownYears => dates.keys.toList()..sort();

  bool get hasDates => dates.isNotEmpty;

  /// The last year this festival has an authored date for, or null.
  int? get lastKnownYear => hasDates ? knownYears.last : null;

  /// The occurrence for [year], or null if the table does not cover it.
  FestivalOccurrence? occurrenceIn(int year) {
    final DateTime? start = dates[year];
    if (start == null) return null;

    return FestivalOccurrence(
      festival: this,
      start: start,
      end: start.add(Duration(days: durationDays - 1)),
    );
  }

  /// The occurrence that is either running now or is next to come, relative to
  /// [today].
  ///
  /// A festival that started yesterday and runs nine days is still *the*
  /// current occurrence — this compares against the end date, not the start,
  /// so Navratri does not vanish from the app on its second morning.
  ///
  /// Returns null when the date table has run out, which the UI renders as the
  /// festival's lunar rule instead of a countdown.
  FestivalOccurrence? nextOccurrence(DateTime today) {
    final DateTime day = dateOnly(today);

    FestivalOccurrence? best;
    for (final int year in knownYears) {
      final FestivalOccurrence? occurrence = occurrenceIn(year);
      if (occurrence == null || occurrence.end.isBefore(day)) continue;
      if (best == null || occurrence.start.isBefore(best.start)) best = occurrence;
    }
    return best;
  }

  factory FestivalModel.fromJson(Map<String, dynamic> json) => FestivalModel(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        sanskritTitle: json['sanskritTitle'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        description: json['description'] as String? ?? '',
        emoji: json['emoji'] as String? ?? '🪔',
        order: (json['order'] as num?)?.toInt() ?? 0,
        lunarRule: json['lunarRule'] as String? ?? '',
        dates: _parseDates(json['dates']),
        durationDays: (json['durationDays'] as num?)?.toInt().clamp(1, 31) ?? 1,
        categoryId: json['categoryId'] as String?,
        contentIds:
            (json['contentIds'] as List<dynamic>?)?.cast<String>() ?? const <String>[],
        observances: _parseObservances(json['observances']),
        greeting: json['greeting'] as String? ?? '',
        gradient: _parseGradient(json['gradient']),
      );

  /// Parses `{"2026": "2026-02-15"}`.
  ///
  /// A malformed row is dropped rather than defaulted — a festival with one
  /// missing year shows no countdown that year, which is recoverable. A
  /// festival with a *guessed* date is not.
  static Map<int, DateTime> _parseDates(Object? raw) {
    if (raw is! Map<dynamic, dynamic>) return const <int, DateTime>{};

    final Map<int, DateTime> parsed = <int, DateTime>{};
    raw.forEach((dynamic key, dynamic value) {
      final int? year = int.tryParse('$key');
      if (year == null || value is! String) return;

      final DateTime? date = DateTime.tryParse(value);
      if (date == null) return;

      // Ignore a row filed under a year its date does not fall in — that is a
      // transcription slip, and silently honouring it puts Diwali in the wrong
      // year's countdown.
      if (date.year != year) return;

      parsed[year] = DateTime(date.year, date.month, date.day);
    });
    return parsed;
  }

  static List<FestivalObservance> _parseObservances(Object? raw) {
    if (raw is! List<dynamic>) return const <FestivalObservance>[];

    return <FestivalObservance>[
      for (final dynamic entry in raw)
        if (entry is Map<dynamic, dynamic>)
          FestivalObservance.fromJson(entry.cast<String, dynamic>()),
    ];
  }

  /// Parses `["#RRGGBB", "#RRGGBB"]`; anything malformed falls back to the
  /// category gradient via [colors].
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
        'lunarRule': lunarRule,
        'dates': <String, String>{
          for (final MapEntry<int, DateTime> e in dates.entries)
            '${e.key}': _iso(e.value),
        },
        'durationDays': durationDays,
        'categoryId': categoryId,
        'contentIds': contentIds,
        'observances':
            observances.map((FestivalObservance o) => o.toJson()).toList(growable: false),
        'greeting': greeting,
        'gradient': gradient.map(_hexOf).toList(growable: false),
      };

  /// `#RRGGBB`, the form [_parseGradient] reads back.
  ///
  /// Round-tripping the gradient matters now that a festival can be cached and
  /// edited rather than only ever read from the bundle: without this, saving a
  /// festival silently drops its colours and the detail header falls back to
  /// the category gradient — a change nobody asked for and nobody would connect
  /// to the edit that caused it.
  static String _hexOf(Color color) {
    String pair(double channel) =>
        (channel * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    return '#${pair(color.r)}${pair(color.g)}${pair(color.b)}'.toUpperCase();
  }

  static String _iso(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FestivalModel &&
          other.id == id &&
          other.durationDays == durationDays &&
          mapEquals(other.dates, dates) &&
          listEquals(other.contentIds, contentIds);

  @override
  int get hashCode => Object.hash(id, durationDays, dates.length, contentIds.length);
}

/// A festival pinned to a specific year's dates.
///
/// The model holds the whole table; this holds the one occurrence the UI is
/// currently talking about, so no widget has to carry a year around beside a
/// festival and keep the two in step.
@immutable
class FestivalOccurrence {
  const FestivalOccurrence({
    required this.festival,
    required this.start,
    required this.end,
  });

  final FestivalModel festival;

  /// Local date-only, inclusive.
  final DateTime start;
  final DateTime end;

  int get year => start.year;

  bool get isMultiDay => end.isAfter(start);

  /// Whole days from [today] to [start]. Negative once the festival has begun.
  int daysUntil(DateTime today) => _dayNumber(start) - _dayNumber(today);

  /// True on any day of the festival, including the middle of a nine-day one.
  bool isOngoing(DateTime today) {
    final int day = _dayNumber(today);
    return day >= _dayNumber(start) && day <= _dayNumber(end);
  }

  bool isToday(DateTime today) => _dayNumber(today) == _dayNumber(start);

  /// Which day of a multi-day festival [today] is — 1-based, null if outside.
  int? dayIndex(DateTime today) {
    if (!isOngoing(today)) return null;
    return _dayNumber(today) - _dayNumber(start) + 1;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FestivalOccurrence &&
          other.festival.id == festival.id &&
          other.start == start &&
          other.end == end;

  @override
  int get hashCode => Object.hash(festival.id, start, end);
}

/// Strips the time from [value], keeping it in the local zone.
DateTime dateOnly(DateTime value) => DateTime(value.year, value.month, value.day);

/// Days since the epoch, counted in UTC.
///
/// Local `DateTime.difference().inDays` truncates, so a daylight-saving day of
/// 23 hours makes "tomorrow" read as 0 days away. Counting in UTC removes the
/// variable-length day from the arithmetic entirely.
int _dayNumber(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
