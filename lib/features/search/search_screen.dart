import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_router.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/content_tile.dart';
import '../../shared/models/category_model.dart';
import '../../shared/models/content_model.dart';
import '../../shared/models/festival_model.dart';
import '../../shared/models/scripture_model.dart';
import '../../shared/providers/festival_providers.dart';
import '../../shared/providers/search_providers.dart';
import '../../shared/utils/debouncer.dart';
import '../festivals/festival_widgets.dart';
import '../scripture/scripture_widgets.dart';
import '../shell/app_shell.dart';
import 'search_filters_sheet.dart';

/// Search.
///
/// Instant and entirely local: the whole corpus is already in memory, so a
/// query resolves in microseconds and works offline. The debounce exists to
/// avoid rebuilding the result list on every keystroke, not to save a network
/// round-trip — there is none.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final Debouncer _debouncer = Debouncer(duration: AppConstants.searchDebounce);

  @override
  void initState() {
    super.initState();
    // Restore the field from provider state so returning to the tab does not
    // wipe a query the user is mid-way through.
    _controller.text = ref.read(searchQueryProvider);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _debouncer.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() {}); // Refresh the clear button's visibility.
    _debouncer.run(() {
      if (!mounted) return;
      ref.read(searchControllerProvider).search(value);
    });
  }

  void _submit(String value) {
    _debouncer.cancel();
    ref.read(searchControllerProvider).search(value);
  }

  void _applyTerm(String term) {
    _controller.text = term;
    _controller.selection = TextSelection.collapsed(offset: term.length);
    _submit(term);
    _focusNode.unfocus();
  }

  void _clear() {
    _controller.clear();
    _debouncer.cancel();
    ref.read(searchControllerProvider).clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final String query = ref.watch(searchQueryProvider);
    final AsyncValue<SearchResults> results = ref.watch(searchResultsProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageH,
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.md,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      onChanged: _onChanged,
                      onSubmitted: _submit,
                      textInputAction: TextInputAction.search,
                      autocorrect: false,
                      style: context.text.bodyLarge,
                      decoration: InputDecoration(
                        hintText: 'Search mantras, deities, keywords…',
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: context.colors.onSurfaceVariant,
                        ),
                        suffixIcon: _controller.text.isEmpty
                            ? null
                            : IconButton(
                                onPressed: _clear,
                                tooltip: 'Clear',
                                icon: const Icon(Icons.close_rounded, size: 19),
                              ),
                      ),
                    ),
                  ),
                  const SearchFilterButton(),
                ],
              ),
            ),

            Expanded(
              child: query.trim().isEmpty
                  ? _SearchIdleView(onTapTerm: _applyTerm)
                  : results.when(
                      loading: () => const ContentListSkeleton(count: 5),
                      error: (Object error, _) => const ErrorState(
                        message: 'Search could not be completed.',
                      ),
                      data: (SearchResults value) => value.isEmpty
                          // "Nothing matched your words" and "your filters hid
                          // everything" are different problems with different
                          // fixes, so they get different messages and actions.
                          ? value.filteredOut > 0
                              ? EmptyState(
                                  emoji: '🫙',
                                  title: 'Hidden by your filters',
                                  message:
                                      '${value.filteredOut} '
                                      '${value.filteredOut == 1 ? 'result matches' : 'results match'} '
                                      '"${value.query}", but your active filters exclude '
                                      '${value.filteredOut == 1 ? 'it' : 'them all'}.',
                                  actionLabel: 'Clear filters',
                                  onAction: () =>
                                      ref.read(searchFiltersProvider.notifier).clear(),
                                )
                              : EmptyState(
                                  emoji: '🔍',
                                  title: 'No results for "${value.query}"',
                                  message:
                                      'Try a deity name like "Hanuman", a title like '
                                      '"Chalisa", or a word from the verse itself.',
                                )
                          : _SearchResultsView(results: value),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown while the field is empty: history first, then suggestions.
class _SearchIdleView extends ConsumerWidget {
  const _SearchIdleView({required this.onTapTerm});

  final void Function(String term) onTapTerm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<String> history = ref.watch(searchHistoryProvider);
    final AsyncValue<List<String>> suggestions = ref.watch(searchSuggestionsProvider);

    return ListView(
      padding: EdgeInsets.only(bottom: shellScrollPadding(context).bottom),
      physics: const BouncingScrollPhysics(),
      children: <Widget>[
        if (history.isNotEmpty) ...<Widget>[
          SectionHeader(
            title: 'Recent',
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageH,
              AppSpacing.md,
              AppSpacing.pageH,
              AppSpacing.sm,
            ),
            actionLabel: 'Clear',
            onAction: () => ref.read(searchControllerProvider).clearHistory(),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                for (final String term in history)
                  AppChip(
                    label: term,
                    selected: false,
                    icon: Icons.history_rounded,
                    onTap: () => onTapTerm(term),
                  ),
              ],
            ),
          ),
        ],

        suggestions.maybeWhen(
          orElse: () => const SizedBox.shrink(),
          data: (List<String> list) {
            if (list.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SectionHeader(
                  title: 'Try searching for',
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.pageH,
                    AppSpacing.xxl,
                    AppSpacing.pageH,
                    AppSpacing.sm,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: <Widget>[
                      for (final String term in list)
                        AppChip(
                          label: term,
                          selected: false,
                          icon: Icons.auto_awesome_rounded,
                          onTap: () => onTapTerm(term),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _SearchResultsView extends ConsumerWidget {
  const _SearchResultsView({required this.results});

  final SearchResults results;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);

    return ListView(
      padding: EdgeInsets.only(bottom: shellScrollPadding(context).bottom),
      physics: const BouncingScrollPhysics(),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageH,
            AppSpacing.xs,
            AppSpacing.pageH,
            AppSpacing.md,
          ),
          child: Text(
            '${results.totalCount} '
            '${results.totalCount == 1 ? 'result' : 'results'} for "${results.query}"',
            style: context.text.labelMedium,
          ),
        ),

        if (results.categories.isNotEmpty) ...<Widget>[
          const _ResultsLabel('Categories'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
            child: Column(
              children: <Widget>[
                for (final CategoryModel category in results.categories) ...<Widget>[
                  AppCard(
                    onTap: () => context.openCategory(category.id),
                    padding: const EdgeInsets.all(AppSpacing.md + 2),
                    child: Row(
                      children: <Widget>[
                        DeityAvatar(
                          categoryId: category.id,
                          emoji: category.emoji,
                          size: 44,
                        ),
                        const SizedBox(width: AppSpacing.md + 2),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(category.title, style: context.text.titleMedium),
                              Text(
                                category.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        CountBadge(label: '${category.contentCount}'),
                        const SizedBox(width: AppSpacing.sm),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: context.colors.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ],
            ),
          ),
        ],

        // Above the shlokas on purpose: someone typing "diwali" wants the
        // festival, and the verses that belong to it are one tap inside it.
        if (results.festivals.isNotEmpty) ...<Widget>[
          const _ResultsLabel('Festivals'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
            child: Column(
              children: <Widget>[
                for (final FestivalModel festival in results.festivals) ...<Widget>[
                  FestivalCard(
                    festival: festival,
                    occurrence: festival.nextOccurrence(today),
                    today: today,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ],
            ),
          ),
        ],

        // Whole texts rank above individual shlokas: someone typing "gita" or
        // "upanishad" is asking for the book, and every verse in it is two taps
        // inside. Chapters follow their works for the same reason.
        if (results.works.isNotEmpty) ...<Widget>[
          const _ResultsLabel('Complete Texts'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
            child: Column(
              children: <Widget>[
                for (final ScriptureWork work in results.works) ...<Widget>[
                  WorkCard(
                    work: work,
                    onTap: () => context.push(AppRoutes.work(work.id)),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ],
            ),
          ),
        ],

        if (results.chapters.isNotEmpty) ...<Widget>[
          const _ResultsLabel('Chapters'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
            child: Column(
              children: <Widget>[
                for (final ChapterSummary chapter in results.chapters) ...<Widget>[
                  AppCard(
                    onTap: () => context.push(
                      AppRoutes.chapter(chapter.workId, chapter.number),
                    ),
                    padding: const EdgeInsets.all(AppSpacing.md + 2),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                chapter.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.titleMedium,
                              ),
                              Text(
                                chapter.sanskritTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        CountBadge(label: '${chapter.verseCount}'),
                        const SizedBox(width: AppSpacing.sm),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: context.colors.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ],
            ),
          ),
        ],

        if (results.content.isNotEmpty) ...<Widget>[
          const _ResultsLabel('Shlokas & Mantras'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
            child: Column(
              children: <Widget>[
                for (final ContentModel content in results.content) ...<Widget>[
                  ContentTile(
                    content: content,
                    onTap: () => context.openShloka(content.id),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ResultsLabel extends StatelessWidget {
  const _ResultsLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.md,
          AppSpacing.pageH,
          AppSpacing.sm,
        ),
        child: Text(
          text.toUpperCase(),
          style: AppTypography.ui(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: AppColors.saffronDeep,
            letterSpacing: 1.1,
          ),
        ),
      );
}
