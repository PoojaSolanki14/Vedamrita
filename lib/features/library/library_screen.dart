import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/router/app_router.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/search_entry.dart';
import '../../shared/models/category_model.dart';
import '../../shared/providers/content_providers.dart';
import '../../shared/providers/settings_providers.dart';
import '../shell/app_shell.dart';

/// The Library — every category as a gradient card.
///
/// The grid is the app's front door for browsing, so each tile leans on colour
/// and a large glyph rather than text density. Column count comes from
/// [BuildContextX.gridColumns], giving 2 on phones and 3–4 on tablets and
/// desktop without a separate layout.
class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<CategoryModel>> categories = ref.watch(categoriesProvider);
    final Strings strings = ref.watch(stringsProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.saffron,
          onRefresh: () => refreshContent(ref),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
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
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              strings.library,
                              style: AppTypography.display(
                                fontSize: 34,
                                fontWeight: FontWeight.w700,
                                color: context.colors.onSurface,
                              ),
                            ),
                          ),
                          const SearchEntryButton(),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        strings.librarySubtitle,
                        style: context.text.bodyMedium,
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      // The other axes of the library. Categories answer "who
                      // is this about"; collections answer "what is this for";
                      // festivals answer "what is today"; complete texts answer
                      // none of those — they are read straight through.
                      _LibraryShortcut(
                        emoji: '📜',
                        title: strings.completeTexts,
                        subtitle: strings.completeTextsSubtitle,
                        route: AppRoutes.scripture,
                        tint: AppColors.info,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      _LibraryShortcut(
                        emoji: '🗂',
                        title: strings.collections,
                        subtitle: strings.collectionsSubtitle,
                        route: AppRoutes.collections,
                        tint: AppColors.gold,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      _LibraryShortcut(
                        emoji: '🪔',
                        title: strings.festivals,
                        subtitle: strings.festivalsSubtitle,
                        route: AppRoutes.festivals,
                        tint: AppColors.saffron,
                      ),

                      // Two ways in for someone who cannot yet read the script,
                      // or is not yet reading at all.
                      const SizedBox(height: AppSpacing.sm),
                      _LibraryShortcut(
                        emoji: '🧒',
                        title: strings.forChildren,
                        subtitle: strings.forChildrenSubtitle,
                        route: AppRoutes.kids,
                        tint: AppColors.success,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      _LibraryShortcut(
                        emoji: '🔤',
                        title: strings.howToSayIt,
                        subtitle: strings.howToSayItSubtitle,
                        route: AppRoutes.pronunciation,
                        tint: AppColors.info,
                      ),
                    ],
                  ),
                ),
              ),

              categories.when(
                loading: () => const SliverToBoxAdapter(child: CategoryGridSkeleton()),
                error: (Object error, _) => SliverFillRemaining(
                  hasScrollBody: false,
                  child: ErrorState(
                    message: 'The library could not be loaded. Pull down to try again.',
                    onRetry: () => ref.invalidate(categoriesProvider),
                  ),
                ),
                data: (List<CategoryModel> list) {
                  if (list.isEmpty) {
                    return const SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyState(
                        emoji: '📚',
                        title: 'Nothing here yet',
                        message: 'Categories will appear once content is available.',
                      ),
                    );
                  }

                  return SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: context.gridColumns,
                        crossAxisSpacing: AppSpacing.md,
                        mainAxisSpacing: AppSpacing.md,
                        childAspectRatio: 0.92,
                      ),
                      itemCount: list.length,
                      itemBuilder: (BuildContext context, int index) => _CategoryCard(
                        category: list[index],
                        // Stagger capped at 8 items: beyond that the last card
                        // would still be fading in after the user has scrolled.
                        delay: Duration(milliseconds: 40 * (index < 8 ? index : 8)),
                      ),
                    ),
                  );
                },
              ),

              SliverPadding(padding: shellScrollPadding(context)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row linking out of the Library to one of its other axes.
class _LibraryShortcut extends StatelessWidget {
  const _LibraryShortcut({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.route,
    required this.tint,
  });

  final String emoji;
  final String title;
  final String subtitle;
  final String route;
  final Color tint;

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: () => context.push(route),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: <Widget>[
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: context.isDark ? 0.18 : 0.12),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              alignment: Alignment.center,
              child: Text(emoji, style: const TextStyle(fontSize: 20)),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(title, style: context.text.titleMedium),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
      );
}

class _CategoryCard extends ConsumerWidget {
  const _CategoryCard({required this.category, required this.delay});

  final CategoryModel category;
  final Duration delay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<Color> gradient = AppColors.gradientFor(category.id);
    final String? art = AppColors.artFor(category.id);
    final Strings strings = ref.watch(stringsProvider);

    return PressableScale(
      onTap: () => context.openCategory(category.id),
      borderRadius: AppRadius.card,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          // The gradient stays underneath rather than being replaced. It is
          // what a category without artwork uses, and it is also what shows
          // while the image decodes — so a card never flashes empty.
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
                // A missing or corrupt asset falls back to the gradient it is
                // already sitting on, rather than to a broken-image glyph.
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
              // Without this, white text over a pale image — Saraswati on a
              // white lotus — is unreadable.
              const DecoratedBox(decoration: BoxDecoration(gradient: AppColors.artScrim)),
            ],
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(category.emoji, style: const TextStyle(fontSize: 30)),
                const Spacer(),
                if (category.isFeatured)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.24),
                      borderRadius: AppRadius.chip,
                    ),
                    child: Text(
                      'POPULAR',
                      style: AppTypography.ui(
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.7,
                      ),
                    ),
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
                const SizedBox(height: 2),
                Text(
                  category.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.ui(
                    fontSize: 10.5,
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm + 1, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.18),
                    borderRadius: AppRadius.chip,
                  ),
                  child: Text(
                    strings.itemCount(category.contentCount),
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
