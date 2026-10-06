import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/firestore_paths.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/admin_models.dart';
import '../../shared/models/category_model.dart';
import '../../shared/providers/admin_providers.dart';
import 'admin_widgets.dart';

/// The category list.
class AdminCategoryListScreen extends ConsumerWidget {
  const AdminCategoryListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<AdminRecord<CategoryModel>>> records =
        ref.watch(adminCategoriesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Categories'),
        actions: <Widget>[
          IconButton(
            tooltip: 'New category',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => context.go(AppRoutes.adminCategoryNew),
          ),
        ],
      ),
      body: records.when(
        loading: () => const ContentListSkeleton(),
        error: (Object error, StackTrace stack) =>
            const ErrorState(message: 'Categories could not be loaded.'),
        data: (List<AdminRecord<CategoryModel>> items) => ListView.separated(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageH,
            AppSpacing.lg,
            AppSpacing.pageH,
            AppSpacing.huge,
          ),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
          itemBuilder: (BuildContext context, int index) {
            final AdminRecord<CategoryModel> record = items[index];
            final CategoryModel category = record.value;

            return AppCard(
              onTap: () => context.go(AppRoutes.adminCategoryEdit(category.id)),
              child: Row(
                children: <Widget>[
                  DeityAvatar(
                    categoryId: category.id,
                    emoji: category.emoji,
                    size: 44,
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(category.title, style: context.text.titleSmall),
                        Text(
                          // An empty category is the most visible way this
                          // dataset can be wrong, so the count leads rather
                          // than sitting in a badge on the right.
                          category.contentCount == 0
                              ? 'Empty — opens onto nothing'
                              : '${category.contentCount} '
                                  '${category.contentCount == 1 ? 'item' : 'items'} · '
                                  'order ${category.order}',
                          style: context.text.bodySmall?.copyWith(
                            color: category.contentCount == 0
                                ? context.colors.error
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PublishBadge(record.state),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The category editor.
class AdminCategoryEditorScreen extends ConsumerStatefulWidget {
  const AdminCategoryEditorScreen({this.categoryId, super.key});

  final String? categoryId;

  bool get isNew => categoryId == null;

  @override
  ConsumerState<AdminCategoryEditorScreen> createState() =>
      _AdminCategoryEditorScreenState();
}

class _AdminCategoryEditorScreenState
    extends ConsumerState<AdminCategoryEditorScreen> {
  final Map<String, TextEditingController> _fields =
      <String, TextEditingController>{};

  bool _isFeatured = false;
  bool _loaded = false;
  List<ValidationIssue> _issues = const <ValidationIssue>[];

  TextEditingController _field(String key) =>
      _fields.putIfAbsent(key, TextEditingController.new);

  @override
  void dispose() {
    for (final TextEditingController controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _seed(CategoryModel category) {
    if (_loaded) return;
    _loaded = true;

    _field('id').text = category.id;
    _field('title').text = category.title;
    _field('subtitle').text = category.subtitle;
    _field('description').text = category.description;
    _field('emoji').text = category.emoji;
    _field('order').text = '${category.order}';
    _field('imageUrl').text = category.imageUrl ?? '';
    _field('tags').text = AdminListField.format(category.tags);
    _isFeatured = category.isFeatured;
  }

  CategoryModelDraft _draft() => CategoryModelDraft(
        id: _field('id').text.trim(),
        title: _field('title').text.trim(),
        subtitle: _field('subtitle').text.trim(),
        description: _field('description').text.trim(),
        emoji: _field('emoji').text.trim(),
        order: int.tryParse(_field('order').text.trim()) ?? 0,
        imageUrl: _field('imageUrl').text.trim(),
        isFeatured: _isFeatured,
        tags: AdminListField.parse(_field('tags').text),
      );

  Future<void> _save() async {
    final CategoryModelDraft draft = _draft();

    final Set<String> ids =
        (ref.read(adminCategoriesProvider).value ??
                const <AdminRecord<CategoryModel>>[])
            .map((AdminRecord<CategoryModel> r) => r.id)
            .toSet();
    final Map<String, int> counts =
        ref.read(adminContentCountsProvider).value ?? const <String, int>{};

    final List<ValidationIssue> issues = CategoryValidator.validate(
      draft,
      categoryIds: ids,
      contentCounts: counts,
      isNew: widget.isNew,
    );
    setState(() => _issues = issues);

    if (issues.hasErrors) {
      context.showSnack('Fix the errors before saving.',
          icon: Icons.error_outline_rounded);
      return;
    }

    final bool saved = await ref
        .read(adminSaveProvider.notifier)
        .saveCategory(draft.toModel(), isNew: widget.isNew);

    if (!mounted) return;
    if (saved) {
      context.showSnack('Published.', icon: Icons.cloud_done_rounded);
      context.go(AppRoutes.adminCategories);
    } else {
      context.showSnack(
        ref.read(adminSaveProvider).errorMessage ?? 'Could not save.',
        icon: Icons.error_outline_rounded,
        duration: const Duration(seconds: 5),
      );
    }
  }

  Future<void> _revert(CategoryModel category, PublishState state) async {
    final bool confirmed =
        await confirmRevert(context, title: category.title, state: state);
    if (!confirmed || !mounted) return;

    final bool done = await ref.read(adminSaveProvider.notifier).removeOverride(
          collection: FirestorePaths.categories,
          documentId: category.id,
          state: state,
          summary: category.title,
        );

    if (!mounted) return;
    if (done) {
      context.showSnack('Done.', icon: Icons.undo_rounded);
      context.go(AppRoutes.adminCategories);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<AdminRecord<CategoryModel>> records =
        ref.watch(adminCategoriesProvider).value ??
            const <AdminRecord<CategoryModel>>[];

    AdminRecord<CategoryModel>? existing;
    for (final AdminRecord<CategoryModel> record in records) {
      if (record.id == widget.categoryId) existing = record;
    }

    if (widget.isNew) {
      _seed(_blank);
    } else if (existing != null) {
      _seed(existing.value);
    } else if (records.isNotEmpty) {
      // The list loaded and this id is not in it.
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          emoji: '🔎',
          title: 'Not found',
          message: 'No category with id "${widget.categoryId}".',
        ),
      );
    } else {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final PublishState state = existing?.state ?? PublishState.added;
    final AdminSaveState save = ref.watch(adminSaveProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? 'New category' : 'Edit category'),
        actions: <Widget>[
          if (!widget.isNew && state.isOverridden && existing != null)
            IconButton(
              tooltip: state == PublishState.added ? 'Delete' : 'Revert to bundled',
              icon: Icon(
                state == PublishState.added
                    ? Icons.delete_outline_rounded
                    : Icons.undo_rounded,
              ),
              onPressed: () => _revert(existing!.value, state),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.lg,
          AppSpacing.pageH,
          AppSpacing.huge,
        ),
        children: <Widget>[
          if (!widget.isNew) PublishBadge(state),
          const AdminSection('Identity'),
          AdminField(
            label: 'Id',
            controller: _field('id'),
            enabled: widget.isNew,
            error: _issues.forField('id'),
            helper: widget.isNew
                ? 'Also the key into the deity gradient palette — an id with no '
                    'gradient defined falls back to the default saffron.'
                : 'Ids cannot be changed. Every shloka in this category points '
                    'at this string.',
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 96,
                child: AdminField(
                  label: 'Emoji',
                  controller: _field('emoji'),
                  error: _issues.forField('emoji'),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: AdminField(
                  label: 'Title',
                  controller: _field('title'),
                  error: _issues.forField('title'),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Subtitle',
            controller: _field('subtitle'),
            error: _issues.forField('subtitle'),
            helper: 'One line, shown under the title on the Library card.',
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Description',
            controller: _field('description'),
            maxLines: 4,
            error: _issues.forField('description'),
            helper: 'Shown at the top of the category screen.',
          ),

          const AdminSection('Placement'),
          AdminField(
            label: 'Order',
            controller: _field('order'),
            keyboardType: TextInputType.number,
            error: _issues.forField('order'),
            helper: 'Position in the Library grid.',
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminListField(
            label: 'Tags',
            controller: _field('tags'),
            error: _issues.forField('tags'),
            helper: 'Alternate names — bajrangbali, maruti — matched by search.',
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Image URL',
            controller: _field('imageUrl'),
            hint: 'https://…',
            helper: 'Optional. Without one the card uses the emoji over the '
                'deity gradient, which is what every category does today.',
          ),
          const SizedBox(height: AppSpacing.md),
          AdminToggle(
            label: 'Featured',
            subtitle: 'Appears in the Home category rail.',
            value: _isFeatured,
            onChanged: (bool v) => setState(() => _isFeatured = v),
          ),

          const SizedBox(height: AppSpacing.xxl),
          ValidationSummary(_issues),
          const SizedBox(height: AppSpacing.lg),
          FilledButton.icon(
            onPressed: save.isSaving ? null : _save,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            icon: save.isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_upload_rounded),
            label: Text(save.isSaving ? 'Publishing…' : 'Publish'),
          ),
        ],
      ),
    );
  }

  static const CategoryModel _blank = CategoryModel(
    id: '',
    title: '',
    subtitle: '',
    description: '',
    emoji: '🕉',
    order: 0,
  );
}
