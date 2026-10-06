import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/content_tile.dart';
import '../../shared/models/category_model.dart';
import '../../shared/models/content_model.dart';
import '../../shared/providers/audio_providers.dart';
import '../../shared/providers/content_providers.dart';
import '../../shared/providers/downloads_providers.dart';
import '../shell/app_shell.dart';

/// A single category's contents.
///
/// The header is a collapsing gradient built from the category's own palette,
/// so scrolling into the list keeps the deity's colour as a slim app bar rather
/// than snapping to a neutral one.
class CategoryScreen extends ConsumerWidget {
  const CategoryScreen({required this.categoryId, super.key});

  final String categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<CategoryModel?> category = ref.watch(categoryProvider(categoryId));
    final AsyncValue<List<ContentModel>> content =
        ref.watch(contentByCategoryProvider(categoryId));

    final List<Color> gradient = AppColors.gradientFor(categoryId);

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: <Widget>[
          // Plain SliverAppBar rather than SliverAppBar.large: the large
          // variant manages its own expanded title, which would fight with the
          // FlexibleSpaceBar title below and render it twice.
          SliverAppBar(
            pinned: true,
            expandedHeight: 208,
            backgroundColor: gradient.first,
            foregroundColor: Colors.white,
            iconTheme: const IconThemeData(color: Colors.white),
            // Always light status-bar icons here: the header is a saturated
            // colour in both the light and dark app themes.
            systemOverlayStyle: SystemUiOverlayStyle.light,
            flexibleSpace: FlexibleSpaceBar(
              titlePadding: const EdgeInsets.only(
                left: AppSpacing.pageH,
                bottom: AppSpacing.lg,
                right: AppSpacing.huge,
              ),
              title: Text(
                category.value?.title ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.display(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              background: _CategoryHeader(
                categoryId: categoryId,
                category: category.value,
                gradient: gradient,
              ),
            ),
          ),

          if (category.value?.description.isNotEmpty ?? false)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageH,
                  AppSpacing.xl,
                  AppSpacing.pageH,
                  AppSpacing.sm,
                ),
                child: Text(
                  category.value!.description,
                  style: context.text.bodyMedium?.copyWith(height: 1.65),
                ),
              ),
            ),

          content.when(
            loading: () => const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(top: AppSpacing.xl),
                child: ContentListSkeleton(),
              ),
            ),
            error: (Object error, _) => SliverFillRemaining(
              hasScrollBody: false,
              child: ErrorState(
                message: 'This category could not be loaded.',
                onRetry: () => ref.invalidate(contentByCategoryProvider(categoryId)),
              ),
            ),
            data: (List<ContentModel> items) {
              if (items.isEmpty) {
                return const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    emoji: '🪔',
                    title: 'Coming soon',
                    message:
                        'Content for this category is being prepared. '
                        'It will appear here automatically once published.',
                  ),
                );
              }

              return SliverMainAxisGroup(
                slivers: <Widget>[
                  // Only offered when something in this category actually has a
                  // recording. In Phase 1 content that is nothing, so the row
                  // stays hidden rather than teasing a dead button.
                  if (items.any((ContentModel c) => c.hasAudio))
                    SliverToBoxAdapter(
                      child: _CategoryAudioActions(categoryId: categoryId, items: items),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageH,
                      AppSpacing.lg,
                      AppSpacing.pageH,
                      0,
                    ),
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

          SliverPadding(padding: shellScrollPadding(context)),
        ],
      ),
    );
  }
}

/// Play-all and download-all for a category.
///
/// Both actions are only rendered when at least one item has a recording, so
/// they never appear as buttons that do nothing.
class _CategoryAudioActions extends ConsumerWidget {
  const _CategoryAudioActions({required this.categoryId, required this.items});

  final String categoryId;
  final List<ContentModel> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final BulkDownloadProgress? bulk = ref.watch(bulkDownloadProvider);
    final bool downloading = bulk != null && bulk.categoryId == categoryId;

    final int withAudio = items.where((ContentModel c) => c.hasAudio).length;
    final Set<String> downloaded = ref.watch(downloadedIdsProvider);
    final int alreadyHave = items
        .where((ContentModel c) => c.hasAudio && downloaded.contains(c.id))
        .length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageH,
        AppSpacing.lg,
        AppSpacing.pageH,
        0,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: FilledButton.icon(
              onPressed: () async {
                final int queued =
                    await ref.read(audioControllerProvider).playAll(items);
                if (queued == 0 && context.mounted) {
                  context.showSnack('No recitations are available yet.');
                }
              },
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
              icon: const Icon(Icons.play_arrow_rounded, size: 20),
              label: Text('Play all ($withAudio)'),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          SizedBox(
            height: 46,
            width: 46,
            child: downloading
                ? OutlinedButton(
                    onPressed: () => ref.read(bulkDownloadProvider.notifier).cancel(),
                    style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        value: bulk.fraction,
                        strokeWidth: 2.2,
                      ),
                    ),
                  )
                : OutlinedButton(
                    onPressed: alreadyHave == withAudio
                        ? null
                        : () async {
                            final int done = await ref
                                .read(bulkDownloadProvider.notifier)
                                .downloadCategory(categoryId, items);
                            if (!context.mounted) return;
                            context.showSnack(
                              done == 0
                                  ? 'Nothing to download.'
                                  : 'Downloaded $done ${done == 1 ? 'recitation' : 'recitations'}',
                            );
                          },
                    style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                    child: Icon(
                      alreadyHave == withAudio
                          ? Icons.download_done_rounded
                          : Icons.download_outlined,
                      size: 20,
                      color: alreadyHave == withAudio ? AppColors.success : null,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// The deity's artwork (or its gradient) behind the collapsing app bar.
class _CategoryHeader extends StatelessWidget {
  const _CategoryHeader({
    required this.categoryId,
    required this.category,
    required this.gradient,
  });

  final String categoryId;
  final CategoryModel? category;
  final List<Color> gradient;

  @override
  Widget build(BuildContext context) {
    final String? art = AppColors.artFor(categoryId);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradient,
        ),
      ),
      child: Stack(
        children: <Widget>[
          // The deity's artwork where there is some — the same image, under
          // the same Hero tag, as the tile on Home that opened this screen.
          if (art != null)
            Positioned.fill(
              child: Hero(
                tag: deityArtHeroTag(categoryId),
                child: Image.asset(
                  art,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          // Scrim so the white title stays legible — heavier over a picture,
          // which can be light anywhere, than over the gradient.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  art != null ? const Color(0x33000000) : Colors.transparent,
                  art != null ? const Color(0xB3000000) : const Color(0x4D000000),
                ],
                stops: const <double>[0.35, 1],
              ),
            ),
            child: const SizedBox.expand(),
          ),
          if (category != null)
            Positioned(
              left: AppSpacing.pageH,
              bottom: 54,
              right: AppSpacing.huge,
              child: Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs + 1,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: AppRadius.chip,
                    ),
                    child: Text(
                      '${category!.contentCount} '
                      '${category!.contentCount == 1 ? 'item' : 'items'}',
                      style: AppTypography.ui(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      category!.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.ui(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
