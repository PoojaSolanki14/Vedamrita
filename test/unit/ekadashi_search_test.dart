import 'package:flutter_test/flutter_test.dart';
import 'package:vedamrita/shared/models/panchang_model.dart';
import 'package:vedamrita/shared/repositories/panchang_repository.dart';

/// The Ekadashi search's jump arithmetic.
///
/// [PanchangRepository.nextEkadashiDates] walks a cursor forward through the
/// lunar month looking for the eleventh tithi, jumping most of the distance to
/// save requests. The jump has one property it must never lose:
///
///   **it must approach the target from below.**
///
/// An undershoot costs one extra request. An overshoot sails past the Ekadashi
/// and only rediscovers it a fortnight later — the user silently loses a
/// reminder, which is the entire failure mode this feature has. The tests below
/// are a property check over all thirty tithis rather than a handful of
/// examples, because an off-by-one would only show up at one or two indices and
/// examples chosen by the author are exactly the ones that pass.
///
/// The date-level behaviour — including the kshaya fortnight — is verified
/// against recorded panchang responses in `gujarati_calendar_test.dart` and was
/// checked against the live service for the eight Ekadashis after 2026-09-12.
void main() {
  group('jump never overshoots', () {
    test('stepping from any tithi lands exactly on 11 or 26', () {
      for (int start = 1; start <= 30; start++) {
        if (start == 11 || start == 26) continue;

        int tithi = start;
        int steps = 0;

        // Walk the way the real loop does: jump, advance the tithi by the same
        // number of days (a tithi is ~1/day), and stop on an Ekadashi.
        while (tithi != 11 && tithi != 26 && steps < 40) {
          final int jump = PanchangRepository.daysToNextEkadashi(tithi);
          expect(jump, greaterThan(0), reason: 'a zero jump would not advance');
          tithi = ((tithi - 1 + jump) % 30) + 1;
          steps++;
        }

        expect(
          tithi == 11 || tithi == 26,
          isTrue,
          reason: 'from tithi $start the walk ended on $tithi after $steps steps',
        );
      }
    });

    test('never jumps past an Ekadashi it has not reached', () {
      for (int tithi = 1; tithi <= 30; tithi++) {
        if (tithi == 11 || tithi == 26) continue;

        final int jump = PanchangRepository.daysToNextEkadashi(tithi);

        // Distance to whichever Ekadashi comes next.
        final int toShukla = (11 - tithi) % 30;
        final int toKrishna = (26 - tithi) % 30;
        final int distance = <int>[
          toShukla == 0 ? 30 : toShukla,
          toKrishna == 0 ? 30 : toKrishna,
        ].reduce((int a, int b) => a < b ? a : b);

        expect(
          jump,
          lessThanOrEqualTo(distance),
          reason: 'tithi $tithi jumps $jump but the Ekadashi is $distance away',
        );
      }
    });

    test('approaches one day at a time when close', () {
      // The kshaya test needs two consecutive days to compare, and only a
      // single-day step produces them. If this ever widens, a kshaya fortnight
      // stops being detectable and Prabodhini-style Ekadashis vanish again.
      for (final int tithi in <int>[7, 8, 9, 10, 22, 23, 24, 25]) {
        expect(
          PanchangRepository.daysToNextEkadashi(tithi),
          1,
          reason: 'tithi $tithi is within the one-day approach window',
        );
      }
    });

    test('takes a real shortcut when far away', () {
      // The whole point: a fortnight away must not be walked a day at a time.
      expect(PanchangRepository.daysToNextEkadashi(12), greaterThan(8));
      expect(PanchangRepository.daysToNextEkadashi(27), greaterThan(8));
    });
  });

  group('EkadashiDate', () {
    test('carries the kshaya flag through equality', () {
      final DateTime day = DateTime(2026, 11, 21);

      expect(EkadashiDate(date: day), EkadashiDate(date: day));
      expect(
        EkadashiDate(date: day, isKshaya: true),
        isNot(EkadashiDate(date: day)),
        reason: 'a kshaya date is not interchangeable with an ordinary one — '
            'the notification says something different',
      );
    });

    test('defaults to not-kshaya, which is the ordinary case', () {
      expect(EkadashiDate(date: DateTime(2026, 9, 22)).isKshaya, isFalse);
    });
  });
}
