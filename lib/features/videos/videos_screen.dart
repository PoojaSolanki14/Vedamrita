import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/category_model.dart';
import '../../shared/providers/learning_providers.dart';
import '../../shared/providers/settings_providers.dart';
import '../shell/app_shell.dart';

/// Watch — a card per deity, opening that deity's videos.
///
/// ## Why cards rather than one long grouped list
///
/// The first version listed every video under category headings in a single
/// scroll. That was fine at thirteen videos and stopped being fine at nearly
/// forty: reaching the Devi's garba meant a dozen swipes past Krishna's
/// bhajans, and the thing actually being chosen between — which deity to sit
/// with — was buried in the scroll rather than presented.
///
/// So the top level is the choice, drawn the same way the Library draws it:
/// the same artwork, the same gradients, the same order. Someone who knows
/// Krishna sits fourth in the Library finds it fourth here.
class VideosScreen extends ConsumerWidget {
  const VideosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<VideoGroup>> grouped = ref.watch(videosByCategoryProvider);
    final Strings strings = ref.watch(stringsProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: grouped.when(
          loading: () => const CategoryGridSkeleton(),
          error: (Object error, StackTrace stack) =>
              const ErrorState(message: 'Videos could not be loaded.'),
          data: (List<VideoGroup> groups) {
            final int total =
                groups.fold(0, (int sum, VideoGroup g) => sum + g.entries.length);

            return CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: <Widget>[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageH,
                      AppSpacing.xxl,
                      AppSpacing.pageH,
                      AppSpacing.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          strings.watch,
                          style: AppTypography.display(
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            color: context.colors.onSurface,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          total == 0 ? strings.noVideosYet : strings.watchSubtitle,
                          style: context.text.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ),

                // Saved sits above the deities, because it is the one row whose
                // contents the reader chose rather than the app.
                if (ref.watch(savedVideoCountProvider) case final int saved
                    when saved > 0)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.pageH,
                        0,
                        AppSpacing.pageH,
                        AppSpacing.lg,
                      ),
                      child: AppCard(
                        onTap: () => context.push(AppRoutes.savedVideos),
                        color: AppColors.favorite
                            .withValues(alpha: context.isDark ? 0.16 : 0.09),
                        child: Row(
                          children: <Widget>[
                            const Icon(
                              Icons.favorite_rounded,
                              color: AppColors.favorite,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(strings.saved, style: context.text.titleSmall),
                                  Text(
                                    strings.videoCount(saved),
                                    style: context.text.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: context.colors.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                if (groups.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      emoji: '🎬',
                      title: strings.noVideosYet,
                      message: strings.savedHint,
                    ),
                  )
                else
                  SliverPadding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: context.gridColumns,
                        crossAxisSpacing: AppSpacing.md,
                        mainAxisSpacing: AppSpacing.md,
                        childAspectRatio: 0.92,
                      ),
                      itemCount: groups.length,
                      itemBuilder: (BuildContext context, int index) => _CategoryCard(
                        group: groups[index],
                        // Capped at 8: beyond that the last card would still be
                        // fading in after the user has scrolled past it.
                        delay: Duration(milliseconds: 40 * (index < 8 ? index : 8)),
                      ),
                    ),
                  ),

                SliverPadding(padding: shellScrollPadding(context)),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One deity, with the count of what is behind it.
///
/// Deliberately the Library card's design rather than a new one: two screens
/// showing the same taxonomy in two visual languages would read as two
/// unrelated lists that happen to share names.
class _CategoryCard extends ConsumerWidget {
  const _CategoryCard({required this.group, required this.delay});

  final VideoGroup group;
  final Duration delay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CategoryModel category = group.category;
    final List<Color> gradient = AppColors.gradientFor(category.id);
    final String? art = AppColors.artFor(category.id);
    final int count = group.entries.length;
    final Strings strings = ref.watch(stringsProvider);

    return PressableScale(
      onTap: () => context.push(AppRoutes.categoryVideos(category.id)),
      borderRadius: AppRadius.card,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          // The gradient stays underneath: it is what a category with no
          // artwork uses, and what shows while the image decodes.
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
          ),
          borderRadius: AppRadius.card,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: gradient.last.withValues(alpha: 0.30),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (art != null) ...<Widget>[
              Image.asset(
                art,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(gradient: AppColors.artScrim),
              ),
            ],
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(category.emoji, style: const TextStyle(fontSize: 26)),
                      const Spacer(),
                      const Icon(
                        Icons.play_circle_fill_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        category.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.ui(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm + 1,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.24),
                          borderRadius: AppRadius.chip,
                        ),
                        child: Text(
                          strings.videoCount(count),
                          style: AppTypography.ui(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ).animate(delay: delay).fadeIn(duration: 380.ms).slideY(begin: 0.12, end: 0);
  }
}
