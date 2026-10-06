import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/helpers/formatters.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/content_tile.dart';
import '../../shared/models/content_model.dart';
import '../../shared/models/festival_model.dart';
import '../../shared/providers/audio_providers.dart';
import '../../shared/providers/festival_providers.dart';
import '../shell/app_shell.dart';
import 'festival_widgets.dart';
import 'festivals_screen.dart';

/// One festival: when it is, what it is, how it is kept, and what to read.
///
/// The order of those four is the screen's whole argument. A reader who opens
/// this on the morning of Ganesh Chaturthi wants the date confirmed and the
/// verses reachable; the history can wait until after both.
class FestivalDetailScreen extends ConsumerWidget {
  const FestivalDetailScreen({required this.festivalId, super.key});

  final String festivalId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    final AsyncValue<FestivalModel?> festival = ref.watch(festivalProvider(festivalId));
    final AsyncValue<List<ContentModel>> content =
        ref.watch(festivalContentProvider(festivalId));

    final FestivalModel? model = festival.value;
    final FestivalOccurrence? occurrence = model?.nextOccurrence(today);
    final List<Color> gradient =
        model?.colors ?? const <Color>[Color(0xFFE87A1E), Color(0xFFFFB865)];

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: <Widget>[
          SliverAppBar(
            pinned: true,
            expandedHeight: 210,
            backgroundColor: gradient.first,
            foregroundColor: Colors.white,
            iconTheme: const IconThemeData(color: Colors.white),
            // Always light icons: the header is a saturated colour in both
            // app themes.
            systemOverlayStyle: SystemUiOverlayStyle.light,
            flexibleSpace: FlexibleSpaceBar(
              titlePadding: const EdgeInsets.only(
                left: AppSpacing.pageH,
                bottom: AppSpacing.lg,
                right: AppSpacing.huge,
              ),
              title: Text(
                model?.title ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.display(
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              background: Stack(
                children: <Widget>[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: gradient,
                      ),
                    ),
                    child: const SizedBox.expand(),
                  ),
                  Positioned(
                    right: -14,
                    top: 34,
                    child: Opacity(
                      opacity: 0.16,
                      child: Text(
                        model?.emoji ?? '🪔',
                        style: const TextStyle(fontSize: 130),
                      ),
                    ),
                  ),
                  if (model != null && model.sanskritTitle.isNotEmpty)
                    Positioned(
                      left: AppSpacing.pageH,
                      right: AppSpacing.huge,
                      bottom: 52,
                      child: Text(
                        model.sanskritTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.sanskrit(
                          scale: 1,
                          baseSize: 15,
                          color: Colors.white.withValues(alpha: 0.82),
                        ).copyWith(height: 1.2),
                      ),
                    ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: <Color>[Colors.transparent, Color(0x4D000000)],
                        stops: <double>[0.45, 1],
                      ),
                    ),
                    child: SizedBox.expand(),
                  ),
                ],
              ),
            ),
          ),

          if (model == null)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(top: AppSpacing.xl),
                child: ContentListSkeleton(),
              ),
            )
          else ...<Widget>[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageH,
                  AppSpacing.xl,
                  AppSpacing.pageH,
                  0,
                ),
                child: _WhenCard(
                  festival: model,
                  occurrence: occurrence,
                  today: today,
                ),
              ),
            ),

            if (model.description.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageH,
                    AppSpacing.xl,
                    AppSpacing.pageH,
                    0,
                  ),
                  child: Text(
                    model.description,
                    style: context.text.bodyMedium?.copyWith(height: 1.65),
                  ),
                ),
              ),

            if (model.observances.isNotEmpty)
              SliverToBoxAdapter(
                child: _Observances(observances: model.observances),
              ),

            content.when(
              loading: () => const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: AppSpacing.xl),
                  child: ContentListSkeleton(),
                ),
              ),
              error: (Object error, _) => SliverToBoxAdapter(
                child: ErrorState(
                  message: 'These verses could not be loaded.',
                  onRetry: () => ref.invalidate(festivalContentProvider(festivalId)),
                ),
              ),
              data: (List<ContentModel> items) {
                // A festival with no verses is a legitimate entry, not an empty
                // screen — the date, the description and the observances above
                // already stand on their own, so this section simply ends here.
                if (items.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());

                return SliverMainAxisGroup(
                  slivers: <Widget>[
                    SliverToBoxAdapter(
                      child: SectionHeader(
                        title: 'Verses for the day',
                        subtitle: '${items.length} to read',
                      ),
                    ),
                    if (items.any((ContentModel c) => c.hasAudio))
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.pageH,
                            0,
                            AppSpacing.pageH,
                            AppSpacing.md,
                          ),
                          child: FilledButton.icon(
                            onPressed: () async {
                              final int queued =
                                  await ref.read(audioControllerProvider).playAll(items);
                              if (queued == 0 && context.mounted) {
                                context.showSnack('No recitations are available yet.');
                              }
                            },
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(46),
                            ),
                            icon: const Icon(Icons.play_arrow_rounded, size: 20),
                            label: const Text('Play these verses'),
                          ),
                        ),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
                      sliver: SliverList.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox.shrink(),
                        itemBuilder: (BuildContext context, int index) {
                          final ContentModel item = items[index];
                          return ContentTile(
                            content: item,
                            index: index + 1,
                            onTap: () => context.openShloka(item.id),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),

            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.pageH,
                  AppSpacing.xxl,
                  AppSpacing.pageH,
                  0,
                ),
                child: FestivalDatesNote(),
              ),
            ),
          ],

          SliverPadding(padding: shellScrollPadding(context)),
        ],
      ),
    );
  }
}

/// The date card — the first thing on the screen, because it is the first
/// question.
class _WhenCard extends StatelessWidget {
  const _WhenCard({
    required this.festival,
    required this.occurrence,
    required this.today,
  });

  final FestivalModel festival;
  final FestivalOccurrence? occurrence;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final bool live = occurrence?.isOngoing(today) ?? false;

    return AppCard(
      elevated: live,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                live ? Icons.celebration_rounded : Icons.event_rounded,
                size: 19,
                color: live ? context.colors.primary : context.colors.onSurfaceVariant,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  occurrence == null
                      ? 'Date not yet published'
                      : Formatters.festivalRange(
                          occurrence!.start,
                          occurrence!.end,
                          now: today,
                        ),
                  style: context.text.titleMedium,
                ),
              ),
              FestivalTimingChipOrNull(occurrence: occurrence, today: today),
            ],
          ),

          if (festival.lunarRule.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(festival.lunarRule, style: context.text.bodySmall),
          ],

          if (occurrence == null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              festival.hasDates
                  ? 'This app\'s calendar runs to ${festival.lastKnownYear}. '
                      'Look the next one up in your panchang using the rule above.'
                  : 'Look this one up in your panchang using the rule above.',
              style: context.text.bodySmall?.copyWith(height: 1.55),
            ),
          ],

          if (festival.isMultiDay && occurrence != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${festival.durationDays} days',
              style: context.text.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// Renders the timing chip, or nothing when there is no date to be timely about.
class FestivalTimingChipOrNull extends StatelessWidget {
  const FestivalTimingChipOrNull({
    required this.occurrence,
    required this.today,
    super.key,
  });

  final FestivalOccurrence? occurrence;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    if (occurrence == null) return const SizedBox.shrink();
    return FestivalTimingChip(occurrence: occurrence, today: today);
  }
}

class _Observances extends StatelessWidget {
  const _Observances({required this.observances});

  final List<FestivalObservance> observances;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SectionHeader(
            title: 'How it is kept',
            subtitle: 'Traditional observances',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
            child: Column(
              children: <Widget>[
                for (final FestivalObservance observance in observances)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: AppCard(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(observance.title, style: context.text.titleSmall),
                          const SizedBox(height: 3),
                          Text(
                            observance.description,
                            style: context.text.bodySmall?.copyWith(height: 1.6),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
}
