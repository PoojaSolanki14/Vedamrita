import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/collection_model.dart';
import '../models/content_model.dart';
import '../models/reading_history_model.dart';
import 'core_providers.dart';
import 'favorites_providers.dart';

final FutureProvider<List<CollectionModel>> collectionsProvider =
    FutureProvider<List<CollectionModel>>(
  (Ref ref) => ref.watch(contentRepositoryProvider).getCollections(),
);

final FutureProvider<List<CollectionModel>> featuredCollectionsProvider =
    FutureProvider<List<CollectionModel>>((Ref ref) async {
  final List<CollectionModel> all = await ref.watch(collectionsProvider.future);
  final List<CollectionModel> featured =
      all.where((CollectionModel c) => c.isFeatured).toList(growable: false);
  // Never return an empty rail — fall back to the first few so the Home screen
  // still has something to show if nothing is flagged.
  return featured.isNotEmpty ? featured : all.take(4).toList(growable: false);
});

final collectionProvider = FutureProvider.family<CollectionModel?, String>(
  (Ref ref, String id) => ref.watch(contentRepositoryProvider).getCollection(id),
  isAutoDispose: true,
);

final collectionContentProvider = FutureProvider.family<List<ContentModel>, String>(
  (Ref ref, String id) =>
      ref.watch(contentRepositoryProvider).getCollectionContent(id),
  isAutoDispose: true,
);

/// "Trending" — what *this reader* has been returning to lately.
///
/// A deliberate reinterpretation. Real trending needs server-side aggregation
/// across users, which Phase 3 has no backend for. Rather than fake it with a
/// hardcoded list labelled "Trending" — which would be a straightforward lie to
/// the user — this surfaces the shlokas they have personally opened most in the
/// last month. It is honest, it is genuinely useful, and it needs no server.
///
/// The label in the UI says "You keep coming back to", not "Trending".
final FutureProvider<List<ContentModel>> frequentlyReadProvider =
    FutureProvider<List<ContentModel>>((Ref ref) async {
  ref.watch(historyProvider);

  final DateTime cutoff = DateTime.now().subtract(const Duration(days: 30));

  final List<ReadingHistoryEntry> recent = ref
      .watch(historyRepositoryProvider)
      .getAll()
      .where((ReadingHistoryEntry e) =>
          e.openCount > 1 && e.lastReadAt.isAfter(cutoff))
      .toList()
    ..sort((ReadingHistoryEntry a, ReadingHistoryEntry b) {
      final int byOpens = b.openCount.compareTo(a.openCount);
      return byOpens != 0 ? byOpens : b.lastReadAt.compareTo(a.lastReadAt);
    });

  if (recent.isEmpty) return const <ContentModel>[];

  return ref.watch(contentRepositoryProvider).getContentByIds(
        recent.take(6).map((ReadingHistoryEntry e) => e.contentId).toList(growable: false),
      );
});
