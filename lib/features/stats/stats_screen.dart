import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/helpers/formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/activity_chart.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/daily_activity.dart';
import '../../shared/providers/favorites_providers.dart';
import '../../shared/providers/stats_providers.dart';

/// The reading statistics dashboard.
///
/// The governing principle: **this screen encourages, it never scolds.** There
/// is no streak, no "you missed a day", no red. Every number can only go up.
/// An app about scripture that makes someone feel they have failed at devotion
/// has misunderstood what it is for.
class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ActivityWindow window = ref.watch(activityWindowProvider);
    final ReadingStats stats = ref.watch(readingStatsProvider);
    final StatsRange range = ref.watch(statsRangeProvider);
    final AsyncValue<List<CategoryActivity>> breakdown =
        ref.watch(categoryBreakdownProvider);
    final List<Milestone> milestones = ref.watch(milestonesProvider);

    // Nothing recorded at all — a chart of zeroes teaches nothing.
    if (stats.totalSeconds == 0 && stats.itemsRead == 0 && window.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Your reading')),
        body: const EmptyState(
          emoji: '📊',
          title: 'Nothing to show yet',
          message:
              'Open a shloka and spend a little time with it. Your reading '
              'will start appearing here.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Your reading')),
      body: SafeArea(
        top: false,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageH,
            AppSpacing.lg,
            AppSpacing.pageH,
            AppSpacing.huge,
          ),
          children: <Widget>[
            // ---- Headline totals ----
            //
            // Four stat tiles rather than a chart: these are single values with
            // no shape to show, and a chart of four numbers is decoration.
            Row(
              children: <Widget>[
                Expanded(
                  child: _StatTile(
                    value: Formatters.readingTime(stats.totalSeconds),
                    label: 'Total time',
                    icon: Icons.schedule_rounded,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: _StatTile(
                    value: '${stats.itemsRead}',
                    label: 'Completed',
                    icon: Icons.menu_book_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: _StatTile(
                    value: '${stats.activeDays}',
                    label: 'Days read',
                    icon: Icons.calendar_today_rounded,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: _StatTile(
                    value: '${stats.favoriteCount}',
                    label: 'Favourites',
                    icon: Icons.favorite_rounded,
                  ),
                ),
              ],
            ),

            // ---- Activity chart ----
            const SizedBox(height: AppSpacing.xxl),
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text('Reading activity', style: context.text.titleMedium),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Range filter, in one row above the chart.
                  Wrap(
                    spacing: AppSpacing.sm,
                    children: <Widget>[
                      for (final StatsRange option in StatsRange.values)
                        AppChip(
                          label: option.label,
                          selected: option == range,
                          onTap: () =>
                              ref.read(statsRangeProvider.notifier).set(option),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  ActivityChart(window: window),

                  const SizedBox(height: AppSpacing.xl),
                  Divider(color: context.colors.outline, height: 1),
                  const SizedBox(height: AppSpacing.lg),

                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _MiniStat(
                          value: '${window.activeDays}',
                          label: 'days read',
                        ),
                      ),
                      Expanded(
                        child: _MiniStat(
                          value: Formatters.readingTime(window.totalSeconds),
                          label: 'in this period',
                        ),
                      ),
                      Expanded(
                        child: _MiniStat(
                          value: Formatters.readingTime(window.averageActiveSeconds),
                          label: 'per reading day',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ---- Category breakdown ----
            breakdown.maybeWhen(
              orElse: () => const SizedBox.shrink(),
              data: (List<CategoryActivity> categories) {
                if (categories.isEmpty) return const SizedBox.shrink();

                final int peak = categories.first.seconds;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const SizedBox(height: AppSpacing.xxl),
                    Text('Where your time goes', style: context.text.titleLarge),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Your most-read categories',
                      style: context.text.bodySmall,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xl,
                        vertical: AppSpacing.md,
                      ),
                      child: Column(
                        children: <Widget>[
                          for (final CategoryActivity activity in categories)
                            CategoryBar(activity: activity, maxSeconds: peak),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),

            // ---- Milestones ----
            const SizedBox(height: AppSpacing.xxl),
            Text('Milestones', style: context.text.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Reached and kept — nothing here can be lost',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppCard(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Column(
                children: <Widget>[
                  for (final Milestone milestone in milestones)
                    _MilestoneRow(milestone: milestone),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A headline number. Not a chart — a single value has no shape to show.
class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label, required this.icon});

  final String value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icon, size: 18, color: context.colors.onSurfaceVariant),
            const SizedBox(height: AppSpacing.md),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.display(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: context.colors.onSurface,
              ),
            ),
            Text(label, style: context.text.labelSmall),
          ],
        ),
      );
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.titleMedium,
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelSmall,
          ),
        ],
      );
}

class _MilestoneRow extends StatelessWidget {
  const _MilestoneRow({required this.milestone});

  final Milestone milestone;

  @override
  Widget build(BuildContext context) {
    final bool reached = milestone.reached;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        children: <Widget>[
          // Unreached milestones are dimmed, never crossed out or reddened —
          // they are invitations, not failures.
          Opacity(
            opacity: reached ? 1 : 0.38,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: (reached ? AppColors.gold : context.colors.onSurfaceVariant)
                    .withValues(alpha: context.isDark ? 0.18 : 0.12),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(milestone.emoji, style: const TextStyle(fontSize: 17)),
            ),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Opacity(
              opacity: reached ? 1 : 0.55,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(milestone.label, style: context.text.titleSmall),
                  Text(milestone.description, style: context.text.bodySmall),
                ],
              ),
            ),
          ),
          if (reached)
            const Icon(Icons.check_circle_rounded, size: 19, color: AppColors.success),
        ],
      ),
    );
  }
}
