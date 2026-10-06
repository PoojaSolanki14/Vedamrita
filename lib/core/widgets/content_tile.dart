import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/content_model.dart';
import '../../shared/providers/favorites_providers.dart';
import '../extensions/context_extensions.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_typography.dart';
import 'common_widgets.dart';

/// A row representing one shloka in a list.
///
/// A flat row over a hairline, like an entry in a table of contents — not a
/// card. Lists of these are laid edge to edge with no separator of their own;
/// the rule under each row does the dividing.
///
/// Consumes providers directly rather than taking `isFavorite` as a parameter,
/// so favouriting from the reader updates every visible list row without the
/// parent having to rebuild.
class ContentTile extends ConsumerWidget {
  const ContentTile({
    required this.content,
    required this.onTap,
    this.showFavorite = true,
    this.showRule = true,
    this.trailing,
    this.index,
    super.key,
  });

  final ContentModel content;
  final VoidCallback onTap;
  final bool showFavorite;

  /// Whether to draw the hairline under the row. Off for the last row of a
  /// list that already ends in a rule of its own.
  final bool showRule;
  final Widget? trailing;

  /// When supplied, the row leads with its number — used in listings where
  /// order carries meaning (Gita verses).
  final int? index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isFavorite = ref.watch(isFavoriteProvider(content.id));

    return PressableRow(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        decoration: showRule
            ? BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: AppColors.rule(context.brightness)),
                ),
              )
            : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (index != null)
              SizedBox(
                width: 36,
                child: Text(
                  '$index',
                  style: AppTypography.display(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accent(context.brightness),
                    height: 1.15,
                  ),
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    content.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.display(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: context.colors.onSurface,
                      height: 1.25,
                    ),
                  ),
                  if (content.preview.isNotEmpty) ...<Widget>[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      content.preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.sanskrit(
                        scale: 1,
                        baseSize: 14,
                        color: context.colors.onSurfaceVariant,
                      ).copyWith(height: 1.5),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    content.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
            if (trailing != null)
              trailing!
            else ...<Widget>[
              if (content.hasAudio)
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: AppSpacing.sm),
                  child: Icon(
                    Icons.graphic_eq_rounded,
                    size: 16,
                    color: context.colors.onSurfaceVariant.withValues(alpha: 0.6),
                  ),
                ),
              if (showFavorite)
                FavoriteButton(
                  isFavorite: isFavorite,
                  size: 20,
                  onTap: () => ref.read(favoritesControllerProvider).toggle(content),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
