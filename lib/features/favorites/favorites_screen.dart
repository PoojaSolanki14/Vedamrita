import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_router.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/content_tile.dart';
import '../../shared/models/content_model.dart';
import '../../shared/providers/auth_providers.dart';
import '../../shared/providers/favorites_providers.dart';
import '../shell/app_shell.dart';

/// Saved shlokas.
///
/// Swipe-to-remove with an undo snack bar: a bookmark represents something the
/// user chose to keep, so removing it accidentally should always be reversible
/// in one tap.
class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  Future<void> _confirmClearAll(BuildContext context, WidgetRef ref) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Remove all favorites?'),
        content: const Text(
          'This removes every saved shloka from this device. It cannot be undone.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              'Remove all',
              style: TextStyle(color: context.colors.error),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    await ref.read(favoritesControllerProvider).clearAll();
    if (context.mounted) context.showSnack('All favorites removed');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ContentModel>> favorites = ref.watch(favoriteContentProvider);
    final int count = ref.watch(favoriteCountProvider);
    final bool isSignedIn = ref.watch(isSignedInProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageH,
                AppSpacing.xxl,
                AppSpacing.pageH,
                AppSpacing.lg,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Favorites',
                          style: AppTypography.display(
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            color: context.colors.onSurface,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          count == 0
                              ? 'Nothing saved yet'
                              : '$count saved ${count == 1 ? 'shloka' : 'shlokas'}'
                                  '${isSignedIn ? ' · synced' : ' · on this device'}',
                          style: context.text.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  if (count > 0)
                    IconButton(
                      onPressed: () => _confirmClearAll(context, ref),
                      tooltip: 'Remove all',
                      icon: const Icon(Icons.delete_sweep_outlined, size: 22),
                    ),
                ],
              ),
            ),

            Expanded(
              child: favorites.when(
                loading: () => const ContentListSkeleton(count: 5),
                error: (Object error, _) => ErrorState(
                  message: 'Your favorites could not be loaded.',
                  onRetry: () => ref.invalidate(favoriteContentProvider),
                ),
                data: (List<ContentModel> items) {
                  if (items.isEmpty) {
                    return EmptyState(
                      emoji: '🔖',
                      title: 'No favorites yet',
                      message:
                          'Tap the heart on any shloka to keep it here. '
                          'Your favorites work offline and stay on your device.',
                      actionLabel: 'Browse the library',
                      onAction: () => context.go(AppRoutes.library),
                    );
                  }

                  return ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.pageH,
                      0,
                      AppSpacing.pageH,
                      shellScrollPadding(context).bottom,
                    ),
                    physics: const BouncingScrollPhysics(),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox.shrink(),
                    itemBuilder: (BuildContext context, int index) {
                      final ContentModel content = items[index];

                      return Dismissible(
                        key: ValueKey<String>('fav-${content.id}'),
                        direction: DismissDirection.endToStart,
                        background: const _DismissBackground(),
                        onDismissed: (_) async {
                          await ref.read(favoritesControllerProvider).remove(content.id);
                          if (!context.mounted) return;

                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                content: Text('Removed "${content.title}"'),
                                action: SnackBarAction(
                                  label: 'Undo',
                                  onPressed: () =>
                                      ref.read(favoritesControllerProvider).toggle(content),
                                ),
                              ),
                            );
                        },
                        child: ContentTile(
                          content: content,
                          onTap: () => context.openShloka(content.id),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DismissBackground extends StatelessWidget {
  const _DismissBackground();

  @override
  Widget build(BuildContext context) => Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: AppSpacing.xxl),
        decoration: BoxDecoration(
          color: context.colors.error.withValues(alpha: 0.12),
          borderRadius: AppRadius.card,
        ),
        child: Icon(Icons.delete_outline_rounded, color: context.colors.error),
      );
}
