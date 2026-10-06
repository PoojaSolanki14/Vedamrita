import 'package:flutter_test/flutter_test.dart';
import 'package:vedamrita/core/extensions/string_extensions.dart';
import 'package:vedamrita/core/helpers/formatters.dart';
import 'package:vedamrita/core/helpers/greeting_helper.dart';

/// Tests for the pure logic that the rest of the app is built on.
///
/// These are deliberately the first tests written: they cover the functions
/// most likely to be quietly wrong (search folding, the daily rotation) and
/// they need no widgets, no Hive and no Firebase to run.
void main() {
  group('searchKey', () {
    test('lowercases and strips punctuation', () {
      expect('Hanuman Chalisa!'.searchKey, 'hanuman chalisa');
      expect('  Ram   Raksha  '.searchKey, 'ram raksha');
    });

    test('folds IAST diacritics so undecorated typing still matches', () {
      // This is the whole point of the fold: a user types "shri rama", the
      // data says "Śrī Rāma", and it must still match.
      expect('Śrī Rāma'.searchKey, 'sri rama');
      expect('Gaṇeśa'.searchKey, 'ganesa');
      expect('Kṛṣṇa'.searchKey, 'krsna');
    });

    test('preserves Devanagari and Gujarati so users can search in script', () {
      expect('हनुमान'.searchKey, 'हनुमान');
      expect('ગણેશ'.searchKey, 'ગણેશ');
    });

    test('collapses punctuation between words into a single space', () {
      expect('Chapter 2, Verse 47'.searchKey, 'chapter 2 verse 47');
    });
  });

  group('dailyIndex', () {
    test('is stable within a day and changes across days', () {
      final DateTime morning = DateTime(2026, 3, 12, 6);
      final DateTime evening = DateTime(2026, 3, 12, 23, 59);
      final DateTime nextDay = DateTime(2026, 3, 13, 6);

      expect(Formatters.dailyIndex(morning, 10), Formatters.dailyIndex(evening, 10));
      expect(
        Formatters.dailyIndex(morning, 10),
        isNot(Formatters.dailyIndex(nextDay, 10)),
      );
    });

    test('always stays in range', () {
      for (int day = 0; day < 400; day++) {
        final int index =
            Formatters.dailyIndex(DateTime(2026).add(Duration(days: day)), 7);
        expect(index, inInclusiveRange(0, 6));
      }
    });

    test('does not divide by zero on an empty pool', () {
      expect(Formatters.dailyIndex(DateTime(2026, 5, 5), 0), 0);
    });
  });

  group('Formatters.duration', () {
    test('formats under an hour without an hours component', () {
      expect(Formatters.duration(const Duration(minutes: 3, seconds: 7)), '3:07');
    });

    test('adds hours when the track is long enough', () {
      expect(
        Formatters.duration(const Duration(hours: 1, minutes: 3, seconds: 7)),
        '1:03:07',
      );
    });

    test('handles zero', () {
      expect(Formatters.duration(Duration.zero), '0:00');
    });
  });

  group('Formatters.readingTime', () {
    test('renders seconds, minutes and hours appropriately', () {
      expect(Formatters.readingTime(45), '45s');
      expect(Formatters.readingTime(600), '10m');
      expect(Formatters.readingTime(3600), '1h');
      expect(Formatters.readingTime(3600 + 720), '1h 12m');
    });
  });

  group('GreetingHelper', () {
    test('maps hours to the right part of day', () {
      expect(GreetingHelper.of(DateTime(2026, 1, 1, 7)).part, DayPart.morning);
      expect(GreetingHelper.of(DateTime(2026, 1, 1, 14)).part, DayPart.afternoon);
      expect(GreetingHelper.of(DateTime(2026, 1, 1, 19)).part, DayPart.evening);
      expect(GreetingHelper.of(DateTime(2026, 1, 1, 2)).part, DayPart.night);
    });

    test('covers every hour without a gap', () {
      // A missing hour here would throw at 3am for a real user, which is
      // exactly the kind of bug nobody notices until it is in the store.
      for (int hour = 0; hour < 24; hour++) {
        expect(
          () => GreetingHelper.of(DateTime(2026, 1, 1, hour)),
          returnsNormally,
        );
      }
    });
  });

  group('String.truncate', () {
    test('leaves short strings alone', () {
      expect('short'.truncate(20), 'short');
    });

    test('appends an ellipsis when it cuts', () {
      expect('a very long sentence indeed'.truncate(10), endsWith('…'));
    });
  });
}
