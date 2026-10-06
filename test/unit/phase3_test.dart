import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vedamrita/shared/models/app_settings.dart';
import 'package:vedamrita/shared/models/collection_model.dart';
import 'package:vedamrita/shared/models/content_model.dart';
import 'package:vedamrita/shared/models/daily_activity.dart';
import 'package:vedamrita/shared/models/search_filters.dart';
import 'package:vedamrita/shared/repositories/seed_data_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DailyActivity', () {
    test('key is zero-padded and sorts chronologically', () {
      // Lexicographic order must match date order — range queries depend on it.
      final List<String> keys = <String>[
        DailyActivity.keyFor(DateTime(2026, 3, 9)),
        DailyActivity.keyFor(DateTime(2026, 1, 20)),
        DailyActivity.keyFor(DateTime(2026, 12, 1)),
      ];
      expect(keys, <String>['2026-03-09', '2026-01-20', '2026-12-01']);

      final List<String> sorted = List<String>.from(keys)..sort();
      expect(sorted, <String>['2026-01-20', '2026-03-09', '2026-12-01']);
    });

    test('dayOf strips the time component', () {
      final DateTime day = DailyActivity.dayOf(DateTime(2026, 3, 9, 23, 47, 12));
      expect(day, DateTime(2026, 3, 9));
    });

    test('survives a JSON round-trip', () {
      final DailyActivity original = DailyActivity(
        date: DateTime(2026, 3, 9),
        seconds: 420,
        opens: 3,
        completions: 1,
      );
      expect(DailyActivity.fromJson(original.toJson()), original);
    });
  });

  group('ActivityWindow', () {
    ActivityWindow build(Map<int, int> secondsByDaysAgo, {int length = 7}) {
      final DateTime today = DailyActivity.dayOf(DateTime(2026, 3, 15));
      return ActivityWindow.build(
        length: length,
        endingOn: today,
        byKey: <String, DailyActivity>{
          for (final MapEntry<int, int> e in secondsByDaysAgo.entries)
            DailyActivity.keyFor(today.subtract(Duration(days: e.key))): DailyActivity(
              date: today.subtract(Duration(days: e.key)),
              seconds: e.value,
              opens: 1,
            ),
        },
      );
    }

    test('fills gaps so every day has an entry', () {
      // Gap-filling in the model is what lets the painter assume one bar per
      // day with no date arithmetic.
      final ActivityWindow window = build(<int, int>{0: 300, 3: 600});
      expect(window.days.length, 7);
      expect(window.days.where((DailyActivity d) => d.isEmpty).length, 5);
    });

    test('days are ordered oldest first, ending today', () {
      final ActivityWindow window = build(<int, int>{});
      expect(window.days.first.date, DateTime(2026, 3, 9));
      expect(window.days.last.date, DateTime(2026, 3, 15));
    });

    test('totals and active-day count', () {
      final ActivityWindow window = build(<int, int>{0: 300, 3: 600, 5: 120});
      expect(window.totalSeconds, 1020);
      expect(window.activeDays, 3);
    });

    test('peakSeconds never returns zero', () {
      // A zero peak would divide by zero and produce NaN bar heights.
      expect(build(<int, int>{}).peakSeconds, 1);
      expect(build(<int, int>{2: 450}).peakSeconds, 450);
    });

    test('average is over active days, not all days', () {
      // Averaging over all days would punish someone who reads deeply twice a
      // week with a number that looks like failure.
      final ActivityWindow window = build(<int, int>{0: 600, 4: 600});
      expect(window.averageActiveSeconds, 600);
      expect(window.totalSeconds ~/ 7, isNot(600));
    });

    test('an all-empty window reports isEmpty', () {
      expect(build(<int, int>{}).isEmpty, isTrue);
      expect(build(<int, int>{1: 60}).isEmpty, isFalse);
    });
  });

  group('SearchFilters', () {
    test('activeCount excludes sort', () {
      // Sort always has a value; counting it would show a permanent "1" badge.
      const SearchFilters filters = SearchFilters(sort: SearchSort.title);
      expect(filters.activeCount, 0);
      expect(filters.isActive, isTrue);
    });

    test('counts each active refinement', () {
      const SearchFilters filters = SearchFilters(
        categoryId: 'shiva',
        favoritesOnly: true,
        withAudioOnly: true,
      );
      expect(filters.activeCount, 3);
    });

    test('clearCategory removes the category', () {
      const SearchFilters filters = SearchFilters(categoryId: 'shiva');
      expect(filters.copyWith(clearCategory: true).categoryId, isNull);
    });

    test('none is inert', () {
      expect(SearchFilters.none.isActive, isFalse);
      expect(SearchFilters.none.activeCount, 0);
    });
  });

  group('AppSettings home layout', () {
    test('defaults to the declaration order with nothing hidden', () {
      const AppSettings settings = AppSettings();
      expect(settings.homeSections, HomeSection.values);
    });

    test('hidden sections are excluded', () {
      const AppSettings settings = AppSettings(
        hiddenHomeSections: <HomeSection>{HomeSection.popular},
      );
      expect(settings.homeSections, isNot(contains(HomeSection.popular)));
      expect(settings.homeSections.length, HomeSection.values.length - 1);
    });

    test('a partial saved order still includes new sections', () {
      // The scenario this guards: an app update adds a section, and every
      // existing install has a saved order that predates it. Dropping unknown
      // sections would make the new one invisible forever.
      const AppSettings settings = AppSettings(
        homeSectionOrder: <HomeSection>[HomeSection.dailyQuote, HomeSection.popular],
      );

      expect(settings.homeSections.first, HomeSection.dailyQuote);
      expect(settings.homeSections[1], HomeSection.popular);
      expect(settings.homeSections.length, HomeSection.values.length);
      expect(settings.homeSections.toSet(), HomeSection.values.toSet());
    });

    test('survives a JSON round-trip including personalisation', () {
      const AppSettings original = AppSettings(
        favouriteDeityId: 'hanuman',
        hiddenHomeSections: <HomeSection>{HomeSection.popular, HomeSection.dailyQuote},
        homeSectionOrder: <HomeSection>[HomeSection.categories, HomeSection.todaysShloka],
      );
      expect(AppSettings.fromJson(original.toJson()), original);
    });

    test('an unknown section name is dropped, not fatal', () {
      // A downgrade must not crash on a newer version's section.
      final AppSettings parsed = AppSettings.fromJson(<String, dynamic>{
        'hiddenHomeSections': <dynamic>['popular', 'sectionFromTheFuture', 42],
      });
      expect(parsed.hiddenHomeSections, <HomeSection>{HomeSection.popular});
    });

    test('themeMode and favouriteDeity default sensibly', () {
      final AppSettings parsed = AppSettings.fromJson(<String, dynamic>{});
      expect(parsed.themeMode, ThemeMode.system);
      expect(parsed.favouriteDeityId, isNull);
    });
  });

  group('CollectionModel', () {
    test('parses a hex gradient', () {
      final CollectionModel collection = CollectionModel.fromJson(<String, dynamic>{
        'id': 'x',
        'gradient': <dynamic>['#2E6B4F', '#7CC49A'],
        'contentIds': <dynamic>['a'],
      });
      expect(collection.gradient.length, 2);
      expect(collection.gradient.first, const Color(0xFF2E6B4F));
    });

    test('a malformed gradient falls back to the default', () {
      final CollectionModel collection = CollectionModel.fromJson(<String, dynamic>{
        'id': 'x',
        'gradient': <dynamic>['not-a-colour', 7],
        'contentIds': <dynamic>['a'],
      });
      expect(collection.gradient, isEmpty);
      expect(collection.colors.length, greaterThanOrEqualTo(2));
    });

    test('a single-stop gradient is rejected', () {
      // A LinearGradient with one colour throws at paint time.
      final CollectionModel collection = CollectionModel.fromJson(<String, dynamic>{
        'id': 'x',
        'gradient': <dynamic>['#2E6B4F'],
        'contentIds': <dynamic>['a'],
      });
      expect(collection.colors.length, greaterThanOrEqualTo(2));
    });
  });

  group('collections seed data', () {
    late SeedDataSource seed;
    late List<CollectionModel> collections;
    late Set<String> contentIds;

    setUpAll(() async {
      seed = SeedDataSource();
      collections = await seed.loadCollections();
      contentIds =
          (await seed.loadContent()).map((ContentModel c) => c.id).toSet();
    });

    test('collections load', () {
      expect(collections, isNotEmpty);
    });

    test('ids are unique', () {
      final Set<String> ids = collections.map((CollectionModel c) => c.id).toSet();
      expect(ids.length, collections.length);
    });

    test('every referenced content id exists', () {
      // A typo here renders as a collection quietly missing a verse — invisible
      // in review, obvious to a user who counts.
      for (final CollectionModel collection in collections) {
        for (final String id in collection.contentIds) {
          expect(
            contentIds,
            contains(id),
            reason: 'collection "${collection.id}" references unknown content "$id"',
          );
        }
      }
    });

    test('no collection is empty', () {
      for (final CollectionModel collection in collections) {
        expect(
          collection.contentIds,
          isNotEmpty,
          reason: '${collection.id} has no content',
        );
      }
    });

    test('no collection repeats a verse', () {
      for (final CollectionModel collection in collections) {
        expect(
          collection.contentIds.toSet().length,
          collection.contentIds.length,
          reason: '${collection.id} lists the same verse twice',
        );
      }
    });

    test('every collection has a title, subtitle and description', () {
      for (final CollectionModel collection in collections) {
        expect(collection.title, isNotEmpty, reason: '${collection.id} has no title');
        expect(collection.subtitle, isNotEmpty, reason: '${collection.id} has no subtitle');
        expect(
          collection.description,
          isNotEmpty,
          reason: '${collection.id} has no description',
        );
      }
    });

    test('order values are unique', () {
      final List<int> orders =
          collections.map((CollectionModel c) => c.order).toList();
      expect(orders.toSet().length, orders.length);
    });

    test('at least one collection is featured', () {
      expect(collections.any((CollectionModel c) => c.isFeatured), isTrue);
    });
  });
}
