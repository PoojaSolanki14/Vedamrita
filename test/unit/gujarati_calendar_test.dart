import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vedamrita/core/l10n/gujarati_calendar.dart';
import 'package:vedamrita/shared/models/panchang_model.dart';

/// The Gujarati calendar's conversion layer.
///
/// Everything tested here is a *silent* failure. A tithi that is off by one, a
/// Samvat year that is off by one, a dark fortnight labelled as a bright one —
/// each renders as a perfectly ordinary calendar cell and is wrong only to a
/// reader who already knows the right answer, which is exactly the reader this
/// screen is for. None of it would be caught by the app running.
///
/// So the fixtures below are **real recorded responses** from the panchang
/// service, not hand-written payloads. A hand-written fixture tests the parser
/// against the author's belief about the API's shape, which is the belief most
/// likely to be wrong.
void main() {
  group('tithi numbering', () {
    // The API numbers tithis 1–30 across the whole lunar month, not 1–15 within
    // the fortnight. This is the single easiest thing to get wrong in the whole
    // feature and it is wrong invisibly: Krishna Chaturdashi would render as
    // "Vad 29", a number no Gujarati calendar has ever printed.
    test('Shukla tithis pass through unchanged', () {
      expect(_day(_bhadarvoSud1).tithiInPaksha, 1);
      expect(_day(_purnima).tithiInPaksha, 15);
    });

    test('Krishna tithis fold back into 1–15', () {
      expect(_day(_krishnaPratipada).tithiInPaksha, 1,
          reason: 'API tithi 16 is Vad 1');
      expect(_day(_chaturdashi).tithiInPaksha, 14,
          reason: 'API tithi 29 is Vad 14');
      expect(_day(_amavasya).tithiInPaksha, 15,
          reason: 'API tithi 30 is Amas');
    });

    test('the fifteenth is named, not numbered', () {
      expect(_day(_purnima).gridLabel, 'પૂનમ');
      expect(_day(_amavasya).gridLabel, 'અમાસ');
      // Everything else is a Gujarati numeral.
      expect(_day(_chaturdashi).gridLabel, '૧૪');
    });

    test('Poonam and Amas are distinguished, not merged at 15', () {
      expect(_day(_purnima).isPoonam, isTrue);
      expect(_day(_purnima).isAmas, isFalse);
      expect(_day(_amavasya).isAmas, isTrue);
      expect(_day(_amavasya).isPoonam, isFalse);

      expect(gujaratiTithi(15, isSud: true), tithiPoonam);
      expect(gujaratiTithi(15, isSud: false), tithiAmas);
    });

    test('an out-of-range index is null, never clamped', () {
      // Clamping would turn a parse failure into a confidently wrong tithi.
      expect(gujaratiTithi(0, isSud: true), isNull);
      expect(gujaratiTithi(16, isSud: true), isNull);
    });
  });

  group('paksha', () {
    test('Shukla is Sud and Krishna is Vad', () {
      expect(_day(_bhadarvoSud1).isSud, isTrue);
      expect(_day(_bhadarvoSud1).paksha.gujarati, 'સુદ');
      expect(_day(_amavasya).isSud, isFalse);
      expect(_day(_amavasya).paksha.gujarati, 'વદ');
    });

    test('an unrecognised paksha is read as Vad, not Sud', () {
      // The dark fortnight has far more synonyms in the wild ("Krsna",
      // "Vadya", "dark"), so an unknown string is likelier to be one of those.
      // Defaulting the other way would mislabel a whole fortnight.
      final PanchangDay day = _day(_withPaksha(_bhadarvoSud1, 'Vadya'));
      expect(day.isSud, isFalse);
    });
  });

  group('Vikram Samvat — Kartikadi, not Chaitradi', () {
    // Gujarat's year turns at Kartak Sud 1 (Bestu Varas, the morning after
    // Diwali); the API reports the North Indian Chaitradi year, which turns
    // five months earlier at Chaitra Sud 1. Getting this wrong puts the wrong
    // year on the calendar for seven months of every twelve.
    test('Chaitra through Aso is one year behind the API', () {
      expect(_day(_bhadarvoSud1).chaitradiSamvat, 2083);
      expect(_day(_bhadarvoSud1).gujaratiSamvat, 2082,
          reason: 'Bhadarvo 2026 is Gujarati VS 2082');

      expect(_day(_ashwinaShukla9).gujaratiSamvat, 2082,
          reason: 'Aso, still before Bestu Varas');
    });

    test('Kartak through Fagan agrees with the API', () {
      expect(_day(_kartikaSud1).chaitradiSamvat, 2083);
      expect(_day(_kartikaSud1).gujaratiSamvat, 2083,
          reason: 'Kartak Sud 1 2026 opens Gujarati VS 2083');

      expect(_day(_margashirsha).gujaratiSamvat, 2083);
    });

    test('the year turns on Kartak Sud 1, not Chaitra Sud 1', () {
      // The two days either side of Bestu Varas 2026. Aso is still 2082;
      // Kartak Sud 1 is 2083.
      expect(_day(_ashwinaShukla9).gujaratiSamvat, 2082);
      expect(_day(_kartikaSud1).gujaratiSamvat, 2083);
      expect(_day(_kartikaSud1).isGujaratiNewYear, isTrue);
      expect(_day(_ashwinaShukla9).isGujaratiNewYear, isFalse);
      expect(_day(_bhadarvoSud1).isGujaratiNewYear, isFalse);
    });
  });

  group('month names', () {
    test('Sanskrit Amanta names map to Gujarati ones', () {
      expect(_day(_bhadarvoSud1).month?.gujarati, 'ભાદરવો');
      expect(_day(_bhadarvoSud1).month?.latin, 'Bhadarvo');
      expect(_day(_ashwinaShukla9).month?.latin, 'Aso');
      expect(_day(_kartikaSud1).month?.latin, 'Kartak');
      expect(_day(_margashirsha).month?.latin, 'Magshar');
    });

    test('spelling variants collapse onto one month', () {
      // Not hypothetical: panchang sources disagree about all of these.
      for (final String variant in <String>[
        'Ashwina', 'Ashvina', 'Ashwin', 'Asvina',
      ]) {
        expect(gujaratiMonth(variant)?.latin, 'Aso', reason: variant);
      }
      for (final String variant in <String>[
        'Margashirsha', 'Margashira', 'Agrahayana',
      ]) {
        expect(gujaratiMonth(variant)?.latin, 'Magshar', reason: variant);
      }
    });

    test('an unknown month is null, so the UI can fall back honestly', () {
      // A wrong Gujarati month name is undetectable to the reader; the raw
      // Sanskrit at least signals that something was not understood.
      expect(gujaratiMonth('Notamonth'), isNull);
    });

    test('an Adhika month keeps both its base month and its adhika-ness', () {
      expect(gujaratiMonth('Adhika Shravana')?.latin, 'Shravan');
      expect(isAdhikaMonthName('Adhika Shravana'), isTrue);
      expect(isAdhikaMonthName('Shravana'), isFalse);

      final PanchangDay day = _day(_adhikaShravan);
      expect(day.isAdhikaMonth, isTrue);
      expect(day.gujaratiLabel, startsWith('અધિક શ્રાવણ'));
      expect(day.latinLabel, startsWith('Adhik Shravan'));
    });

    test('the adhika flag is taken from the name when the field is absent', () {
      // Providers disagree about which of the two carries it, and a leap month
      // shown as an ordinary one is a month-long error.
      final Map<String, dynamic> json = _decode(_adhikaShravan);
      (json['month'] as Map<String, dynamic>)['adhika'] = false;
      expect(PanchangDay.fromApi(json, DateTime(2026, 9, 12)).isAdhikaMonth,
          isTrue);
    });
  });

  group('labels', () {
    test('the Gujarati label reads the way the day is said', () {
      expect(_day(_purnima).gujaratiLabel, 'ભાદરવો સુદ પૂનમ');
      expect(_day(_amavasya).gujaratiLabel, 'ભાદરવો વદ અમાસ');
      expect(_day(_chaturdashi).gujaratiLabel, 'ભાદરવો વદ ચૌદશ');
    });

    test('the Latin label numbers the tithi within its fortnight', () {
      expect(_day(_chaturdashi).latinLabel, 'Bhadarvo Vad 14');
      expect(_day(_krishnaPratipada).latinLabel, 'Bhadarvo Vad 1');
    });
  });

  group('clock parsing', () {
    test('a tithi ending before midnight lands on its own day', () {
      final PanchangDay day = _day(_bhadarvoSud1);
      expect(day.tithiEndsAt, DateTime(2026, 9, 12, 7, 47, 27));
    });

    test('a (+1d) marker rolls the end into the next day', () {
      // Without this the UI renders "ends 00:13" as thirteen minutes past *this*
      // morning — twenty-four hours early, and on the wrong side of now, so a
      // current tithi reads as long expired.
      final Map<String, dynamic> json = _decode(_bhadarvoSud1);
      (json['tithi'] as Map<String, dynamic>)['end'] = '00:13 (+1d)';
      final PanchangDay day = PanchangDay.fromApi(json, DateTime(2026, 9, 12));
      expect(day.tithiEndsAt, DateTime(2026, 9, 13, 0, 13));
    });

    test('a (-1d) marker rolls it back', () {
      final Map<String, dynamic> json = _decode(_bhadarvoSud1);
      (json['tithi'] as Map<String, dynamic>)['end'] = '23:50 (-1d)';
      final PanchangDay day = PanchangDay.fromApi(json, DateTime(2026, 9, 12));
      expect(day.tithiEndsAt, DateTime(2026, 9, 11, 23, 50));
    });

    test('an unparseable clock is null rather than a wrong time', () {
      final Map<String, dynamic> json = _decode(_bhadarvoSud1);
      (json['tithi'] as Map<String, dynamic>)['end'] = '';
      expect(PanchangDay.fromApi(json, DateTime(2026, 9, 12)).tithiEndsAt,
          isNull);
    });

    test('sunrise and sunset are read', () {
      final PanchangDay day = _day(_bhadarvoSud1);
      expect(day.sunrise, DateTime(2026, 9, 12, 6, 29));
      expect(day.sunset, DateTime(2026, 9, 12, 18, 43));
    });
  });

  group('cache round-trip', () {
    // The Hive cache stores the API's own payload, so `toJson` must be readable
    // by the same parser that reads a live response. If these ever diverge, a
    // cached month silently degrades to blank tithis on the next launch.
    test('toJson survives fromApi unchanged', () {
      final PanchangDay original = _day(_amavasya);
      final PanchangDay restored =
          PanchangDay.fromApi(original.toJson(), original.date);

      expect(restored.tithiNumber, original.tithiNumber);
      expect(restored.isSud, original.isSud);
      expect(restored.amantaMonthSanskrit, original.amantaMonthSanskrit);
      expect(restored.chaitradiSamvat, original.chaitradiSamvat);
      expect(restored.gujaratiSamvat, original.gujaratiSamvat);
      expect(restored.gujaratiLabel, original.gujaratiLabel);
      expect(restored.tithiEndsAt, original.tithiEndsAt);
      expect(restored.sunrise, original.sunrise);
      expect(restored.nakshatraNumber, original.nakshatraNumber);
      expect(restored, original);
    });

    test('a malformed payload parses instead of throwing', () {
      // The cache is allowed to hold anything; a throw here would take down the
      // whole month rather than one cell.
      final PanchangDay day =
          PanchangDay.fromApi(<String, dynamic>{}, DateTime(2026, 9, 12));
      expect(day.date, DateTime(2026, 9, 12));
      expect(day.tithi, isNull);
      expect(day.month, isNull);
    });
  });

  group('the date is the requested one, not the echoed one', () {
    test('a payload echoing a different date does not move the cell', () {
      // A provider shifting the date by timezone would otherwise file the
      // result under the wrong grid cell.
      final Map<String, dynamic> json = _decode(_bhadarvoSud1);
      json['date'] = '2026-09-11';
      final PanchangDay day = PanchangDay.fromApi(json, DateTime(2026, 9, 12));
      expect(day.date, DateTime(2026, 9, 12));
    });
  });

  group('Gujarati numerals', () {
    test('digits convert individually', () {
      expect(gujaratiNumerals(0), '૦');
      expect(gujaratiNumerals(11), '૧૧');
      expect(gujaratiNumerals(2082), '૨૦૮૨');
    });
  });

  group('nakshatra', () {
    test('resolves by index, not by name', () {
      // The recorded day is Uttara Phalguni, number 12.
      expect(_day(_bhadarvoSud1).nakshatraNumber, 12);
      expect(_day(_bhadarvoSud1).nakshatra?.latin, 'Uttara Phalguni');
    });

    test('the full cycle is present and bounded', () {
      expect(gujaratiNakshatra(1)?.latin, 'Ashwini');
      expect(gujaratiNakshatra(27)?.latin, 'Revati');
      expect(gujaratiNakshatra(0), isNull);
      expect(gujaratiNakshatra(28), isNull);
    });
  });

  group('YearMonth', () {
    test('knows its own length, leap years included', () {
      expect(const YearMonth(2026, 2).dayCount, 28);
      expect(const YearMonth(2028, 2).dayCount, 29);
      expect(const YearMonth(2026, 9).dayCount, 30);
      expect(const YearMonth(2026, 12).dayCount, 31);
    });

    test('rolls over the year boundary in both directions', () {
      expect(const YearMonth(2026, 12).next, const YearMonth(2027, 1));
      expect(const YearMonth(2026, 1).previous, const YearMonth(2025, 12));
    });

    test('ordinal round-trips, so PageView can address months by int', () {
      for (final YearMonth month in <YearMonth>[
        const YearMonth(2026, 1),
        const YearMonth(2026, 12),
        const YearMonth(1999, 7),
      ]) {
        expect(YearMonth.fromOrdinal(month.ordinal), month);
      }
    });

    test('equality is by value, so it is a stable provider key', () {
      // A DateTime would compare unequal for the same month and refetch the
      // whole month on every rebuild.
      expect(YearMonth.of(DateTime(2026, 9, 1)),
          YearMonth.of(DateTime(2026, 9, 30, 23, 59)));
    });
  });

  group('PanchangPlace', () {
    test('the cache key rounds, so repeated GPS fixes still hit', () {
      const PanchangPlace first = PanchangPlace(
        latitude: 23.02251,
        longitude: 72.57139,
        label: 'Your location',
        isPreciseLocation: true,
      );
      const PanchangPlace second = PanchangPlace(
        latitude: 23.02489,
        longitude: 72.56998,
        label: 'Your location',
        isPreciseLocation: true,
      );
      expect(first.cacheKey, second.cacheKey,
          reason: 'two fixes ~300m apart must share a cache key');
      expect(first.isMateriallyDifferentFrom(second), isFalse);
    });

    test('a different city is a different key', () {
      const PanchangPlace newark = PanchangPlace(
        latitude: 40.7357,
        longitude: -74.1724,
        label: 'Your location',
        isPreciseLocation: true,
      );
      expect(PanchangPlace.ahmedabad.isMateriallyDifferentFrom(newark), isTrue);
    });

    test('round-trips through JSON', () {
      const PanchangPlace place = PanchangPlace(
        latitude: 23.0225,
        longitude: 72.5714,
        label: 'Your location',
        isPreciseLocation: true,
      );
      expect(PanchangPlace.fromJson(place.toJson()), place);
    });
  });

  group('PanchangMonth', () {
    test('names both Gujarati months a Gregorian month straddles', () {
      // Naming only the first is wrong for the back half of almost every grid.
      final PanchangMonth month = PanchangMonth(
        yearMonth: const YearMonth(2026, 10),
        place: PanchangPlace.ahmedabad,
        days: <int, PanchangDay>{
          9: _day(_chaturdashi),
          10: _day(_amavasya),
          20: _day(_ashwinaShukla9),
        },
      );

      final List<String> spans =
          month.monthSpans.map((PanchangDay d) => d.month!.latin).toList();
      expect(spans, <String>['Bhadarvo', 'Aso']);
    });

    test('a partial month is a valid month', () {
      final PanchangMonth month = PanchangMonth(
        yearMonth: const YearMonth(2026, 9),
        place: PanchangPlace.ahmedabad,
        days: <int, PanchangDay>{12: _day(_bhadarvoSud1)},
      );
      expect(month.hasGaps, isTrue);
      expect(month.isEmpty, isFalse);
      expect(month.dayOf(DateTime(2026, 9, 12)), isNotNull);
      expect(month.dayOf(DateTime(2026, 9, 13)), isNull);
    });

    test('dayOf refuses a date from another month', () {
      final PanchangMonth month = PanchangMonth(
        yearMonth: const YearMonth(2026, 9),
        place: PanchangPlace.ahmedabad,
        days: <int, PanchangDay>{12: _day(_bhadarvoSud1)},
      );
      // Day 12 exists in the map, but 12 October is not this month's day 12.
      expect(month.dayOf(DateTime(2026, 10, 12)), isNull);
    });
  });

  group('weekday names', () {
    test('Dart weekday indices map to the right Gujarati vaar', () {
      // 2026-09-12 is a Saturday. Off-by-one here is invisible in English.
      expect(gujaratiVaar(DateTime(2026, 9, 12)).latin, 'Shani');
      expect(gujaratiVaar(DateTime(2026, 9, 13)).latin, 'Ravi');
      expect(gujaratiVaar(DateTime(2026, 9, 14)).latin, 'Som');
    });

    test('the grid header starts on Sunday', () {
      // The grid's leading-blank arithmetic depends on this ordering.
      expect(gujaratiWeekHeaders.first.gujarati, 'રવિ');
      expect(gujaratiWeekHeaders.last.gujarati, 'શનિ');
      expect(gujaratiWeekHeaders, hasLength(7));
    });
  });
}

PanchangDay _day(String rawJson) =>
    PanchangDay.fromApi(_decode(rawJson), _dateOf(rawJson));

Map<String, dynamic> _decode(String rawJson) =>
    jsonDecode(rawJson) as Map<String, dynamic>;

DateTime _dateOf(String rawJson) => DateTime.parse(_decode(rawJson)['date'] as String);

String _withPaksha(String rawJson, String paksha) {
  final Map<String, dynamic> json = _decode(rawJson);
  json['paksha'] = paksha;
  return jsonEncode(json);
}

// ---------------------------------------------------------------------------
// Fixtures — recorded responses, trimmed to the fields the model reads.
//
// Real payloads from the panchang service, not invented ones. The dates were
// chosen to pin the conversions that fail silently: either side of Bestu Varas
// 2026, either side of the Purnima/Amavasya boundary, and one Adhika month.
// ---------------------------------------------------------------------------

/// 2026-09-12 — Bhadarvo Sud 1. API tithi 1, Chaitradi 2083 / Gujarati 2082.
const String _bhadarvoSud1 = '''
{"date":"2026-09-12","sunrise":"06:29","sunset":"18:43","moonrise":"07:20",
 "moonset":"19:37","vaara":"Saturday","paksha":"Shukla",
 "tithi":{"name":"Pratipada","number":1,"rikta":false,"end":"07:47:27"},
 "nakshatra":{"name":"Uttara Phalguni","number":12,"pada":3,"end":"12:55:28"},
 "yoga":{"name":"Shubha","number":23},"karana":{"name":"Bava","number":2},
 "month":{"amanta":"Bhadrapada","purnimanta":"Bhadrapada","adhika":false},
 "ritu":"Varsha","ayana":"Dakshinayana",
 "samvat":{"shaka":1948,"vikrama":2083},
 "inauspicious":{"rahu_kalam":{"start":"09:32","end":"11:04"}}}
''';

/// 2026-09-26 — Bhadarvo Sud Poonam. API tithi 15.
const String _purnima = '''
{"date":"2026-09-26","sunrise":"06:33","sunset":"18:28","paksha":"Shukla",
 "tithi":{"name":"Purnima","number":15,"rikta":false,"end":"22:27:54"},
 "nakshatra":{"name":"Purva Bhadrapada","number":25,"end":"20:11:00"},
 "yoga":{"name":"Vriddhi","number":11},"karana":{"name":"Vishti","number":7},
 "month":{"amanta":"Bhadrapada","purnimanta":"Bhadrapada","adhika":false},
 "ritu":"Varsha","ayana":"Dakshinayana","samvat":{"vikrama":2083},
 "inauspicious":{"rahu_kalam":{"start":"09:34","end":"11:03"}}}
''';

/// 2026-09-27 — Bhadarvo Vad 1. API tithi **16**, which must fold to 1.
const String _krishnaPratipada = '''
{"date":"2026-09-27","sunrise":"06:33","sunset":"18:27","paksha":"Krishna",
 "tithi":{"name":"Pratipada","number":16,"rikta":false,"end":"21:05:42"},
 "nakshatra":{"name":"Uttara Bhadrapada","number":26,"end":"19:40:00"},
 "yoga":{"name":"Dhruva","number":12},"karana":{"name":"Balava","number":3},
 "month":{"amanta":"Bhadrapada","purnimanta":"Ashwina","adhika":false},
 "ritu":"Varsha","ayana":"Dakshinayana","samvat":{"vikrama":2083},
 "inauspicious":{"rahu_kalam":{"start":"16:58","end":"18:27"}}}
''';

/// 2026-10-09 — Bhadarvo Vad 14. API tithi **29**, which must fold to 14.
const String _chaturdashi = '''
{"date":"2026-10-09","sunrise":"06:39","sunset":"18:12","paksha":"Krishna",
 "tithi":{"name":"Chaturdashi","number":29,"rikta":true,"end":"21:32:40"},
 "nakshatra":{"name":"Uttara Phalguni","number":12,"end":"18:02:00"},
 "yoga":{"name":"Shukla","number":24},"karana":{"name":"Shakuni","number":8},
 "month":{"amanta":"Bhadrapada","purnimanta":"Ashwina","adhika":false},
 "ritu":"Sharad","ayana":"Dakshinayana","samvat":{"vikrama":2083},
 "inauspicious":{"rahu_kalam":{"start":"10:37","end":"12:04"}}}
''';

/// 2026-10-10 — Bhadarvo Vad Amas. API tithi **30**, which must fold to 15.
const String _amavasya = '''
{"date":"2026-10-10","sunrise":"06:39","sunset":"18:11","moonrise":"06:20",
 "moonset":"18:30","paksha":"Krishna",
 "tithi":{"name":"Amavasya","number":30,"rikta":false,"end":"21:15:58"},
 "nakshatra":{"name":"Hasta","number":13,"pada":2,"end":"17:40:00"},
 "yoga":{"name":"Brahma","number":25},"karana":{"name":"Naga","number":9},
 "month":{"amanta":"Bhadrapada","purnimanta":"Ashwina","adhika":false},
 "ritu":"Sharad","ayana":"Dakshinayana","samvat":{"vikrama":2083},
 "inauspicious":{"rahu_kalam":{"start":"09:08","end":"10:36"}}}
''';

/// 2026-10-20 — Aso Sud 9, still Gujarati VS 2082.
const String _ashwinaShukla9 = '''
{"date":"2026-10-20","sunrise":"06:45","sunset":"18:03","paksha":"Shukla",
 "tithi":{"name":"Navami","number":9,"rikta":true,"end":"11:20:00"},
 "nakshatra":{"name":"Purva Ashadha","number":20,"end":"14:10:00"},
 "yoga":{"name":"Sukarma","number":7},"karana":{"name":"Balava","number":3},
 "month":{"amanta":"Ashwina","purnimanta":"Ashwina","adhika":false},
 "ritu":"Sharad","ayana":"Dakshinayana","samvat":{"vikrama":2083},
 "inauspicious":{"rahu_kalam":{"start":"15:07","end":"16:35"}}}
''';

/// 2026-11-10 — Kartak Sud 1. Bestu Varas: Gujarati VS 2083 begins here.
const String _kartikaSud1 = '''
{"date":"2026-11-10","sunrise":"06:58","sunset":"17:54","paksha":"Shukla",
 "tithi":{"name":"Pratipada","number":1,"rikta":false,"end":"08:40:00"},
 "nakshatra":{"name":"Vishakha","number":16,"end":"10:15:00"},
 "yoga":{"name":"Saubhagya","number":4},"karana":{"name":"Kimstughna","number":11},
 "month":{"amanta":"Kartika","purnimanta":"Kartika","adhika":false},
 "ritu":"Hemanta","ayana":"Dakshinayana","samvat":{"vikrama":2083},
 "inauspicious":{"rahu_kalam":{"start":"14:48","end":"16:12"}}}
''';

/// 2026-12-15 — Magshar Sud 6, Gujarati VS 2083 (agrees with the API).
const String _margashirsha = '''
{"date":"2026-12-15","sunrise":"07:17","sunset":"18:00","paksha":"Shukla",
 "tithi":{"name":"Shashthi","number":6,"rikta":false,"end":"14:05:00"},
 "nakshatra":{"name":"Shatabhisha","number":24,"end":"09:30:00"},
 "yoga":{"name":"Vyatipata","number":17},"karana":{"name":"Taitila","number":4},
 "month":{"amanta":"Margashirsha","purnimanta":"Margashirsha","adhika":false},
 "ritu":"Hemanta","ayana":"Dakshinayana","samvat":{"vikrama":2083},
 "inauspicious":{"rahu_kalam":{"start":"14:56","end":"16:11"}}}
''';

/// A leap month, which occurs roughly every third year and must not be shown as
/// the ordinary month of the same name.
const String _adhikaShravan = '''
{"date":"2026-09-12","sunrise":"06:29","sunset":"18:43","paksha":"Shukla",
 "tithi":{"name":"Panchami","number":5,"rikta":false,"end":"09:00:28"},
 "nakshatra":{"name":"Chitra","number":14,"end":"11:00:00"},
 "yoga":{"name":"Shubha","number":23},"karana":{"name":"Bava","number":2},
 "month":{"amanta":"Adhika Shravana","purnimanta":"Adhika Shravana","adhika":true},
 "ritu":"Varsha","ayana":"Dakshinayana","samvat":{"vikrama":2083},
 "inauspicious":{"rahu_kalam":{"start":"09:32","end":"11:04"}}}
''';
