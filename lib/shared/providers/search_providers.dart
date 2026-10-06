import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/firebase_service.dart';
import '../models/category_model.dart';
import '../models/content_model.dart';
import '../models/festival_model.dart';
import '../models/scripture_model.dart';
import '../models/search_filters.dart';
import '../repositories/settings_repository.dart';
import 'core_providers.dart';
import 'downloads_providers.dart';
import 'favorites_providers.dart';

/// One search execution's results.
class SearchResults {
  const SearchResults({
    this.query = '',
    this.content = const <ContentModel>[],
    this.categories = const <CategoryModel>[],
    this.festivals = const <FestivalModel>[],
    this.works = const <ScriptureWork>[],
    this.chapters = const <ChapterSummary>[],
    this.filteredOut = 0,
  });

  final String query;
  final List<ContentModel> content;
  final List<CategoryModel> categories;
  final List<FestivalModel> festivals;

  /// Complete texts, and chapters within them, matching the query.
  ///
  /// Matched against the *index* only — titles, summaries, verse counts. The
  /// verses themselves are not searched globally, because doing so would mean
  /// parsing the whole corpus on a keystroke, which is exactly the cost the
  /// scripture library's lazy loading exists to avoid. A reader who wants to
  /// search inside a text does it from that text's own screen.
  final List<ScriptureWork> works;
  final List<ChapterSummary> chapters;

  /// How many matches the active filters removed.
  ///
  /// Surfaced in the UI so "no results" can distinguish "nothing matches your
  /// words" from "your filters hid everything" — two very different problems
  /// with two very different fixes.
  final int filteredOut;

  bool get isEmpty =>
      content.isEmpty &&
      categories.isEmpty &&
      festivals.isEmpty &&
      works.isEmpty &&
      chapters.isEmpty;

  bool get hasQuery => query.trim().isNotEmpty;

  int get totalCount =>
      content.length + categories.length + festivals.length + works.length + chapters.length;
}

/// The live search query.
class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String value) => state = value;
  void clear() => state = '';
}

final NotifierProvider<SearchQueryNotifier, String> searchQueryProvider =
    NotifierProvider<SearchQueryNotifier, String>(SearchQueryNotifier.new);

/// Active refinements.
class SearchFiltersNotifier extends Notifier<SearchFilters> {
  @override
  SearchFilters build() => SearchFilters.none;

  void setCategory(String? categoryId) => state = categoryId == null
      ? state.copyWith(clearCategory: true)
      : state.copyWith(categoryId: categoryId);

  void toggleFavoritesOnly() =>
      state = state.copyWith(favoritesOnly: !state.favoritesOnly);

  void toggleWithAudioOnly() =>
      state = state.copyWith(withAudioOnly: !state.withAudioOnly);

  void toggleDownloadedOnly() =>
      state = state.copyWith(downloadedOnly: !state.downloadedOnly);

  void setSort(SearchSort sort) => state = state.copyWith(sort: sort);

  void clear() => state = SearchFilters.none;
}

final NotifierProvider<SearchFiltersNotifier, SearchFilters> searchFiltersProvider =
    NotifierProvider<SearchFiltersNotifier, SearchFilters>(SearchFiltersNotifier.new);

/// Results for the current query and filters.
///
/// Auto-disposing: search results are transient by definition, and holding them
/// keeps the whole matched corpus alive after the user leaves the tab.
final FutureProvider<SearchResults> searchResultsProvider = FutureProvider<SearchResults>(
  (Ref ref) async {
    final String query = ref.watch(searchQueryProvider);
    final SearchFilters filters = ref.watch(searchFiltersProvider);

    if (query.trim().isEmpty) return const SearchResults();

    final repository = ref.watch(contentRepositoryProvider);

    // Search first, filter second. Doing it the other way round would make the
    // relevance ranking meaningless, because it is computed against the query.
    final List<ContentModel> matches = await repository.search(query, limit: 200);

    final Set<String> favorites = ref.watch(favoriteIdsProvider);
    final Set<String> downloaded = ref.watch(downloadedIdsProvider);

    final List<ContentModel> filtered = matches.where((ContentModel item) {
      if (filters.categoryId != null && item.categoryId != filters.categoryId) {
        return false;
      }
      if (filters.favoritesOnly && !favorites.contains(item.id)) return false;
      if (filters.withAudioOnly && !item.hasAudio) return false;
      if (filters.downloadedOnly && !downloaded.contains(item.id)) return false;
      return true;
    }).toList();

    _applySort(filtered, filters.sort);

    // Category and festival results are suppressed once a filter is on. Those
    // filters narrow *shlokas* — "favourites only", "has audio" — and a
    // festival card cannot honour any of them, so leaving them in would show
    // results that visibly ignore the refinement the user just applied.
    final List<CategoryModel> categories = filters.isActive
        ? const <CategoryModel>[]
        : await repository.searchCategories(query);

    final List<FestivalModel> festivals = filters.isActive
        ? const <FestivalModel>[]
        : await repository.searchFestivals(query);

    // Suppressed under an active filter for the same reason as categories and
    // festivals: "favourites only" and "has audio" are properties of a shloka,
    // and a whole text cannot honour either.
    final ({List<ScriptureWork> works, List<ChapterSummary> chapters}) scripture =
        filters.isActive
            ? (works: const <ScriptureWork>[], chapters: const <ChapterSummary>[])
            : await ref.watch(scriptureRepositoryProvider).searchIndex(query);

    // Only record a term that actually found something. A history full of
    // typos and half-typed words is worse than no history.
    if (filtered.isNotEmpty ||
        categories.isNotEmpty ||
        festivals.isNotEmpty ||
        scripture.works.isNotEmpty ||
        scripture.chapters.isNotEmpty) {
      await ref.read(settingsRepositoryProvider).addSearchTerm(query.trim());
      await ref.read(firebaseServiceProvider).logEvent(
        AnalyticsEvents.search,
        parameters: <String, Object>{
          'query_length': query.trim().length,
          'filters_active': filters.activeCount,
        },
      );
      ref.invalidate(searchHistoryProvider);
    }

    return SearchResults(
      query: query,
      content: filtered.length <= 60 ? filtered : filtered.sublist(0, 60),
      categories: categories,
      festivals: festivals,
      works: scripture.works,
      chapters: scripture.chapters,
      filteredOut: matches.length - filtered.length,
    );
  },
  isAutoDispose: true,
);

/// Sorts in place. Relevance is the repository's existing order, so it is a
/// deliberate no-op rather than a re-sort that would destroy the ranking.
void _applySort(List<ContentModel> items, SearchSort sort) {
  switch (sort) {
    case SearchSort.relevance:
      break;
    case SearchSort.title:
      items.sort((ContentModel a, ContentModel b) =>
          a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    case SearchSort.category:
      items.sort((ContentModel a, ContentModel b) {
        final int byCategory = a.categoryId.compareTo(b.categoryId);
        return byCategory != 0 ? byCategory : a.order.compareTo(b.order);
      });
  }
}

/// Recent search terms, shown when the field is empty.
final Provider<List<String>> searchHistoryProvider = Provider<List<String>>(
  (Ref ref) => ref.watch(settingsRepositoryProvider).searchHistory,
);

/// Suggested searches offered on the empty search screen.
///
/// Drawn from featured content and category names rather than hard-coded, so
/// they stay correct as the library grows.
final FutureProvider<List<String>> searchSuggestionsProvider =
    FutureProvider<List<String>>((Ref ref) async {
  final repository = ref.watch(contentRepositoryProvider);

  final List<ContentModel> featured = await repository.getFeatured();
  final List<CategoryModel> categories = await repository.getCategories();

  return <String>[
    ...featured.take(5).map((ContentModel c) => c.title),
    ...categories
        .where((CategoryModel c) => c.isFeatured)
        .take(4)
        .map((CategoryModel c) => c.title),
  ];
});

class SearchController {
  const SearchController(this._ref);

  final Ref _ref;

  SettingsRepository get _settings => _ref.read(settingsRepositoryProvider);

  void search(String query) => _ref.read(searchQueryProvider.notifier).set(query);

  void clear() {
    _ref.read(searchQueryProvider.notifier).clear();
    _ref.read(searchFiltersProvider.notifier).clear();
  }

  Future<void> removeHistoryTerm(String term) async {
    await _settings.removeSearchTerm(term);
    _ref.invalidate(searchHistoryProvider);
  }

  Future<void> clearHistory() async {
    await _settings.clearSearchHistory();
    _ref.invalidate(searchHistoryProvider);
  }
}

final Provider<SearchController> searchControllerProvider =
    Provider<SearchController>(SearchController.new);
