import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vedamrita/core/extensions/string_extensions.dart';
import 'package:vedamrita/core/helpers/formatters.dart';
import 'package:vedamrita/shared/models/app_settings.dart';
import 'package:vedamrita/shared/models/category_model.dart';
import 'package:vedamrita/shared/models/content_model.dart';
import 'package:vedamrita/shared/models/festival_model.dart';
import 'package:vedamrita/shared/models/reminder_settings.dart';
import 'package:vedamrita/shared/repositories/seed_data_source.dart';

/// Phase 4 — the festival hub.
///
/// The date arithmetic gets most of the attention here, because it is the part
/// with no visible failure mode: a countdown that is one day out looks exactly
/// like a countdown that is right, and nobody notices until a festival is
/// missed.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  FestivalModel build({
    Map<String, String> dates = const <String, String>{'2026': '2026-10-11'},
    int durationDays = 1,
  }) =>
      FestivalModel.fromJson(<String, dynamic>{
        'id': 'test_festival',
        'title': 'Test Festival',
        'sanskritTitle': 'परीक्षा',
        'subtitle': 'A test',
        'description': 'For tests.',
        'emoji': '🪔',
        'order': 1,
        'lunarRule': 'Ashwin · Shukla Pratipada',
        'durationDays': durationDays,
        'dates': dates,
        'contentIds': <String>['a', 'b'],
      });

  group('FestivalModel date parsing', () {
    test('reads a year-keyed table', () {
      final FestivalModel festival = build();
      expect(festival.dates[2026], DateTime(2026, 10, 11));
      expect(festival.knownYears, <int>[2026]);
      expect(festival.lastKnownYear, 2026);
    });

    test('drops a row filed under the wrong year', () {
      // A transcription slip. Honouring it would put the festival in the wrong
      // year's countdown, which is worse than having no date at all.
      final FestivalModel festival = build(
        dates: <String, String>{'2026': '2027-10-11', '2027': '2027-10-01'},
      );
      expect(festival.knownYears, <int>[2027]);
    });

    test('drops an unparseable date without taking the festival with it', () {
      final FestivalModel festival = build(
        dates: <String, String>{'2026': 'sometime in October', '2027': '2027-10-01'},
      );
      expect(festival.knownYears, <int>[2027]);
      expect(festival.title, 'Test Festival');
    });

    test('a festival with no dates is still a valid festival', () {
      final FestivalModel festival = build(dates: const <String, String>{});
      expect(festival.hasDates, isFalse);
      expect(festival.lastKnownYear, isNull);
      expect(festival.nextOccurrence(DateTime(2026, 5, 1)), isNull);
      expect(festival.lunarRule, isNotEmpty);
    });

    test('survives a JSON round-trip', () {
      final FestivalModel festival = build(
        dates: <String, String>{'2026': '2026-10-11', '2027': '2027-09-30'},
        durationDays: 9,
      );
      expect(FestivalModel.fromJson(festival.toJson()), festival);
    });
  });

  group('nextOccurrence', () {
    test('returns this year while the festival is still ahead', () {
      final FestivalModel festival = build(
        dates: <String, String>{'2026': '2026-10-11', '2027': '2027-09-30'},
      );
      final FestivalOccurrence? next = festival.nextOccurrence(DateTime(2026, 5, 1));
      expect(next?.year, 2026);
    });

    test('rolls to next year once it has passed', () {
      final FestivalModel festival = build(
        dates: <String, String>{'2026': '2026-10-11', '2027': '2027-09-30'},
      );
      final FestivalOccurrence? next = festival.nextOccurrence(DateTime(2026, 11, 1));
      expect(next?.year, 2027);
    });

    test('a multi-day festival stays current on its middle days', () {
      // The bug this exists to prevent: comparing against the start date would
      // make Navratri disappear from the app on its second morning.
      final FestivalModel navratri = build(
        dates: <String, String>{'2026': '2026-10-11'},
        durationDays: 9,
      );

      final FestivalOccurrence? day6 = navratri.nextOccurrence(DateTime(2026, 10, 16));
      expect(day6?.year, 2026);
      expect(day6?.isOngoing(DateTime(2026, 10, 16)), isTrue);
      expect(day6?.dayIndex(DateTime(2026, 10, 16)), 6);
    });

    test('the last day is still inclusive', () {
      final FestivalModel navratri = build(
        dates: <String, String>{'2026': '2026-10-11'},
        durationDays: 9,
      );
      expect(navratri.nextOccurrence(DateTime(2026, 10, 19))?.year, 2026);
      expect(navratri.nextOccurrence(DateTime(2026, 10, 20)), isNull);
    });

    test('returns null past the end of the table rather than guessing', () {
      final FestivalModel festival = build();
      expect(festival.nextOccurrence(DateTime(2028, 1, 1)), isNull);
    });
  });

  group('FestivalOccurrence day arithmetic', () {
    final FestivalOccurrence occurrence = FestivalOccurrence(
      festival: build(),
      start: DateTime(2026, 10, 11),
      end: DateTime(2026, 10, 11),
    );

    test('counts whole days regardless of the time of day', () {
      expect(occurrence.daysUntil(DateTime(2026, 10, 10, 23, 59)), 1);
      expect(occurrence.daysUntil(DateTime(2026, 10, 11, 0, 1)), 0);
      expect(occurrence.daysUntil(DateTime(2026, 10, 4)), 7);
    });

    test('goes negative after the fact', () {
      expect(occurrence.daysUntil(DateTime(2026, 10, 14)), -3);
    });

    test('isToday is true only on the start date', () {
      expect(occurrence.isToday(DateTime(2026, 10, 11, 18)), isTrue);
      expect(occurrence.isToday(DateTime(2026, 10, 12)), isFalse);
    });

    test('dayIndex is null outside the festival', () {
      expect(occurrence.dayIndex(DateTime(2026, 10, 12)), isNull);
    });

    test('spans a daylight-saving boundary without losing a day', () {
      // Local DateTime.difference().inDays truncates a 23-hour day to 0, which
      // is the classic way a countdown skips. The arithmetic runs in UTC so
      // this holds whatever zone the test machine is in.
      final FestivalOccurrence across = FestivalOccurrence(
        festival: build(),
        start: DateTime(2026, 3, 30),
        end: DateTime(2026, 3, 30),
      );
      expect(across.daysUntil(DateTime(2026, 3, 29)), 1);
      expect(across.daysUntil(DateTime(2026, 3, 23)), 7);
    });
  });

  group('Formatters', () {
    test('omits the year when it is the current one', () {
      expect(
        Formatters.festivalDate(DateTime(2026, 2, 15), now: DateTime(2026, 1, 1)),
        '15 Feb',
      );
    });

    test('shows the year when the festival is in the next one', () {
      expect(
        Formatters.festivalDate(DateTime(2027, 3, 6), now: DateTime(2026, 12, 20)),
        '6 Mar 2027',
      );
    });

    test('collapses a range within one month', () {
      expect(
        Formatters.festivalRange(
          DateTime(2026, 10, 11),
          DateTime(2026, 10, 19),
          now: DateTime(2026, 9, 1),
        ),
        '11–19 Oct',
      );
    });

    test('keeps both months when a range crosses one', () {
      expect(
        Formatters.festivalRange(
          DateTime(2026, 9, 28),
          DateTime(2026, 10, 6),
          now: DateTime(2026, 9, 1),
        ),
        '28 Sep – 6 Oct',
      );
    });

    test('a single-day span renders as one date', () {
      expect(
        Formatters.festivalRange(
          DateTime(2026, 2, 15),
          DateTime(2026, 2, 15),
          now: DateTime(2026, 1, 1),
        ),
        '15 Feb',
      );
    });
  });

  group('FestivalReminderSettings', () {
    test('defaults to off, early, and on the day', () {
      const FestivalReminderSettings settings = FestivalReminderSettings();
      expect(settings.enabled, isFalse);
      expect(settings.daysBefore, 0);
      expect(settings.time.hour, lessThan(9));
    });

    test('survives a JSON round-trip', () {
      const FestivalReminderSettings original = FestivalReminderSettings(
        enabled: true,
        time: TimeOfDay(hour: 5, minute: 45),
        daysBefore: 2,
      );
      expect(FestivalReminderSettings.fromJson(original.toJson()), original);
    });

    test('clamps a corrupt stored value instead of throwing', () {
      final FestivalReminderSettings settings =
          FestivalReminderSettings.fromJson(<String, dynamic>{
        'enabled': true,
        'time': '99:99',
        'daysBefore': 400,
      });
      expect(settings.time.hour, inInclusiveRange(0, 23));
      expect(settings.time.minute, inInclusiveRange(0, 59));
      expect(settings.daysBefore, inInclusiveRange(0, 7));
    });
  });

  group('HomeSection', () {
    test('festivals is a section and survives a settings round-trip', () {
      expect(HomeSection.values, contains(HomeSection.festivals));

      const AppSettings original = AppSettings(
        hiddenHomeSections: <HomeSection>{HomeSection.festivals},
      );
      expect(
        AppSettings.fromJson(original.toJson()).hiddenHomeSections,
        contains(HomeSection.festivals),
      );
    });

    test('an unknown section name from a newer build is dropped, not fatal', () {
      final AppSettings parsed = AppSettings.fromJson(<String, dynamic>{
        'hiddenHomeSections': <String>['festivals', 'someFutureSection'],
      });
      expect(parsed.hiddenHomeSections, <HomeSection>{HomeSection.festivals});
    });
  });

  group('bundled festivals', () {
    late List<FestivalModel> festivals;
    late Set<String> contentIds;
    late Set<String> categoryIds;

    setUpAll(() async {
      final SeedDataSource seed = SeedDataSource();
      festivals = await seed.loadFestivals();
      contentIds =
          (await seed.loadContent()).map((ContentModel c) => c.id).toSet();
      categoryIds =
          (await seed.loadCategories()).map((CategoryModel c) => c.id).toSet();
    });

    test('the calendar loads', () {
      expect(festivals, isNotEmpty);
    });

    test('ids are unique', () {
      final Set<String> ids = festivals.map((FestivalModel f) => f.id).toSet();
      expect(ids.length, festivals.length);
    });

    test('sort order is unique and ascending', () {
      final List<int> orders = festivals.map((FestivalModel f) => f.order).toList();
      expect(orders, orderedEquals(List<int>.from(orders)..sort()));
      expect(orders.toSet().length, orders.length);
    });

    test('every festival has a name, a Sanskrit name and a lunar rule', () {
      for (final FestivalModel festival in festivals) {
        expect(festival.title, isNotEmpty, reason: '${festival.id} has no title');
        expect(
          festival.sanskritTitle,
          isNotEmpty,
          reason: '${festival.id} has no Devanagari name',
        );
        // The rule is what the UI falls back to once the date table runs out,
        // so a festival without one degrades into a blank card.
        expect(
          festival.lunarRule,
          isNotEmpty,
          reason: '${festival.id} has no lunar rule to fall back on',
        );
        expect(festival.description, isNotEmpty, reason: '${festival.id} has no description');
      }
    });

    test('every contentId points at a real shloka', () {
      for (final FestivalModel festival in festivals) {
        for (final String id in festival.contentIds) {
          expect(
            contentIds,
            contains(id),
            reason: '${festival.id} references missing shloka "$id"',
          );
        }
      }
    });

    test('every categoryId points at a real category', () {
      for (final FestivalModel festival in festivals) {
        if (festival.categoryId == null) continue;
        expect(
          categoryIds,
          contains(festival.categoryId),
          reason: '${festival.id} references unknown category "${festival.categoryId}"',
        );
      }
    });

    test('no festival lists the same verse twice', () {
      for (final FestivalModel festival in festivals) {
        expect(
          festival.contentIds.toSet().length,
          festival.contentIds.length,
          reason: '${festival.id} repeats a verse',
        );
      }
    });

    test('every festival has verses to read', () {
      for (final FestivalModel festival in festivals) {
        expect(
          festival.contentIds,
          isNotEmpty,
          reason: '${festival.id} has nothing to read',
        );
      }
    });

    test('every festival has observances', () {
      for (final FestivalModel festival in festivals) {
        expect(
          festival.observances,
          isNotEmpty,
          reason: '${festival.id} has no observances',
        );
        for (final FestivalObservance observance in festival.observances) {
          expect(observance.title, isNotEmpty);
          expect(observance.description, isNotEmpty);
        }
      }
    });

    test('the date table covers a contiguous run of years', () {
      // A gap year silently drops the countdown for one cycle and then brings
      // it back, which looks like a bug from the outside.
      for (final FestivalModel festival in festivals) {
        final List<int> years = festival.knownYears;
        expect(years, isNotEmpty, reason: '${festival.id} has no dates at all');

        for (int i = 1; i < years.length; i++) {
          expect(
            years[i],
            years[i - 1] + 1,
            reason: '${festival.id} is missing a year between '
                '${years[i - 1]} and ${years[i]}',
          );
        }
      }
    });

    test('every festival covers the same years', () {
      // Otherwise the hub splits into "dated" and "undated" halfway through a
      // year for no reason a reader could understand.
      final Set<String> spans = festivals
          .map((FestivalModel f) => f.knownYears.join(','))
          .toSet();
      expect(spans.length, 1, reason: 'festivals disagree on which years are covered');
    });

    test('each festival moves by roughly a lunar year between entries', () {
      // A lunisolar festival shifts about 11 days earlier each year, or jumps
      // ~19 days later when an adhika masa is inserted. Anything outside that
      // band is a typo, not a calendar.
      for (final FestivalModel festival in festivals) {
        final List<int> years = festival.knownYears;
        for (int i = 1; i < years.length; i++) {
          final DateTime previous = festival.dates[years[i - 1]]!;
          final DateTime current = festival.dates[years[i]]!;

          // Day-of-year drift, normalised across the year boundary.
          final int drift = current
              .difference(DateTime(current.year, previous.month, previous.day))
              .inDays;

          expect(
            drift,
            inInclusiveRange(-32, 32),
            reason: '${festival.id} moves $drift days between '
                '${years[i - 1]} and ${years[i]} — check the date table',
          );
        }
      }
    });

    test('multi-day festivals declare a plausible duration', () {
      for (final FestivalModel festival in festivals) {
        expect(festival.durationDays, inInclusiveRange(1, 16));
      }
    });

    test('a festival occurrence never ends before it starts', () {
      for (final FestivalModel festival in festivals) {
        for (final int year in festival.knownYears) {
          final FestivalOccurrence occurrence = festival.occurrenceIn(year)!;
          expect(occurrence.end.isBefore(occurrence.start), isFalse);
          expect(occurrence.start.year, year);
        }
      }
    });

    test('gradients resolve to two usable stops', () {
      for (final FestivalModel festival in festivals) {
        expect(
          festival.colors.length,
          greaterThanOrEqualTo(2),
          reason: '${festival.id} has no usable gradient',
        );
      }
    });

    test('search haystacks are non-empty so nothing is unfindable', () {
      for (final FestivalModel festival in festivals) {
        expect(festival.searchHaystack, isNotEmpty, reason: '${festival.id} is unsearchable');
      }
    });

    test('each festival is findable by its own name', () {
      // The haystack is folded the same way a typed query is, so this is the
      // real search path rather than a substring check that happens to pass.
      for (final FestivalModel festival in festivals) {
        expect(
          festival.searchHaystack.contains(festival.title.searchKey),
          isTrue,
          reason: 'searching "${festival.title}" would not find ${festival.id}',
        );
      }
    });

    test('the obvious queries land somewhere', () {
      Iterable<FestivalModel> find(String query) => festivals
          .where((FestivalModel f) => f.searchHaystack.contains(query.searchKey));

      for (final String query in <String>[
        'diwali',
        'navratri',
        'shivratri',
        'janmashtami',
        'holi',
        'दीपावली',
        'purnima',
      ]) {
        expect(find(query), isNotEmpty, reason: '"$query" finds no festival');
      }
    });
  });
}
