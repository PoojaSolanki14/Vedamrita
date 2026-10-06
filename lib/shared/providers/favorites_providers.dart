import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/bookmark_model.dart';
import '../models/content_model.dart';
import '../models/reading_history_model.dart';
import '../models/user_model.dart';
import '../repositories/favorites_repository.dart';
import '../repositories/history_repository.dart';
import 'auth_providers.dart';
import 'core_providers.dart';

// ---------------------------------------------------------------------------
// Favourites
// ---------------------------------------------------------------------------

/// The favourites list, kept live by watching the Hive box.
///
/// `Stream.multi`-style seeding: the current value is emitted immediately and
/// then again on every box change, so the UI never shows an empty list for a
/// frame before the first event arrives.
final StreamProvider<List<Bookmark>> favoritesProvider =
    StreamProvider<List<Bookmark>>((Ref ref) {
  final FavoritesRepository repository = ref.watch(favoritesRepositoryProvider);

  return repository.watch().map((_) => repository.getAll()).transform(
        _StartWith<List<Bookmark>>(repository.getAll()),
      );
});

/// The set of favourited ids — what heart icons watch.
///
/// A `Set` rather than the list because it compares by value in Riverpod 3's
/// `==` update filter, so adding a favourite rebuilds only the hearts, not
/// every row in the app.
final Provider<Set<String>> favoriteIdsProvider = Provider<Set<String>>((Ref ref) {
  return ref.watch(favoritesProvider).maybeWhen(
        data: (List<Bookmark> bookmarks) =>
            bookmarks.map((Bookmark b) => b.contentId).toSet(),
        orElse: () => ref.watch(favoritesRepositoryProvider).favoriteIds,
      );
});

/// Whether one specific shloka is favourited.
final isFavoriteProvider = Provider.family<bool, String>(
  (Ref ref, String contentId) => ref.watch(favoriteIdsProvider).contains(contentId),
);

final Provider<int> favoriteCountProvider =
    Provider<int>((Ref ref) => ref.watch(favoriteIdsProvider).length);

/// Full content for every favourite, in favourite order.
final FutureProvider<List<ContentModel>> favoriteContentProvider =
    FutureProvider<List<ContentModel>>((Ref ref) async {
  final List<Bookmark> bookmarks = await ref.watch(favoritesProvider.future);
  return ref
      .watch(contentRepositoryProvider)
      .getContentByIds(bookmarks.map((Bookmark b) => b.contentId).toList(growable: false));
});

/// Write-side actions for favourites.
class FavoritesController {
  const FavoritesController(this._ref);

  final Ref _ref;

  FavoritesRepository get _repository => _ref.read(favoritesRepositoryProvider);
  AppUser get _user => _ref.read(currentUserProvider);

  /// Toggles and returns the new state, so the caller can drive the heart
  /// animation and the confirmation snack bar from one call.
  Future<bool> toggle(ContentModel content) =>
      _repository.toggle(content, user: _user);

  Future<void> remove(String contentId) => _repository.remove(contentId, user: _user);

  Future<void> clearAll() => _repository.clearAll(user: _user);
}

final Provider<FavoritesController> favoritesControllerProvider =
    Provider<FavoritesController>(FavoritesController.new);

// ---------------------------------------------------------------------------
// Reading history
// ---------------------------------------------------------------------------

final StreamProvider<List<ReadingHistoryEntry>> historyProvider =
    StreamProvider<List<ReadingHistoryEntry>>((Ref ref) {
  final HistoryRepository repository = ref.watch(historyRepositoryProvider);

  return repository.watch().map((_) => repository.getAll()).transform(
        _StartWith<List<ReadingHistoryEntry>>(repository.getAll()),
      );
});

/// Most recently opened shlokas — the Home screen's "Recently Viewed" rail.
final Provider<List<ReadingHistoryEntry>> recentlyViewedProvider =
    Provider<List<ReadingHistoryEntry>>((Ref ref) {
  return ref.watch(historyProvider).maybeWhen(
        data: (List<ReadingHistoryEntry> entries) =>
            entries.take(10).toList(growable: false),
        orElse: () => ref.watch(historyRepositoryProvider).getRecent(limit: 10),
      );
});

/// The unfinished shloka to resume, or null when there is nothing to continue.
final Provider<ReadingHistoryEntry?> continueReadingProvider =
    Provider<ReadingHistoryEntry?>((Ref ref) {
  // Depend on the stream so this recomputes as history changes.
  ref.watch(historyProvider);
  return ref.watch(historyRepositoryProvider).getContinueReading();
});

/// Aggregate statistics for the profile screen.
class ReadingStats {
  const ReadingStats({
    required this.favoriteCount,
    required this.itemsRead,
    required this.totalSeconds,
    required this.activeDays,
  });

  final int favoriteCount;
  final int itemsRead;
  final int totalSeconds;
  final int activeDays;
}

final Provider<ReadingStats> readingStatsProvider = Provider<ReadingStats>((Ref ref) {
  ref.watch(historyProvider);
  final HistoryRepository history = ref.watch(historyRepositoryProvider);

  return ReadingStats(
    favoriteCount: ref.watch(favoriteCountProvider),
    itemsRead: history.itemsReadCount,
    totalSeconds: history.totalReadingSeconds,
    activeDays: history.activeDayCount,
  );
});

class HistoryController {
  const HistoryController(this._ref);

  final Ref _ref;

  HistoryRepository get _repository => _ref.read(historyRepositoryProvider);
  AppUser get _user => _ref.read(currentUserProvider);

  Future<void> recordOpen(ContentModel content) =>
      _repository.recordOpen(content, user: _user);

  Future<void> recordProgress(
    String contentId, {
    required double progress,
    required int secondsSpent,
  }) =>
      _repository.recordProgress(
        contentId,
        progress: progress,
        secondsSpent: secondsSpent,
        user: _user,
      );

  Future<void> clearAll() => _repository.clearAll(user: _user);
}

final Provider<HistoryController> historyControllerProvider =
    Provider<HistoryController>(HistoryController.new);

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// Prepends a synchronous initial value to a stream.
///
/// Hive's `watch()` only emits on *change*, so without this the favourites and
/// history providers would sit in `AsyncLoading` until the user's first edit —
/// showing an empty-state screen to someone who has fifty bookmarks.
class _StartWith<T> extends StreamTransformerBase<T, T> {
  const _StartWith(this.initial);

  final T initial;

  @override
  Stream<T> bind(Stream<T> stream) {
    late StreamController<T> controller;
    StreamSubscription<T>? subscription;

    controller = StreamController<T>(
      onListen: () {
        controller.add(initial);
        subscription = stream.listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
      },
      onPause: () => subscription?.pause(),
      onResume: () => subscription?.resume(),
      onCancel: () => subscription?.cancel(),
    );

    return controller.stream;
  }
}
