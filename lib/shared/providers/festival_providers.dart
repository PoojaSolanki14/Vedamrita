import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../models/content_model.dart';
import '../models/festival_model.dart';
import 'content_providers.dart';
import 'core_providers.dart';

/// Today's date, with the time stripped.
///
/// Every festival calculation reads the date through here rather than calling
/// `DateTime.now()` inline. Two reasons, both load-bearing:
///
/// 1. **Tests can override it.** A countdown is only correct relative to a day,
///    and a test that cannot choose the day can only assert tautologies.
/// 2. **One reading per rebuild.** Two widgets calling `now()` either side of
///    midnight would disagree about whether Diwali is today.
///
/// It is *not* self-refreshing. An app left open across midnight keeps
/// yesterday's countdown until something invalidates it — `AppShell` does that
/// on every resume.
final Provider<DateTime> todayProvider =
    Provider<DateTime>((Ref ref) => dateOnly(DateTime.now()));

/// Every festival, bundled table merged with any server-side overrides.
///
/// Watches the repository's change stream, which matters now that festivals
/// have an override layer: a corrected date pulled down in the background has
/// to reach the screen it corrects. Without this the app would keep showing the
/// bundled date for the rest of the session — and a stale festival date is the
/// exact failure the override layer exists to fix.
final FutureProvider<List<FestivalModel>> festivalsProvider =
    FutureProvider<List<FestivalModel>>((Ref ref) {
  ref.watch(contentChangesProvider);
  return ref.watch(contentRepositoryProvider).getFestivals();
});

/// Every festival that still has a dated occurrence ahead of it, soonest first.
///
/// Festivals whose date table has run out are absent here by design — they have
/// no position on a timeline. They still appear in the full listing, which is
/// what [festivalsProvider] is for.
final FutureProvider<List<FestivalOccurrence>> festivalCalendarProvider =
    FutureProvider<List<FestivalOccurrence>>((Ref ref) async {
  final DateTime today = ref.watch(todayProvider);
  final List<FestivalModel> festivals = await ref.watch(festivalsProvider.future);

  final List<FestivalOccurrence> upcoming = <FestivalOccurrence>[
    for (final FestivalModel festival in festivals)
      if (festival.nextOccurrence(today) case final FestivalOccurrence occurrence)
        occurrence,
  ]..sort(
      (FestivalOccurrence a, FestivalOccurrence b) => a.start.compareTo(b.start),
    );

  return List<FestivalOccurrence>.unmodifiable(upcoming);
});

/// The festival being observed right now, if there is one.
///
/// Checks the full span rather than the start date, so the sixth night of
/// Navratri still counts. Returns the one that started most recently when two
/// overlap — Ganesh Chaturthi's ten days can run into the start of Navratri.
final FutureProvider<FestivalOccurrence?> currentFestivalProvider =
    FutureProvider<FestivalOccurrence?>((Ref ref) async {
  final DateTime today = ref.watch(todayProvider);
  final List<FestivalOccurrence> calendar =
      await ref.watch(festivalCalendarProvider.future);

  FestivalOccurrence? current;
  for (final FestivalOccurrence occurrence in calendar) {
    if (!occurrence.isOngoing(today)) continue;
    if (current == null || occurrence.start.isAfter(current.start)) {
      current = occurrence;
    }
  }
  return current;
});

/// Festivals near enough to be worth a place on the Home screen.
///
/// Bounded by [AppConstants.festivalHorizon] rather than by a count: a rail
/// that always shows the next four would put Gita Jayanti on the Home screen in
/// May, which is not news. Empty for most of the year, and the Home section
/// renders nothing at all when it is — that is the intended common case.
final FutureProvider<List<FestivalOccurrence>> homeFestivalsProvider =
    FutureProvider<List<FestivalOccurrence>>((Ref ref) async {
  final DateTime today = ref.watch(todayProvider);
  final List<FestivalOccurrence> calendar =
      await ref.watch(festivalCalendarProvider.future);

  return calendar
      .where(
        (FestivalOccurrence o) =>
            o.daysUntil(today) <= AppConstants.festivalHorizon.inDays,
      )
      .take(6)
      .toList(growable: false);
});

final festivalProvider = FutureProvider.family<FestivalModel?, String>(
  (Ref ref, String id) => ref.watch(contentRepositoryProvider).getFestival(id),
  isAutoDispose: true,
);

/// The occurrence a detail screen should show for one festival — the running or
/// next one, or null once the date table has run out.
final festivalOccurrenceProvider =
    FutureProvider.family<FestivalOccurrence?, String>((Ref ref, String id) async {
  final DateTime today = ref.watch(todayProvider);
  final FestivalModel? festival = await ref.watch(festivalProvider(id).future);
  return festival?.nextOccurrence(today);
}, isAutoDispose: true);

final festivalContentProvider = FutureProvider.family<List<ContentModel>, String>(
  (Ref ref, String id) =>
      ref.watch(contentRepositoryProvider).getFestivalContent(id),
  isAutoDispose: true,
);
