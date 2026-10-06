import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/category_model.dart';
import '../../shared/models/search_filters.dart';
import '../../shared/providers/content_providers.dart';
import '../../shared/providers/downloads_providers.dart';
import '../../shared/providers/favorites_providers.dart';
import '../../shared/providers/search_providers.dart';

/// The search refinement sheet.
///
/// Filters that would return nothing are disabled with a reason rather than
/// hidden: a "Downloaded only" toggle that silently vanishes leaves the user
/// wondering where it went, while one that is greyed out with "no downloads
/// yet" explains itself.
class SearchFiltersSheet extends ConsumerWidget {
  const SearchFiltersSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const SearchFiltersSheet(),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SearchFilters filters = ref.watch(searchFiltersProvider);
    final SearchFiltersNotifier notifier = ref.read(searchFiltersProvider.notifier);

    final AsyncValue<List<CategoryModel>> categories = ref.watch(categoriesProvider);
    final int favoriteCount = ref.watch(favoriteCountProvider);
    final int downloadCount = ref.watch(downloadCountProvider);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.sm,
          AppSpacing.pageH,
          AppSpacing.xxl,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(child: Text('Refine', style: context.text.titleLarge)),
                  if (filters.isActive)
                    TextButton(
                      onPressed: notifier.clear,
                      child: const Text('Clear all'),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              // ---- Quick toggles ----
              Text('Show only', style: context.text.labelMedium),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  _FilterToggle(
                    label: 'Favourites',
                    icon: Icons.favorite_rounded,
                    selected: filters.favoritesOnly,
                    // Disabled with a reason, not hidden.
                    disabledReason: favoriteCount == 0 ? 'No favourites yet' : null,
                    onTap: notifier.toggleFavoritesOnly,
                  ),
                  _FilterToggle(
                    label: 'Has audio',
                    icon: Icons.graphic_eq_rounded,
                    selected: filters.withAudioOnly,
                    onTap: notifier.toggleWithAudioOnly,
                  ),
                  _FilterToggle(
                    label: 'Downloaded',
                    icon: Icons.download_done_rounded,
                    selected: filters.downloadedOnly,
                    disabledReason: downloadCount == 0 ? 'No downloads yet' : null,
                    onTap: notifier.toggleDownloadedOnly,
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.xl),

              // ---- Category ----
              Text('Category', style: context.text.labelMedium),
              const SizedBox(height: AppSpacing.md),
              categories.maybeWhen(
                orElse: () => const SizedBox.shrink(),
                data: (List<CategoryModel> list) => Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: <Widget>[
                    AppChip(
                      label: 'All',
                      selected: filters.categoryId == null,
                      onTap: () => notifier.setCategory(null),
                    ),
                    for (final CategoryModel category in list)
                      AppChip(
                        label: '${category.emoji}  ${category.title}',
                        selected: filters.categoryId == category.id,
                        onTap: () => notifier.setCategory(
                          filters.categoryId == category.id ? null : category.id,
                        ),
                      ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpacing.xl),

              // ---- Sort ----
              Text('Sort by', style: context.text.labelMedium),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  for (final SearchSort option in SearchSort.values)
                    AppChip(
                      label: option.label,
                      selected: filters.sort == option,
                      onTap: () => notifier.setSort(option),
                    ),
                ],
              ),

              const SizedBox(height: AppSpacing.xxl),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Show results'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterToggle extends StatelessWidget {
  const _FilterToggle({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.disabledReason,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final String? disabledReason;

  @override
  Widget build(BuildContext context) {
    final bool disabled = disabledReason != null;

    return Tooltip(
      message: disabledReason ?? '',
      triggerMode: disabled ? TooltipTriggerMode.tap : TooltipTriggerMode.manual,
      child: Opacity(
        opacity: disabled ? 0.45 : 1,
        child: IgnorePointer(
          ignoring: false,
          child: AppChip(
            label: disabled ? '$label · ${disabledReason!}' : label,
            icon: icon,
            selected: selected && !disabled,
            onTap: disabled ? () {} : onTap,
          ),
        ),
      ),
    );
  }
}

/// The filter button shown beside the search field, with an active-count badge.
class SearchFilterButton extends ConsumerWidget {
  const SearchFilterButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SearchFilters filters = ref.watch(searchFiltersProvider);
    final int count = filters.activeCount;

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        IconButton(
          onPressed: () => SearchFiltersSheet.show(context),
          tooltip: 'Refine search',
          icon: Icon(
            Icons.tune_rounded,
            color: filters.isActive ? AppColors.saffronDeep : context.colors.onSurfaceVariant,
          ),
        ),
        if (count > 0)
          Positioned(
            right: 4,
            top: 4,
            child: Container(
              width: 16,
              height: 16,
              decoration: const BoxDecoration(
                color: AppColors.saffronDeep,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                '$count',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  height: 1.1,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
