import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../shared/models/admin_models.dart';
import '../../shared/models/category_model.dart';
import '../../shared/models/content_model.dart';
import '../../shared/providers/admin_providers.dart';
import '../../shared/providers/content_providers.dart';
import 'admin_widgets.dart';

/// The shloka editor.
///
/// The three script fields are rendered in the same faces the reader sees,
/// which is the whole reason the panel lives inside the app. A Devanagari line
/// that is going to wrap badly, or a Gujarati meaning that was pasted in the
/// wrong script, is obvious here and invisible in a plain-text admin form.
class AdminContentEditorScreen extends ConsumerStatefulWidget {
  const AdminContentEditorScreen({this.contentId, super.key});

  /// Null when creating.
  final String? contentId;

  bool get isNew => contentId == null;

  @override
  ConsumerState<AdminContentEditorScreen> createState() =>
      _AdminContentEditorScreenState();
}

class _AdminContentEditorScreenState
    extends ConsumerState<AdminContentEditorScreen> {
  final Map<String, TextEditingController> _fields =
      <String, TextEditingController>{};

  String _categoryId = '';
  bool _isFeatured = false;
  bool _isPopular = false;
  bool _isDaily = false;

  /// Populated once, from the loaded record. Guards against the form being
  /// re-seeded from the provider on every rebuild, which would silently discard
  /// whatever was being typed the moment anything else invalidated.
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

  void _seed(ContentModel item) {
    if (_loaded) return;
    _loaded = true;

    _field('id').text = item.id;
    _field('title').text = item.title;
    _field('subtitle').text = item.subtitle;
    _field('sanskrit').text = item.translations.sanskrit;
    _field('transliteration').text = item.translations.transliteration ?? '';
    _field('hindiMeaning').text = item.translations.hindiMeaning;
    _field('gujaratiMeaning').text = item.translations.gujaratiMeaning;
    _field('order').text = '${item.order}';
    _field('audioUrl').text = item.audioUrl ?? '';
    _field('tags').text = AdminListField.format(item.tags);

    _categoryId = item.categoryId;
    _isFeatured = item.isFeatured;
    _isPopular = item.isPopular;
    _isDaily = item.isDaily;
  }

  /// Builds the model the form currently describes.
  ///
  /// [position] and [scriptureRef] are carried through untouched from the
  /// record being edited. They are not editable here — a verse's place inside a
  /// work is structural, derived from its id, and letting a form disagree with
  /// the id would break the resolution every deep link depends on.
  ContentModel _draft(ContentModel? original) => ContentModel(
        id: _field('id').text.trim(),
        categoryId: _categoryId,
        title: _field('title').text.trim(),
        subtitle: _field('subtitle').text.trim(),
        translations: Translations(
          sanskrit: _field('sanskrit').text.trim(),
          hindiMeaning: _field('hindiMeaning').text.trim(),
          gujaratiMeaning: _field('gujaratiMeaning').text.trim(),
          transliteration: _field('transliteration').text.trim().isEmpty
              ? null
              : _field('transliteration').text.trim(),
        ),
        order: int.tryParse(_field('order').text.trim()) ?? 0,
        audioUrl: _field('audioUrl').text.trim().isEmpty
            ? null
            : _field('audioUrl').text.trim(),
        thumbnail: original?.thumbnail,
        tags: AdminListField.parse(_field('tags').text),
        isFeatured: _isFeatured,
        isPopular: _isPopular,
        isDaily: _isDaily,
        updatedAt: DateTime.now(),
        position: original?.position,
        scriptureRef: original?.scriptureRef,
      );

  Future<void> _save(ContentModel? original) async {
    final ContentModel draft = _draft(original);

    final Set<String> categoryIds =
        (ref.read(categoriesProvider).value ?? const <CategoryModel>[])
            .map((CategoryModel c) => c.id)
            .toSet();
    final Set<String> contentIds =
        ref.read(adminAllContentIdsProvider).value ?? const <String>{};

    final List<ValidationIssue> issues = ContentValidator.validate(
      draft,
      categoryIds: categoryIds,
      contentIds: contentIds,
      isNew: widget.isNew,
    );
    setState(() => _issues = issues);

    if (issues.hasErrors) {
      context.showSnack(
        'Fix the errors before saving.',
        icon: Icons.error_outline_rounded,
      );
      return;
    }

    final bool saved = await ref
        .read(adminSaveProvider.notifier)
        .saveContent(draft, isNew: widget.isNew);

    if (!mounted) return;

    if (saved) {
      context.showSnack('Published — live for every reader.',
          icon: Icons.cloud_done_rounded);
      context.go(AppRoutes.adminContent);
      return;
    }

    context.showSnack(
      ref.read(adminSaveProvider).errorMessage ?? 'Could not save.',
      icon: Icons.error_outline_rounded,
      duration: const Duration(seconds: 5),
    );
  }

  Future<void> _revert(ContentModel item, PublishState state) async {
    final bool confirmed =
        await confirmRevert(context, title: item.title, state: state);
    if (!confirmed || !mounted) return;

    final bool done = await ref.read(adminSaveProvider.notifier).removeOverride(
          collection: FirestorePaths.content,
          documentId: item.id,
          state: state,
          summary: item.title,
        );

    if (!mounted) return;
    if (done) {
      context.showSnack(
        state == PublishState.added ? 'Deleted.' : 'Reverted to the bundled version.',
        icon: Icons.undo_rounded,
      );
      context.go(AppRoutes.adminContent);
    } else {
      context.showSnack(
        ref.read(adminSaveProvider).errorMessage ?? 'Could not undo.',
        icon: Icons.error_outline_rounded,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isNew) {
      _seed(_blank);
      return _form(original: null, state: PublishState.added);
    }

    final AsyncValue<ContentModel?> item =
        ref.watch(contentByIdProvider(widget.contentId!));

    return item.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (Object error, StackTrace stack) => Scaffold(
        appBar: AppBar(),
        body: const ErrorState(message: 'That shloka could not be loaded.'),
      ),
      data: (ContentModel? value) {
        if (value == null) {
          return Scaffold(
            appBar: AppBar(),
            body: EmptyState(
              emoji: '🔎',
              title: 'Not found',
              message: 'No shloka with id "${widget.contentId}".',
            ),
          );
        }
        _seed(value);

        final Set<String> overridden = ref
                .watch(adminOverriddenIdsProvider(FirestorePaths.content))
                .value ??
            const <String>{};
        final Set<String> bundled =
            ref.watch(adminBundledContentIdsProvider).value ??
                const <String>{};

        return _form(
          original: value,
          state: publishStateFor(
            id: value.id,
            bundledIds: bundled,
            overriddenIds: overridden,
          ),
        );
      },
    );
  }

  static const ContentModel _blank = ContentModel(
    id: '',
    categoryId: '',
    title: '',
    subtitle: '',
    translations: Translations(sanskrit: '', hindiMeaning: '', gujaratiMeaning: ''),
    order: 0,
  );

  Widget _form({required ContentModel? original, required PublishState state}) {
    final AdminSaveState save = ref.watch(adminSaveProvider);
    final List<CategoryModel> categories =
        ref.watch(categoriesProvider).value ?? const <CategoryModel>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? 'New shloka' : 'Edit shloka'),
        actions: <Widget>[
          if (!widget.isNew && state.isOverridden)
            IconButton(
              tooltip: state == PublishState.added ? 'Delete' : 'Revert to bundled',
              icon: Icon(
                state == PublishState.added
                    ? Icons.delete_outline_rounded
                    : Icons.undo_rounded,
              ),
              onPressed: original == null ? null : () => _revert(original, state),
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
          if (!widget.isNew)
            Row(
              children: <Widget>[
                PublishBadge(state),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    state == PublishState.bundled
                        ? 'Showing the version shipped in the app. Saving creates '
                            'a server copy that replaces it everywhere.'
                        : state.revertConsequence,
                    style: context.text.labelSmall,
                  ),
                ),
              ],
            ),

          const AdminSection('Identity'),
          AdminField(
            label: 'Id',
            controller: _field('id'),
            enabled: widget.isNew,
            error: _issues.forField('id'),
            helper: widget.isNew
                ? 'Lowercase, digits and underscores. Permanent — bookmarks and '
                    'deep links are built on it.'
                : 'Ids cannot be changed. A new id is a new shloka, and every '
                    'bookmark pointing at the old one would resolve to nothing.',
          ),
          const SizedBox(height: AppSpacing.lg),
          _CategoryPicker(
            categories: categories,
            selected: _categoryId,
            error: _issues.forField('categoryId'),
            onChanged: (String id) => setState(() => _categoryId = id),
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Title',
            controller: _field('title'),
            error: _issues.forField('title'),
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Subtitle',
            controller: _field('subtitle'),
            hint: '40 verses · Tulsidas',
            error: _issues.forField('subtitle'),
            helper: 'The context line under the title on every card.',
          ),

          const AdminSection(
            'Scripture',
            subtitle: 'Shown here in the same faces the reader sees.',
          ),
          AdminField(
            label: 'Sanskrit',
            controller: _field('sanskrit'),
            maxLines: 6,
            error: _issues.forField('sanskrit'),
            textStyle: AppTypography.sanskrit(
              scale: 1,
              baseSize: 19,
              color: context.colors.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Transliteration',
            controller: _field('transliteration'),
            maxLines: 4,
            error: _issues.forField('transliteration'),
            helper: 'Optional IAST romanisation.',
            textStyle: AppTypography.transliteration(
              scale: 1,
              color: context.colors.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Hindi meaning',
            controller: _field('hindiMeaning'),
            maxLines: 5,
            error: _issues.forField('hindiMeaning'),
            textStyle: AppTypography.hindi(
              scale: 1,
              color: context.colors.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminField(
            label: 'Gujarati meaning',
            controller: _field('gujaratiMeaning'),
            maxLines: 5,
            error: _issues.forField('gujaratiMeaning'),
            textStyle: AppTypography.gujarati(
              scale: 1,
              color: context.colors.onSurface,
            ),
          ),

          const AdminSection('Placement'),
          AdminField(
            label: 'Order',
            controller: _field('order'),
            keyboardType: TextInputType.number,
            error: _issues.forField('order'),
            helper: 'Position within the category.',
          ),
          const SizedBox(height: AppSpacing.lg),
          AdminListField(
            label: 'Tags',
            controller: _field('tags'),
            error: _issues.forField('tags'),
            helper: 'Alternate names, searched alongside the title.',
          ),
          const SizedBox(height: AppSpacing.md),
          AdminToggle(
            label: 'Eligible for Today\'s Shloka',
            subtitle: 'Joins the daily rotation every reader sees.',
            value: _isDaily,
            onChanged: (bool v) => setState(() => _isDaily = v),
          ),
          AdminToggle(
            label: 'Featured',
            subtitle: 'Appears in the Home featured rail.',
            value: _isFeatured,
            onChanged: (bool v) => setState(() => _isFeatured = v),
          ),
          AdminToggle(
            label: 'Popular',
            subtitle: 'Appears in "Most Loved".',
            value: _isPopular,
            onChanged: (bool v) => setState(() => _isPopular = v),
          ),

          const AdminSection('Audio'),
          AdminField(
            label: 'Audio URL',
            controller: _field('audioUrl'),
            hint: 'https://…',
            error: _issues.forField('audioUrl'),
            helper: 'A Firebase Storage download URL. Leave empty until a '
                'recording exists — every play and download button checks this '
                'field before it offers itself, so an empty one shows nothing '
                'rather than a button that fails.',
          ),

          const SizedBox(height: AppSpacing.xxl),
          ValidationSummary(_issues),
          const SizedBox(height: AppSpacing.lg),
          FilledButton.icon(
            onPressed: save.isSaving ? null : () => _save(original),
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
          const SizedBox(height: AppSpacing.sm),
          Text(
            'This writes straight to the live library. Every reader sees it on '
            'their next refresh — at most ${AppConstants.cacheTtl.inHours} hours.',
            textAlign: TextAlign.center,
            style: context.text.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _CategoryPicker extends StatelessWidget {
  const _CategoryPicker({
    required this.categories,
    required this.selected,
    required this.onChanged,
    this.error,
  });

  final List<CategoryModel> categories;
  final String selected;
  final ValueChanged<String> onChanged;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'CATEGORY',
          style: context.text.labelSmall?.copyWith(
            letterSpacing: 1.0,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        DropdownButtonFormField<String>(
          initialValue: selected.isEmpty ? null : selected,
          isExpanded: true,
          decoration: InputDecoration(
            errorText: error,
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
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
          ),
          hint: const Text('Choose a category'),
          items: <DropdownMenuItem<String>>[
            for (final CategoryModel category in categories)
              DropdownMenuItem<String>(
                value: category.id,
                child: Text('${category.emoji}  ${category.title}'),
              ),
          ],
          onChanged: (String? id) {
            if (id != null) onChanged(id);
          },
        ),
      ],
    );
  }
}
