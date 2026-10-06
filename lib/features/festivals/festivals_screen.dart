import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/app_states.dart';
import '../../shared/models/festival_model.dart';
import '../../shared/providers/festival_providers.dart';
import '../shell/app_shell.dart';
import 'festival_widgets.dart';

/// The festival hub.
///
/// ## Two lists, not one
///
/// Festivals with a known date are shown on a timeline, soonest first — that is
/// what someone opening this screen in October wants. Festivals whose date
/// table has run out fall into a second section that keeps their descriptions
/// and verses reachable without pretending to know when they are.
///
/// That second section is not a failure state. Hindu festivals are lunisolar
/// and no app can compute them honestly without a panchang, so "we have the
/// festival but not this year's date" is a permanent, expected condition — and
/// the screen is built around it rather than apologising for it.
class FestivalsScreen extends ConsumerWidget {
  const FestivalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    final AsyncValue<List<FestivalModel>> festivals = ref.watch(festivalsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Festivals')),
      body: SafeArea(
        top: false,
        child: festivals.when(
          loading: () => const CategoryGridSkeleton(count: 4),
          error: (Object error, _) => ErrorState(
            message: 'The festival calendar could not be loaded.',
            onRetry: () => ref.invalidate(festivalsProvider),
          ),
          data: (List<FestivalModel> all) {
            if (all.isEmpty) {
              return const EmptyState(
                emoji: '🪔',
                title: 'No festivals yet',
                message: 'The festival calendar is being prepared.',
              );
            }

            // Partition once: dated festivals sort onto a timeline, undated
            // ones keep their authored order through the festival year.
            final List<FestivalOccurrence> dated = <FestivalOccurrence>[
              for (final FestivalModel f in all)
                if (f.nextOccurrence(today) case final FestivalOccurrence o) o,
            ]..sort(
                (FestivalOccurrence a, FestivalOccurrence b) =>
                    a.start.compareTo(b.start),
              );

            final Set<String> datedIds =
                dated.map((FestivalOccurrence o) => o.festival.id).toSet();
            final List<FestivalModel> undated = all
                .where((FestivalModel f) => !datedIds.contains(f.id))
                .toList(growable: false);

            int index = 0;
            Widget stagger(Widget child) {
              final int position = index++;
              return child
                  .animate(
                    delay: Duration(milliseconds: 40 * (position < 8 ? position : 8)),
                  )
                  .fadeIn(duration: 340.ms)
                  .slideY(begin: 0.08, end: 0);
            }

            return ListView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                AppSpacing.pageH,
                AppSpacing.lg,
                AppSpacing.pageH,
                shellScrollPadding(context).bottom,
              ),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                  child: Text(
                    'The year, as it is actually kept — what each day is for, '
                    'how it is observed, and the verses that belong to it.',
                    style: context.text.bodyMedium?.copyWith(height: 1.6),
                  ),
                ),

                for (final FestivalOccurrence occurrence in dated) ...<Widget>[
                  stagger(
                    FestivalCard(
                      festival: occurrence.festival,
                      occurrence: occurrence,
                      today: today,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],

                if (undated.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.lg),
                  _UndatedHeader(count: undated.length),
                  const SizedBox(height: AppSpacing.md),
                  for (final FestivalModel festival in undated) ...<Widget>[
                    stagger(
                      FestivalCard(
                        festival: festival,
                        occurrence: null,
                        today: today,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                ],

                const SizedBox(height: AppSpacing.lg),
                const FestivalDatesNote(),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _UndatedHeader extends StatelessWidget {
  const _UndatedHeader({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Dates not yet published', style: context.text.titleMedium),
          const SizedBox(height: 2),
          Text(
            count == 1
                ? 'One festival is waiting on next year\'s panchang.'
                : '$count festivals are waiting on the next panchang. Everything '
                    'else about them is here.',
            style: context.text.bodySmall,
          ),
        ],
      );
}

/// The standing note about where these dates come from.
///
/// Shown wherever a date is, because it is genuinely load-bearing: festival
/// dates differ by region and by panchang — Janmashtami and Diwali routinely
/// fall on different days in different parts of India in the same year — and an
/// app that presents one date as *the* date is making a claim it cannot support.
class FestivalDatesNote extends StatelessWidget {
  const FestivalDatesNote({super.key});

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            Icons.info_outline_rounded,
            size: 15,
            color: context.colors.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Dates follow the North Indian (Purnimanta) panchang. Regional '
              'traditions and local sunrise can place a festival a day either '
              'side — your family\'s calendar is the one that counts.',
              style: context.text.bodySmall?.copyWith(height: 1.55),
            ),
          ),
        ],
      );
}
