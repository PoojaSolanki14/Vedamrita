import 'package:flutter/foundation.dart';

import '../../core/l10n/gujarati_calendar.dart';

/// One day of the panchang, as the Gujarati calendar reads it.
///
/// ## Why this is fetched and not computed
///
/// A tithi is the moon's elongation from the sun crossed into one of thirty
/// 12° arcs, evaluated *at local sunrise* — so the same instant is one tithi in
/// Ahmedabad and another in New Jersey, and getting it right needs true lunar
/// longitude plus sunrise at the observer's latitude. [FestivalModel] takes the
/// other road and ships an authored date table precisely because approximating
/// that is worse than not doing it. This screen wants every day of every month,
/// which no table can cover, so it asks a panchang service instead.
///
/// The cost is honest and is designed for rather than hidden: with no network
/// and no cached month, there is no tithi. The calendar still draws — the
/// Gregorian grid needs nobody's permission — and says what is missing.
@immutable
class PanchangDay {
  const PanchangDay({
    required this.date,
    required this.tithiNumber,
    required this.tithiSanskritName,
    required this.isSud,
    required this.amantaMonthSanskrit,
    required this.isAdhikaMonth,
    required this.chaitradiSamvat,
    this.tithiEndsAt,
    this.nakshatraNumber,
    this.nakshatraSanskritName = '',
    this.nakshatraEndsAt,
    this.yogaName = '',
    this.karanaName = '',
    this.sunrise,
    this.sunset,
    this.moonrise,
    this.moonset,
    this.rituSanskrit = '',
    this.ayana = '',
    this.rahuKalam,
    this.isRiktaTithi = false,
  });

  /// Local midnight of the Gregorian day this panchang describes.
  final DateTime date;

  /// The tithi index **as the API numbers it: 1–30 across the whole lunar
  /// month**, not 1–15 within the fortnight. Krishna Pratipada arrives here as
  /// 16 and Amavasya as 30.
  ///
  /// Stored raw rather than pre-converted so the conversion lives in exactly
  /// one place ([tithiInPaksha]) and a future provider that numbers 1–15 can be
  /// adapted at the parse boundary instead of everywhere downstream.
  final int tithiNumber;

  /// The API's own name, e.g. `Chaturdashi`. Kept as the fallback for when
  /// [gujaratiTithi] cannot name the index — showing the Sanskrit is honest,
  /// showing a guessed Gujarati name is not.
  final String tithiSanskritName;

  /// True for the bright fortnight (Shukla / સુદ), false for the dark one.
  final bool isSud;

  /// The Amanta lunar month, in the API's Sanskrit spelling.
  ///
  /// Amanta — the month ending at the new moon — is the right choice here and
  /// not a preference: Gujarat keeps Amanta months, so Bhadarvo Vad runs to
  /// Amas and *then* Aso begins. The Purnimanta reading used across North India
  /// would put the same dark fortnight in the following month and shift every
  /// Vad date by a fortnight.
  ///
  /// Note this differs from the festival screen, which follows Purnimanta — see
  /// `FestivalDatesNote`. The two are describing different traditions, not
  /// disagreeing.
  final String amantaMonthSanskrit;

  /// True when this is an intercalary (leap) month — અધિક માસ.
  final bool isAdhikaMonth;

  /// Vikram Samvat as the API reports it, which is the **Chaitradi** reckoning
  /// used across North India — the year rolls over at Chaitra Sud 1.
  ///
  /// Gujarat does not use this. See [gujaratiSamvat], which is what the UI
  /// shows; this field is kept because it is what was actually received, and
  /// silently storing only the converted value would make a future bug in the
  /// conversion impossible to diagnose from the cache.
  final int chaitradiSamvat;

  /// When this tithi gives way to the next, in local time. Null when the
  /// provider did not say.
  final DateTime? tithiEndsAt;

  final int? nakshatraNumber;
  final String nakshatraSanskritName;
  final DateTime? nakshatraEndsAt;

  final String yogaName;
  final String karanaName;

  final DateTime? sunrise;
  final DateTime? sunset;
  final DateTime? moonrise;
  final DateTime? moonset;

  final String rituSanskrit;
  final String ayana;

  /// The inauspicious window, when the provider gives one.
  final PanchangWindow? rahuKalam;

  /// Rikta tithis — 4th, 9th, 14th — are traditionally avoided for beginnings.
  final bool isRiktaTithi;

  // -------------------------------------------------------------------------
  // Derived — the Gujarati reading
  // -------------------------------------------------------------------------

  /// The tithi numbered 1–15 within its own fortnight, which is how a Gujarati
  /// calendar states it: Vad 14, not tithi 29.
  int get tithiInPaksha => tithiNumber > 15 ? tithiNumber - 15 : tithiNumber;

  /// સુદ or વદ.
  GujaratiName get paksha => isSud ? pakshaSud : pakshaVad;

  /// The tithi in Gujarati, or null when the index is unrecognised.
  GujaratiName? get tithi => gujaratiTithi(tithiInPaksha, isSud: isSud);

  /// The lunar month in Gujarati, or null when the spelling is unrecognised.
  GujaratiName? get month => gujaratiMonth(amantaMonthSanskrit);

  GujaratiName? get nakshatra => nakshatraNumber == null
      ? null
      : gujaratiNakshatra(nakshatraNumber!);

  GujaratiName? get ritu => gujaratiRitu(rituSanskrit);

  /// Vikram Samvat in the **Kartikadi** reckoning Gujarat keeps.
  ///
  /// The Gujarati year turns on Kartak Sud 1 — Bestu Varas, the morning after
  /// Diwali — while the Chaitradi year the API reports turns five months
  /// earlier at Chaitra Sud 1. So for the stretch from Chaitra through Aso the
  /// Gujarati year is one behind, and from Kartak through Fagan the two agree.
  ///
  /// Verified against the API rather than reasoned about: 2026-11-10 is Kartak
  /// Sud 1 and reports 2083, which is exactly the Bestu Varas that begins
  /// Gujarati VS 2083; 2026-09-12, five months earlier in Bhadarvo, also
  /// reports 2083 and must read as Gujarati 2082.
  int get gujaratiSamvat {
    final GujaratiName? m = month;
    if (m == null) return chaitradiSamvat;

    const Set<String> chaitraToAso = <String>{
      'Chaitra', 'Vaishakh', 'Jeth', 'Ashadh', 'Shravan', 'Bhadarvo', 'Aso',
    };
    return chaitraToAso.contains(m.latin) ? chaitradiSamvat - 1 : chaitradiSamvat;
  }

  /// `ભાદરવો સુદ ૧૧`, the way the day is actually said.
  String get gujaratiLabel {
    final String monthName = month?.gujarati ?? amantaMonthSanskrit;
    final String prefix = isAdhikaMonth ? 'અધિક ' : '';
    final String tithiName = tithi?.gujarati ?? tithiSanskritName;
    return '$prefix$monthName ${paksha.gujarati} $tithiName';
  }

  /// `Bhadarvo Sud 11` — the romanised reading of [gujaratiLabel].
  String get latinLabel {
    final String monthName = month?.latin ?? amantaMonthSanskrit;
    final String prefix = isAdhikaMonth ? 'Adhik ' : '';
    return '$prefix$monthName ${paksha.latin} $tithiInPaksha';
  }

  /// The short label that fits under a date in the month grid — the tithi
  /// alone, in Gujarati numerals, e.g. `૧૧`. Poonam and Amas get their names
  /// instead of `૧૫`, because those two are what people actually scan for.
  String get gridLabel {
    if (tithiInPaksha == 15) return isSud ? tithiPoonam.gujarati : tithiAmas.gujarati;
    return gujaratiNumerals(tithiInPaksha);
  }

  /// True on the two days the whole grid is read for.
  bool get isPoonam => isSud && tithiInPaksha == 15;
  bool get isAmas => !isSud && tithiInPaksha == 15;

  /// True on Kartak Sud 1 — Bestu Varas, the Gujarati new year.
  bool get isGujaratiNewYear =>
      isSud && tithiInPaksha == 1 && month?.latin == 'Kartak' && !isAdhikaMonth;

  // -------------------------------------------------------------------------
  // Serialisation
  //
  // Round-trips through the Hive cache, so `fromJson` must accept its own
  // `toJson` as well as the API's payload. It does: the field names below are
  // the API's, and the parse is written to tolerate either shape.
  // -------------------------------------------------------------------------

  /// Parses the `panchang` object of an API response.
  ///
  /// [date] is passed in rather than trusted from the payload: the request was
  /// made for a specific local day, and a provider echoing a timezone-shifted
  /// date back would otherwise file the result under the wrong grid cell.
  factory PanchangDay.fromApi(Map<String, dynamic> json, DateTime date) {
    final Map<String, dynamic> tithi = _mapAt(json, 'tithi');
    final Map<String, dynamic> nakshatra = _mapAt(json, 'nakshatra');
    final Map<String, dynamic> month = _mapAt(json, 'month');
    final Map<String, dynamic> samvat = _mapAt(json, 'samvat');
    final Map<String, dynamic> inauspicious = _mapAt(json, 'inauspicious');
    final Map<String, dynamic> rahu = _mapAt(inauspicious, 'rahu_kalam');

    final String paksha = (json['paksha'] as String? ?? '').toLowerCase();
    final String amanta = month['amanta'] as String? ?? '';

    return PanchangDay(
      date: DateTime(date.year, date.month, date.day),
      tithiNumber: _intAt(tithi, 'number') ?? 0,
      tithiSanskritName: tithi['name'] as String? ?? '',
      // Default to the bright fortnight only when the field is missing
      // entirely; an unrecognised value is far likelier to be a dark-fortnight
      // synonym ("Krsna", "Vadya") than a bright one.
      isSud: paksha.isEmpty ? true : paksha.startsWith('s') || paksha.startsWith('bright'),
      amantaMonthSanskrit: amanta,
      // Either the structured flag or the name's own prefix. Providers disagree
      // about which one carries it, and a leap month shown as an ordinary one
      // is a month-long error.
      isAdhikaMonth: (month['adhika'] as bool? ?? false) || isAdhikaMonthName(amanta),
      chaitradiSamvat: _intAt(samvat, 'vikrama') ?? 0,
      tithiEndsAt: _parseClock(tithi['end'], date),
      nakshatraNumber: _intAt(nakshatra, 'number'),
      nakshatraSanskritName: nakshatra['name'] as String? ?? '',
      nakshatraEndsAt: _parseClock(nakshatra['end'], date),
      yogaName: _mapAt(json, 'yoga')['name'] as String? ?? '',
      karanaName: _mapAt(json, 'karana')['name'] as String? ?? '',
      sunrise: _parseClock(json['sunrise'], date),
      sunset: _parseClock(json['sunset'], date),
      moonrise: _parseClock(json['moonrise'], date),
      moonset: _parseClock(json['moonset'], date),
      rituSanskrit: json['ritu'] as String? ?? '',
      ayana: json['ayana'] as String? ?? '',
      rahuKalam: _parseRange(rahu, date),
      isRiktaTithi: tithi['rikta'] as bool? ?? false,
    );
  }

  /// The cache shape. Deliberately the API's own field names, so a cached
  /// record and a fresh response are the same thing to [fromApi] and the cache
  /// needs no second parser to drift out of sync with the first.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'date': _isoDate(date),
        'paksha': isSud ? 'Shukla' : 'Krishna',
        'tithi': <String, dynamic>{
          'number': tithiNumber,
          'name': tithiSanskritName,
          'rikta': isRiktaTithi,
          'end': _clockOrNull(tithiEndsAt),
        },
        'nakshatra': <String, dynamic>{
          'number': nakshatraNumber,
          'name': nakshatraSanskritName,
          'end': _clockOrNull(nakshatraEndsAt),
        },
        'yoga': <String, dynamic>{'name': yogaName},
        'karana': <String, dynamic>{'name': karanaName},
        'month': <String, dynamic>{'amanta': amantaMonthSanskrit, 'adhika': isAdhikaMonth},
        'samvat': <String, dynamic>{'vikrama': chaitradiSamvat},
        'sunrise': _clockOrNull(sunrise),
        'sunset': _clockOrNull(sunset),
        'moonrise': _clockOrNull(moonrise),
        'moonset': _clockOrNull(moonset),
        'ritu': rituSanskrit,
        'ayana': ayana,
        'inauspicious': <String, dynamic>{
          'rahu_kalam': <String, dynamic>{
            'start': _clockOrNull(rahuKalam?.start),
            'end': _clockOrNull(rahuKalam?.end),
          },
        },
      };

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static Map<String, dynamic> _mapAt(Map<String, dynamic> json, String key) {
    final Object? value = json[key];
    return value is Map ? value.cast<String, dynamic>() : const <String, dynamic>{};
  }

  static int? _intAt(Map<String, dynamic> json, String key) {
    final Object? value = json[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  /// Turns `"07:47:27"` — or `"00:13 (+1d)"` — into a local [DateTime] on
  /// [day].
  ///
  /// The `(+1d)` / `(-1d)` suffix is not decoration. A tithi that ends after
  /// midnight is extremely common, and dropping the marker would render
  /// "ends 00:13" as thirteen minutes past *this* midnight — twenty-four hours
  /// early, and on the wrong side of now, so the UI would call a current tithi
  /// expired.
  static DateTime? _parseClock(Object? raw, DateTime day) {
    if (raw is! String || raw.trim().isEmpty) return null;
    final String text = raw.trim();

    int dayOffset = 0;
    if (text.contains('+1d')) dayOffset = 1;
    if (text.contains('-1d')) dayOffset = -1;

    final RegExpMatch? match =
        RegExp(r'(\d{1,2}):(\d{2})(?::(\d{2}))?').firstMatch(text);
    if (match == null) return null;

    final int hour = int.parse(match.group(1)!);
    final int minute = int.parse(match.group(2)!);
    final int second = int.tryParse(match.group(3) ?? '0') ?? 0;
    if (hour > 23 || minute > 59) return null;

    return DateTime(day.year, day.month, day.day + dayOffset, hour, minute, second);
  }

  static PanchangWindow? _parseRange(Map<String, dynamic> json, DateTime day) {
    final DateTime? start = _parseClock(json['start'], day);
    final DateTime? end = _parseClock(json['end'], day);
    if (start == null || end == null) return null;
    return PanchangWindow(start: start, end: end);
  }

  static String? _clockOrNull(DateTime? time) {
    if (time == null) return null;
    final String clock = '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}:'
        '${time.second.toString().padLeft(2, '0')}';
    return clock;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PanchangDay &&
          other.date == date &&
          other.tithiNumber == tithiNumber &&
          other.isSud == isSud &&
          other.amantaMonthSanskrit == amantaMonthSanskrit;

  @override
  int get hashCode => Object.hash(date, tithiNumber, isSud, amantaMonthSanskrit);

  @override
  String toString() => 'PanchangDay(${_isoDate(date)}: $latinLabel)';
}

/// A start/end pair on one day — Rahu kalam, a muhurta window.
///
/// A hand-rolled two-field class rather than Flutter's `DateTimeRange`, so this
/// model stays clear of `package:flutter/material.dart`. A data model that drags
/// in the widget library cannot be used from an isolate or a plain Dart test,
/// and nothing here needs a widget.
@immutable
class PanchangWindow {
  const PanchangWindow({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  Duration get duration => end.difference(start);

  bool contains(DateTime moment) =>
      !moment.isBefore(start) && moment.isBefore(end);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PanchangWindow && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// Where the panchang is being computed for.
///
/// Carried as a value rather than read from a service at the point of use so
/// that a cache key, a request body and the label under the calendar all quote
/// the same coordinates — a screen showing "Ahmedabad" over tithis computed for
/// somewhere else is the one failure this feature cannot be allowed to have.
@immutable
class PanchangPlace {
  const PanchangPlace({
    required this.latitude,
    required this.longitude,
    required this.label,
    this.isPreciseLocation = false,
  });

  /// Where the calendar falls back to.
  ///
  /// Ahmedabad, not Delhi or Ujjain: this is the Gujarati calendar, its readers
  /// are overwhelmingly in or from Gujarat, and within Gujarat the sunrise
  /// spread is under fifteen minutes — small enough that a tithi at sunrise is
  /// the same tithi statewide on all but a handful of borderline mornings.
  static const PanchangPlace ahmedabad = PanchangPlace(
    latitude: 23.0225,
    longitude: 72.5714,
    label: 'Ahmedabad',
  );

  final double latitude;
  final double longitude;

  /// Shown under the calendar so the reader can see what the tithis were
  /// computed for.
  final String label;

  /// True when this came from the device rather than from the fallback.
  final bool isPreciseLocation;

  /// The cache key fragment, rounded to ~1 km.
  ///
  /// Rounding is what makes the cache useful at all. Raw GPS coordinates differ
  /// on every fix, so an unrounded key would miss on every launch and refetch a
  /// whole month each time. Two decimal places is about 1.1 km of latitude,
  /// well inside the distance over which sunrise moves enough to change a
  /// tithi — roughly 25 km even in the worst case.
  String get cacheKey =>
      '${latitude.toStringAsFixed(2)},${longitude.toStringAsFixed(2)}';

  /// Whether a new fix is far enough from this one to be worth re-fetching.
  bool isMateriallyDifferentFrom(PanchangPlace other) =>
      cacheKey != other.cacheKey;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'latitude': latitude,
        'longitude': longitude,
        'label': label,
        'precise': isPreciseLocation,
      };

  factory PanchangPlace.fromJson(Map<String, dynamic> json) => PanchangPlace(
        latitude: (json['latitude'] as num?)?.toDouble() ?? ahmedabad.latitude,
        longitude: (json['longitude'] as num?)?.toDouble() ?? ahmedabad.longitude,
        label: json['label'] as String? ?? ahmedabad.label,
        isPreciseLocation: json['precise'] as bool? ?? false,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PanchangPlace &&
          other.cacheKey == cacheKey &&
          other.label == label &&
          other.isPreciseLocation == isPreciseLocation;

  @override
  int get hashCode => Object.hash(cacheKey, label, isPreciseLocation);

  @override
  String toString() => 'PanchangPlace($label $cacheKey)';
}

/// One Ekadashi, and whether the tithi actually touched a sunrise.
///
/// The flag is not trivia. An Ekadashi is normally the day whose *sunrise* the
/// eleventh tithi is running at. Roughly once or twice a year the tithi begins
/// after one sunrise and ends before the next, touching neither — it is
/// *kshaya*, skipped — and then no day satisfies the ordinary rule at all.
///
/// Prabodhini Ekadashi in November 2026 is exactly this: the tithi runs from
/// 07:16 on the 20th to 05:21 on the 21st, and both sunrises fall outside it.
/// A search that only looked for a sunrise tithi of eleven would return nothing
/// for that fortnight and the user would get no reminder for one of the most
/// widely kept Ekadashis of the year.
///
/// The fast is kept on the following day in that case — the Dwadashi morning —
/// which is what [date] holds, with [isKshaya] set so the notification can say
/// why the date is not the one a naive reading of the calendar would give.
@immutable
class EkadashiDate {
  const EkadashiDate({required this.date, this.isKshaya = false});

  /// The day the fast is kept, at local midnight.
  final DateTime date;

  /// True when the eleventh tithi touched no sunrise this fortnight, so this
  /// date is the Dwadashi morning rather than an Ekadashi sunrise.
  final bool isKshaya;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EkadashiDate && other.date == date && other.isKshaya == isKshaya;

  @override
  int get hashCode => Object.hash(date, isKshaya);

  @override
  String toString() =>
      'EkadashiDate($date${isKshaya ? ', kshaya' : ''})';
}

/// A year and month, used as the key for a month of panchang.
///
/// A [DateTime] would work and would be wrong: two `DateTime`s for the same
/// month differ by day and time, so they would not compare equal and every
/// rebuild would key a fresh provider and refetch the month.
@immutable
class YearMonth implements Comparable<YearMonth> {
  const YearMonth(this.year, this.month);

  factory YearMonth.of(DateTime date) => YearMonth(date.year, date.month);

  final int year;
  final int month;

  DateTime get firstDay => DateTime(year, month);

  /// `DateTime(y, m + 1, 0)` normalises to the last day of month `m`, including
  /// February in a leap year, without a table.
  DateTime get lastDay => DateTime(year, month + 1, 0);

  int get dayCount => lastDay.day;

  YearMonth get next => month == 12 ? YearMonth(year + 1, 1) : YearMonth(year, month + 1);
  YearMonth get previous =>
      month == 1 ? YearMonth(year - 1, 12) : YearMonth(year, month - 1);

  /// Months since year 0, so a [PageView] can address months by integer.
  int get ordinal => year * 12 + (month - 1);

  factory YearMonth.fromOrdinal(int ordinal) =>
      YearMonth(ordinal ~/ 12, ordinal % 12 + 1);

  Iterable<DateTime> get days sync* {
    for (int day = 1; day <= dayCount; day++) {
      yield DateTime(year, month, day);
    }
  }

  @override
  int compareTo(YearMonth other) => ordinal.compareTo(other.ordinal);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is YearMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => 'YearMonth($year-${month.toString().padLeft(2, '0')})';
}

/// A month of panchang, which is allowed to be incomplete.
///
/// ## Why partial is a first-class state
///
/// A month costs one request per day. Emitting only when all of them land would
/// show a spinner for several seconds on a cold month, and show *nothing* if
/// the last request fails. So the repository emits this repeatedly as days
/// arrive: the grid paints immediately from the Gregorian dates, and each cell
/// fills in its tithi when that day resolves.
@immutable
class PanchangMonth {
  const PanchangMonth({
    required this.yearMonth,
    required this.place,
    required this.days,
    this.isComplete = false,
    this.failureMessage,
  });

  final YearMonth yearMonth;
  final PanchangPlace place;

  /// Resolved days, keyed by day-of-month. Sparse while loading.
  final Map<int, PanchangDay> days;

  /// True once every day has been attempted — successfully or not.
  final bool isComplete;

  /// Set when the fetch could not finish. Days already in [days] stay valid and
  /// keep rendering; this only explains the gaps.
  final String? failureMessage;

  PanchangDay? dayOf(DateTime date) =>
      date.year == yearMonth.year && date.month == yearMonth.month
          ? days[date.day]
          : null;

  bool get isEmpty => days.isEmpty;
  bool get hasGaps => days.length < yearMonth.dayCount;

  /// The distinct Gujarati months this Gregorian month touches, in order.
  ///
  /// Always one or two: a lunar month is ~29.5 days, so a Gregorian month spans
  /// exactly one boundary except in February, which can sit inside one. The
  /// header shows both when there are two — "ભાદરવો · આસો" — because naming
  /// only the first is wrong for the back half of the grid.
  List<PanchangDay> get monthSpans {
    final List<PanchangDay> spans = <PanchangDay>[];
    for (int day = 1; day <= yearMonth.dayCount; day++) {
      final PanchangDay? panchang = days[day];
      if (panchang == null) continue;
      final bool isNew = spans.isEmpty ||
          spans.last.amantaMonthSanskrit != panchang.amantaMonthSanskrit ||
          spans.last.isAdhikaMonth != panchang.isAdhikaMonth;
      if (isNew) spans.add(panchang);
    }
    return spans;
  }

  PanchangMonth copyWith({
    Map<int, PanchangDay>? days,
    bool? isComplete,
    String? failureMessage,
  }) =>
      PanchangMonth(
        yearMonth: yearMonth,
        place: place,
        days: days ?? this.days,
        isComplete: isComplete ?? this.isComplete,
        failureMessage: failureMessage ?? this.failureMessage,
      );
}
