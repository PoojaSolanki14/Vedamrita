import 'package:flutter/material.dart';

import '../extensions/context_extensions.dart';
import '../router/app_router.dart';
import '../theme/app_dimens.dart';
import 'common_widgets.dart';

/// The shared way into search from any screen.
///
/// Search used to own a bottom-nav tab. It does not any more, because a tab is
/// for a place you *go* and search is something you *do* to whatever you are
/// already looking at — and because six tabs on a phone crowds every label.
///
/// Losing the tab means every screen that could plausibly be searched has to
/// offer its own way in, or the feature becomes unreachable. That is what this
/// is: one control, used in the header of Home, Library, Watch and Settings, so
/// the affordance is identical everywhere rather than four near-misses.
///
/// It opens search *within the current branch*, so closing it returns to the
/// screen it was opened from.
class SearchEntryBar extends StatelessWidget {
  const SearchEntryBar({this.hint = 'Search shlokas, deities, festivals', super.key});

  final String hint;

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: context.openSearch,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md + 1,
        ),
        color: context.colors.surfaceContainer,
        child: Row(
          children: <Widget>[
            Icon(
              Icons.search_rounded,
              size: 19,
              color: context.colors.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodyMedium,
              ),
            ),
          ],
        ),
      );
}

/// The compact form, for a screen whose header is already a title row.
///
/// A full bar on every screen would push the content down four times over; an
/// icon costs nothing and sits where an action belongs.
class SearchEntryButton extends StatelessWidget {
  const SearchEntryButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: context.openSearch,
        tooltip: 'Search',
        icon: Icon(Icons.search_rounded, color: context.colors.onSurface),
      );
}
