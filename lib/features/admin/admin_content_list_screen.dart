import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/firestore_paths.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/admin_models.dart';
import '../../shared/models/category_model.dart';
import '../../shared/models/content_model.dart';
import '../../shared/providers/admin_providers.dart';
import '../../shared/providers/content_providers.dart';
import 'admin_widgets.dart';

/// The shloka list.
///
/// Searches through the app's own search rather than a separate admin query, so
/// an admin hunting for a verse finds it the same way a reader would — and so a
/// verse that is hard to find here is a verse that is hard to find in the app,
/// which is worth knowing.
class AdminContentListScreen extends ConsumerStatefulWidget {
  const AdminContentListScreen({super.key});

  @override
  ConsumerState<AdminContentListScreen> createState() =>
      _AdminContentListScreenState();
}

class _AdminContentListScreenState extends ConsumerState<AdminContentListScreen> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AdminFilter filter = ref.watch(adminFilterProvider);
    final AdminFilterNotifier notifier = ref.read(adminFilterProvider.notifier);
    final AsyncValue<List<AdminRecord<ContentModel>>> records =
        ref.watch(adminContentProvider);
    final bool labelsResolved = ref
            .watch(adminOverridesResolvedProvider(FirestorePaths.content))
            .value ??
        true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shlokas'),
        actions: <Widget>[
          IconButton(
            tooltip: 'New shloka',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => context.go(AppRoutes.adminContentNew),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageH,
              AppSpacing.md,
              AppSpacing.pageH,
              AppSpacing.sm,
            ),
            child: TextField(
              controller: _search,
              onChanged: notifier.setQuery,
              decoration: InputDecoration(
                hintText: 'Search title, tags, Sanskrit…',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: filter.query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _search.clear();
                          notifier.setQuery('');
                        },
                      ),
                filled: true,
                fillColor: context.colors.surfaceContainer,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  borderSide: BorderSide(color: context.colors.outline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  borderSide: BorderSide(color: context.colors.outline),
                ),
              ),
            ),
          ),

          _FilterRail(filter: filter, notifier: notifier),

          if (!labelsResolved)
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.pageH,
                AppSpacing.sm,
                AppSpacing.pageH,
                0,
              ),
              child: AdminNotice(
                icon: Icons.cloud_off_rounded,
                message:
                    'Could not reach Firestore, so every row reads as Bundled '
                    'whether or not it has been edited. The list itself is '
                    'complete — only the labels are unknown.',
              ),
            ),

          Expanded(
            child: records.when(
              loading: () => const ContentListSkeleton(),
              error: (Object error, StackTrace stack) => const ErrorState(
                message: 'The shloka list could not be loaded.',
              ),
              data: (List<AdminRecord<ContentModel>> items) => items.isEmpty
                  ? EmptyState(
                      emoji: '🔎',
                      title: filter.isActive ? 'Nothing matches' : 'Nothing here',
                      message: filter.isActive
                          ? 'No shloka matches the filters you have set.'
                          : 'The library is empty, which should not be possible '
                              'with the bundled data present.',
                      actionLabel: filter.isActive ? 'Clear filters' : null,
                      onAction: filter.isActive
                          ? () {
                              _search.clear();
                              notifier.clear();
                            }
                          : null,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.pageH,
                        AppSpacing.sm,
                        AppSpacing.pageH,
                        AppSpacing.huge,
                      ),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (BuildContext context, int index) =>
                          _ContentRow(record: items[index]),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Category and "changed only" filters.
class _FilterRail extends ConsumerWidget {
  const _FilterRail({required this.filter, required this.notifier});

  final AdminFilter filter;
  final AdminFilterNotifier notifier;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<CategoryModel> categories =
        ref.watch(categoriesProvider).value ?? const <CategoryModel>[];

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
        children: <Widget>[
          AppChip(
            label: 'Changed only',
            icon: Icons.edit_note_rounded,
            selected: filter.overriddenOnly,
            onTap: notifier.toggleOverriddenOnly,
          ),
          const SizedBox(width: AppSpacing.sm),
          AppChip(
            label: filter.categoryId == null
                ? 'All categories'
                : _titleFor(categories, filter.categoryId!),
            icon: Icons.filter_list_rounded,
            selected: filter.categoryId != null,
            onTap: () => _pickCategory(context, categories),
          ),
        ],
      ),
    );
  }

  static String _titleFor(List<CategoryModel> categories, String id) {
    for (final CategoryModel category in categories) {
      if (category.id == id) return category.title;
    }
    return id;
  }

  Future<void> _pickCategory(
    BuildContext context,
    List<CategoryModel> categories,
  ) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (BuildContext context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
            children: <Widget>[
              ListTile(
                title: const Text('All categories'),
                trailing: filter.categoryId == null
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () {
                  notifier.setCategory(null);
                  Navigator.of(context).pop();
                },
              ),
              for (final CategoryModel category in categories)
                ListTile(
                  leading: Text(
                    category.emoji,
                    style: const TextStyle(fontSize: 20),
                  ),
                  title: Text(category.title),
                  subtitle: Text('${category.contentCount} items'),
                  trailing: filter.categoryId == category.id
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () {
                    notifier.setCategory(category.id);
                    Navigator.of(context).pop();
                  },
                ),
            ],
          ),
        ),
      );
}

class _ContentRow extends StatelessWidget {
  const _ContentRow({required this.record});

  final AdminRecord<ContentModel> record;

  @override
  Widget build(BuildContext context) {
    final ContentModel item = record.value;

    return AppCard(
      onTap: () => context.go(AppRoutes.adminContentEdit(item.id)),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              PublishBadge(record.state),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            item.subtitle.isEmpty ? item.categoryId : item.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            item.preview,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            // Fixed scale rather than the reader's: this is a list row, and a
            // reader who has chosen extra-large scripture does not want the
            // admin index reflowing to two lines a row.
            style: AppTypography.sanskrit(
              scale: 1,
              baseSize: 14,
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              AdminIdChip(item.id),
              const Spacer(),
              // The flags that change where an item appears, shown here so the
              // Home rails can be audited without opening every record.
              if (item.isDaily) const _Flag(icon: Icons.today_rounded, label: 'Daily'),
              if (item.isFeatured)
                const _Flag(icon: Icons.star_rounded, label: 'Featured'),
              if (item.hasAudio)
                const _Flag(icon: Icons.graphic_eq_rounded, label: 'Audio'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Flag extends StatelessWidget {
  const _Flag({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: AppSpacing.sm),
        child: Tooltip(
          message: label,
          child: Icon(icon, size: 15, color: context.colors.onSurfaceVariant),
        ),
      );
}
