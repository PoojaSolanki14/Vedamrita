import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/content_tile.dart';
import '../../shared/models/collection_model.dart';
import '../../shared/models/content_model.dart';
import '../../shared/providers/audio_providers.dart';
import '../../shared/providers/collection_providers.dart';
import '../shell/app_shell.dart';

/// One collection's verses, in their authored order.
///
/// The order is editorial and load-bearing — "Beginner's Path" is a sequence,
/// not a set — so items are numbered and never re-sorted.
class CollectionDetailScreen extends ConsumerWidget {
  const CollectionDetailScreen({required this.collectionId, super.key});

  final String collectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<CollectionModel?> collection =
        ref.watch(collectionProvider(collectionId));
    final AsyncValue<List<ContentModel>> content =
        ref.watch(collectionContentProvider(collectionId));

    final CollectionModel? model = collection.value;
    final List<Color> gradient = model?.colors ?? const <Color>[Color(0xFFE87A1E), Color(0xFFFFB865)];

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: <Widget>[
          SliverAppBar(
            pinned: true,
            expandedHeight: 190,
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
                    top: 30,
                    child: Opacity(
                      opacity: 0.16,
                      child: Text(
                        model?.emoji ?? '🗂',
                        style: const TextStyle(fontSize: 130),
                      ),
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

          if (model != null && model.description.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageH,
                  AppSpacing.xl,
                  AppSpacing.pageH,
                  AppSpacing.sm,
                ),
                child: Text(
                  model.description,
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
                message: 'This collection could not be loaded.',
                onRetry: () => ref.invalidate(collectionContentProvider(collectionId)),
              ),
            ),
            data: (List<ContentModel> items) {
              if (items.isEmpty) {
                return const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    emoji: '🗂',
                    title: 'Nothing here yet',
                    message: 'The verses in this collection are being prepared.',
                  ),
                );
              }

              return SliverMainAxisGroup(
                slivers: <Widget>[
                  if (items.any((ContentModel c) => c.hasAudio))
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.pageH,
                          AppSpacing.lg,
                          AppSpacing.pageH,
                          0,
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
                          label: const Text('Play this collection'),
                        ),
                      ),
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
