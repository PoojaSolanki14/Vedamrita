import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/location_service.dart';
import '../models/festival_model.dart';
import '../models/panchang_model.dart';
import '../repositories/panchang_repository.dart';
import 'core_providers.dart';
import 'festival_providers.dart';

final Provider<LocationService> locationServiceProvider =
    Provider<LocationService>((Ref ref) => LocationService.instance);

final Provider<PanchangRepository> panchangRepositoryProvider =
    Provider<PanchangRepository>((Ref ref) {
  final PanchangRepository repository = PanchangRepository(
    storage: ref.watch(localStorageProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

/// Where the calendar is computing tithis for.
///
/// ## Why this is a notifier and not a `FutureProvider`
///
/// The screen must paint on its first frame, not after a permission dialog. So
/// the initial state is whatever [LocationService.remembered] can answer with
/// no I/O — a previously stored fix, or Ahmedabad — and the GPS lookup runs
/// after, replacing the state only if it actually lands somewhere else.
///
/// The consequence worth stating: on a first-ever open the calendar briefly
/// shows Ahmedabad's tithis before the device's own. That is deliberate. The
/// alternative is a blank screen behind a system dialog, and for a user who is
/// in Gujarat — most of them — the two answers are identical anyway.
class PanchangLocationNotifier extends Notifier<LocatedPlace> {
  @override
  LocatedPlace build() {
    // Kicked off, not awaited — `build` must stay synchronous for the screen to
    // have a place on frame one — and deliberately the *silent* variant.
    //
    // This provider is reached from the Home screen's calendar button, so it
    // builds on first launch. Prompting here would put a location dialog in
    // front of someone who opened a scripture app, which is how the permission
    // gets denied before the calendar is ever seen. The prompt lives in
    // [requestPermission], behind an explicit tap.
    Future<void>.microtask(refresh);
    return ref.read(locationServiceProvider).remembered();
  }

  /// Picks up an already-granted location. Never prompts.
  Future<void> refresh({bool force = false}) async {
    final LocationService service = ref.read(locationServiceProvider);
    final LocatedPlace next = force
        ? await service.resolve(force: true)
        : await service.resolveIfAlreadyGranted();

    // Re-reading `state` after the await rather than capturing it before:
    // `resolve` can take twenty seconds, and the user may have changed the
    // location by hand in the meantime.
    final LocatedPlace current = state;
    if (next.place == current.place && next.source == current.source) return;

    // The cache is keyed by place, so moving does not invalidate anything —
    // old keys simply stop being hit. Clearing would throw away a month the
    // user may swipe back to on their return trip.
    state = next;
  }

  /// Explicitly asks again after a denial. Wired to the "use my location"
  /// button, never called on open.
  Future<void> requestPermission() => refresh(force: true);

  /// Falls back to Ahmedabad and forgets the stored fix.
  Future<void> useDefaultPlace() async {
    await ref.read(locationServiceProvider).clear();
    state = const LocatedPlace(PanchangPlace.ahmedabad, LocationSource.notRequested);
  }
}

final NotifierProvider<PanchangLocationNotifier, LocatedPlace>
    panchangLocationProvider =
    NotifierProvider<PanchangLocationNotifier, LocatedPlace>(
  PanchangLocationNotifier.new,
);

/// One month of panchang, filling in as it loads.
///
/// A [StreamProvider] rather than a [FutureProvider] because the repository
/// emits the month repeatedly — cache first, then each batch — and `AsyncValue`
/// carries the partial data through `AsyncLoading` so the grid never blanks
/// between events.
final panchangMonthProvider =
    StreamProvider.family<PanchangMonth, YearMonth>((Ref ref, YearMonth month) {
  final PanchangPlace place = ref.watch(panchangLocationProvider).place;
  return ref.watch(panchangRepositoryProvider).monthStream(month, place);
});

/// Today's panchang alone — for the Home screen's calendar button, which shows
/// today's tithi without opening the calendar.
///
/// Reads only the cache and the single day it needs, so putting it on Home
/// costs one request a day rather than a month's worth.
final FutureProvider<PanchangDay?> todayPanchangProvider =
    FutureProvider<PanchangDay?>((Ref ref) {
  final DateTime today = ref.watch(todayProvider);
  final PanchangPlace place = ref.watch(panchangLocationProvider).place;
  return ref.watch(panchangRepositoryProvider).day(today, place);
});

/// The month the calendar opens on, and the day it selects.
///
/// Seeded from [todayProvider] so the screen opens on the current month with
/// today already selected, which is what someone tapping a calendar icon wants
/// to see.
final NotifierProvider<SelectedCalendarDayNotifier, DateTime>
    selectedCalendarDayProvider =
    NotifierProvider<SelectedCalendarDayNotifier, DateTime>(
  SelectedCalendarDayNotifier.new,
);

class SelectedCalendarDayNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => ref.watch(todayProvider);

  void select(DateTime date) => state = DateTime(date.year, date.month, date.day);
}

/// The festivals falling on each day of a Gregorian month, keyed by day.
///
/// ## Why the festival dates are not derived from the panchang
///
/// The app already has hand-checked festival dates in `festivals.json`, and
/// those are what every other screen shows. Deriving a second set from the
/// panchang here would let the calendar and the festival screen disagree about
/// when Diwali is — and since the two readings genuinely can differ by a day
/// (regional convention decides which sunrise "owns" a tithi), that
/// disagreement would be visible and unexplainable. One source, quoted twice.
///
/// A multi-day festival marks every day of its span, not only its first: a user
/// tapping day four of Navratri is asking about Navratri.
final festivalsByDayProvider =
    Provider.family<Map<int, FestivalOccurrence>, YearMonth>(
        (Ref ref, YearMonth month) {
  final List<FestivalModel>? all = ref.watch(festivalsProvider).value;
  if (all == null) return const <int, FestivalOccurrence>{};

  final Map<int, FestivalOccurrence> byDay = <int, FestivalOccurrence>{};

  // Both this year's and last year's rows are considered, because a festival
  // that starts on 30 December runs into January and belongs on that grid too.
  for (final FestivalModel festival in all) {
    for (final int year in <int>{month.year - 1, month.year}) {
      final DateTime? start = festival.dates[year];
      if (start == null) continue;

      for (int offset = 0; offset < festival.durationDays; offset++) {
        final DateTime day = DateTime(start.year, start.month, start.day + offset);
        if (day.year != month.year || day.month != month.month) continue;

        byDay[day.day] ??= FestivalOccurrence(
          festival: festival,
          start: start,
          end: DateTime(
            start.year,
            start.month,
            start.day + festival.durationDays - 1,
          ),
        );
      }
    }
  }

  return Map<int, FestivalOccurrence>.unmodifiable(byDay);
});
