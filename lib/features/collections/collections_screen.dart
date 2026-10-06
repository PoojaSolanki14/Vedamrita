import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/collection_model.dart';
import '../../shared/providers/collection_providers.dart';
import '../shell/app_shell.dart';

/// All curated collections.
///
/// Collections are the second axis of the library. Categories answer "who is
/// this about"; collections answer "what is this *for*" — before an exam, in
/// bereavement, when you have one minute. Most readers arrive with an occasion,
/// not a deity, which is why this exists alongside the Library rather than
/// inside it.
class CollectionsScreen extends ConsumerWidget {
  const CollectionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<CollectionModel>> collections =
        ref.watch(collectionsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Collections')),
      body: SafeArea(
        top: false,
        child: collections.when(
          loading: () => const CategoryGridSkeleton(count: 4),
          error: (Object error, _) => ErrorState(
            message: 'Collections could not be loaded.',
            onRetry: () => ref.invalidate(collectionsProvider),
          ),
          data: (List<CollectionModel> list) {
            if (list.isEmpty) {
              return const EmptyState(
                emoji: '🗂',
                title: 'No collections yet',
                message: 'Curated sets of shlokas will appear here.',
              );
            }

            return ListView.separated(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                AppSpacing.pageH,
                AppSpacing.lg,
                AppSpacing.pageH,
                shellScrollPadding(context).bottom,
              ),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
              itemBuilder: (BuildContext context, int index) => CollectionCard(
                collection: list[index],
              )
                  .animate(delay: Duration(milliseconds: 40 * (index < 8 ? index : 8)))
                  .fadeIn(duration: 340.ms)
                  .slideY(begin: 0.08, end: 0),
            );
          },
        ),
      ),
    );
  }
}

/// A full-width collection card.
class CollectionCard extends StatelessWidget {
  const CollectionCard({required this.collection, super.key});

  final CollectionModel collection;

  @override
  Widget build(BuildContext context) {
    final List<Color> gradient = collection.colors;

    return PressableScale(
      onTap: () => context.push(AppRoutes.collection(collection.id)),
      borderRadius: AppRadius.card,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
          ),
          borderRadius: AppRadius.card,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: gradient.last.withValues(alpha: 0.30),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.20),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              alignment: Alignment.center,
              child: Text(collection.emoji, style: const TextStyle(fontSize: 26)),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    collection.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.ui(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    collection.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.ui(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm + 2,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.18),
                      borderRadius: AppRadius.chip,
                    ),
                    child: Text(
                      '${collection.itemCount} verses',
                      style: AppTypography.ui(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white70),
          ],
        ),
      ),
    );
  }
}

/// Compact card for the Home screen rail.
class CollectionRailCard extends StatelessWidget {
  const CollectionRailCard({required this.collection, super.key});

  final CollectionModel collection;

  @override
  Widget build(BuildContext context) {
    final List<Color> gradient = collection.colors;

    return PressableScale(
      onTap: () => context.push(AppRoutes.collection(collection.id)),
      borderRadius: AppRadius.card,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
          ),
          borderRadius: AppRadius.card,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: gradient.last.withValues(alpha: 0.28),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(collection.emoji, style: const TextStyle(fontSize: 26)),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  collection.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.ui(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1.25,
                  ),
                ),
                Text(
                  '${collection.itemCount} verses',
                  style: AppTypography.ui(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
