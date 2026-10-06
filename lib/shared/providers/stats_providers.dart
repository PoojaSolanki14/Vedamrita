import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/category_model.dart';
import '../models/daily_activity.dart';
import 'content_providers.dart';
import 'core_providers.dart';
import 'favorites_providers.dart';

/// How far back the dashboard chart looks.
enum StatsRange {
  week('7 days', 7),
  fortnight('14 days', 14),
  month('30 days', 30);

  const StatsRange(this.label, this.days);

  final String label;
  final int days;
}

class StatsRangeNotifier extends Notifier<StatsRange> {
  @override
  StatsRange build() => StatsRange.fortnight;

  void set(StatsRange range) => state = range;
}

final NotifierProvider<StatsRangeNotifier, StatsRange> statsRangeProvider =
    NotifierProvider<StatsRangeNotifier, StatsRange>(StatsRangeNotifier.new);

/// The gap-filled activity window for the selected range.
final Provider<ActivityWindow> activityWindowProvider = Provider<ActivityWindow>((Ref ref) {
  // Depend on the history stream so the chart updates the moment a reading
  // session ends, without a manual refresh.
  ref.watch(historyProvider);

  final StatsRange range = ref.watch(statsRangeProvider);
  return ref.watch(historyRepositoryProvider).activityWindow(length: range.days);
});

/// Reading time per category, busiest first.
///
/// Async because it needs category titles and emoji, which come from the
/// content repository.
final FutureProvider<List<CategoryActivity>> categoryBreakdownProvider =
    FutureProvider<List<CategoryActivity>>((Ref ref) async {
  ref.watch(historyProvider);

  final List<CategoryModel> categories = await ref.watch(categoriesProvider.future);

  return ref.watch(historyRepositoryProvider).categoryBreakdown(
        titles: <String, String>{
          for (final CategoryModel c in categories) c.id: c.title,
        },
        emojis: <String, String>{
          for (final CategoryModel c in categories) c.id: c.emoji,
        },
      );
});

/// A milestone the reader has reached.
///
/// Framed as things *earned and kept*, never as a streak that can break. An app
/// about scripture has no business making someone feel they have failed at
/// devotion because they missed a Tuesday.
class Milestone {
  const Milestone({
    required this.label,
    required this.description,
    required this.emoji,
    required this.reached,
  });

  final String label;
  final String description;
  final String emoji;
  final bool reached;
}

final Provider<List<Milestone>> milestonesProvider = Provider<List<Milestone>>((Ref ref) {
  final ReadingStats stats = ref.watch(readingStatsProvider);
  final int minutes = stats.totalSeconds ~/ 60;

  return <Milestone>[
    Milestone(
      label: 'First verse',
      description: 'Read your first shloka',
      emoji: '🌱',
      reached: stats.itemsRead >= 1,
    ),
    Milestone(
      label: 'Ten verses',
      description: 'Completed 10 shlokas',
      emoji: '🪔',
      reached: stats.itemsRead >= 10,
    ),
    Milestone(
      label: 'An hour of study',
      description: '60 minutes of reading',
      emoji: '📿',
      reached: minutes >= 60,
    ),
    Milestone(
      label: 'Devoted reader',
      description: 'Read on 30 different days',
      emoji: '🕉',
      reached: stats.activeDays >= 30,
    ),
    Milestone(
      label: 'A full collection',
      description: 'Saved 25 favourites',
      emoji: '🌺',
      reached: stats.favoriteCount >= 25,
    ),
  ];
});
