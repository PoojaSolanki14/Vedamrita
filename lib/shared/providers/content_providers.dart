import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/category_model.dart';
import '../models/content_model.dart';
import '../repositories/seed_data_source.dart';
import 'core_providers.dart';

/// Read-side providers for scripture.
///
/// All of these resolve from the repository's merged seed + cache view, so they
/// deliver data on the first frame even offline. `AsyncValue` still wraps them
/// because the very first read does touch the asset bundle.

/// Rebuilds every content provider when a background sync lands new data.
///
/// Without this, a user who opened the app offline would keep seeing the seed
/// corpus for the rest of the session even after connectivity returned.
final StreamProvider<void> contentChangesProvider = StreamProvider<void>((Ref ref) {
  return ref.watch(contentRepositoryProvider).onChanged;
});

/// Watches [contentChangesProvider] purely for its invalidation side effect.
void _bindToChanges(Ref ref) {
  ref.watch(contentChangesProvider);
}

// ---------------------------------------------------------------------------
// Categories
// ---------------------------------------------------------------------------

final FutureProvider<List<CategoryModel>> categoriesProvider =
    FutureProvider<List<CategoryModel>>((Ref ref) {
  _bindToChanges(ref);
  return ref.watch(contentRepositoryProvider).getCategories();
});

// Family providers deliberately use inferred types: Riverpod 3 renamed the
// family classes, and spelling one out here only risks it drifting from the
// package again.
final categoryProvider = FutureProvider.family<CategoryModel?, String>(
  (Ref ref, String id) {
    _bindToChanges(ref);
    return ref.watch(contentRepositoryProvider).getCategory(id);
  },
);

/// Categories flagged for the Home screen's featured rail.
final FutureProvider<List<CategoryModel>> featuredCategoriesProvider =
    FutureProvider<List<CategoryModel>>((Ref ref) async {
  final List<CategoryModel> all = await ref.watch(categoriesProvider.future);
  final List<CategoryModel> featured =
      all.where((CategoryModel c) => c.isFeatured).toList(growable: false);
  // Never return an empty rail — fall back to the first few categories so the
  // Home screen still has something to show if nothing is flagged.
  return featured.isNotEmpty ? featured : all.take(6).toList(growable: false);
});

// ---------------------------------------------------------------------------
// Content
// ---------------------------------------------------------------------------

/// All content in a category. Disposed when the category screen leaves the
/// stack, since holding every visited category's list is pointless when the
/// repository already caches the underlying corpus.
final contentByCategoryProvider = FutureProvider.family<List<ContentModel>, String>(
  (Ref ref, String categoryId) {
    _bindToChanges(ref);
    return ref.watch(contentRepositoryProvider).getContentByCategory(categoryId);
  },
  isAutoDispose: true,
);

final contentByIdProvider = FutureProvider.family<ContentModel?, String>(
  (Ref ref, String id) {
    _bindToChanges(ref);
    return ref.watch(contentRepositoryProvider).getContentById(id);
  },
  isAutoDispose: true,
);

final FutureProvider<ContentModel?> todaysShlokaProvider =
    FutureProvider<ContentModel?>((Ref ref) {
  _bindToChanges(ref);
  return ref.watch(contentRepositoryProvider).getTodaysShloka();
});

final FutureProvider<DailyQuote?> dailyQuoteProvider = FutureProvider<DailyQuote?>(
  (Ref ref) => ref.watch(contentRepositoryProvider).getDailyQuote(),
);

final FutureProvider<List<ContentModel>> popularContentProvider =
    FutureProvider<List<ContentModel>>((Ref ref) {
  _bindToChanges(ref);
  return ref.watch(contentRepositoryProvider).getPopular();
});

final FutureProvider<List<ContentModel>> featuredContentProvider =
    FutureProvider<List<ContentModel>>((Ref ref) {
  _bindToChanges(ref);
  return ref.watch(contentRepositoryProvider).getFeatured();
});

// NOTE: there is deliberately no `contentByIds` *family* provider here.
// A `List<String>` family argument would break Riverpod's caching — lists use
// identity equality, so every rebuild would allocate a new provider instance
// and leak one per frame. Favorites and Recently Viewed call
// `contentRepository.getContentByIds(...)` from inside their own provider,
// keyed on something that does compare by value.

/// Forces a sync. Wired to pull-to-refresh on Home and Library, so it takes a
/// [WidgetRef] rather than a provider-side [Ref].
Future<void> refreshContent(WidgetRef ref) async {
  await ref.read(contentRepositoryProvider).refresh();
  ref.invalidate(categoriesProvider);
  ref.invalidate(todaysShlokaProvider);
  ref.invalidate(popularContentProvider);
  ref.invalidate(featuredContentProvider);
}
