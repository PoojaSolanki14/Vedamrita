import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/content_model.dart';
import '../models/download_model.dart';
import '../repositories/downloads_repository.dart';
import 'core_providers.dart';

final Provider<DownloadsRepository> downloadsRepositoryProvider =
    Provider<DownloadsRepository>((Ref ref) {
  final DownloadsRepository repository =
      DownloadsRepository(storage: ref.watch(localStorageProvider));
  ref.onDispose(repository.dispose);
  return repository;
});

/// Live download list, seeded with the current value so the Downloads screen
/// never flashes empty before the first change event.
final StreamProvider<List<DownloadRecord>> downloadsProvider =
    StreamProvider<List<DownloadRecord>>((Ref ref) {
  final DownloadsRepository repository = ref.watch(downloadsRepositoryProvider);

  late final StreamController<List<DownloadRecord>> controller;
  StreamSubscription<void>? subscription;

  controller = StreamController<List<DownloadRecord>>(
    onListen: () {
      controller.add(repository.getAll());
      subscription = repository.onChanged.listen(
        (_) => controller.add(repository.getAll()),
        onError: controller.addError,
      );
    },
    onCancel: () => subscription?.cancel(),
  );

  ref.onDispose(controller.close);
  return controller.stream;
});

/// Ids with a completed download — what the download buttons watch.
///
/// A `Set` compares by value under Riverpod 3's `==` update filter, so
/// finishing one download rebuilds only the affected buttons.
final Provider<Set<String>> downloadedIdsProvider = Provider<Set<String>>((Ref ref) {
  return ref.watch(downloadsProvider).maybeWhen(
        data: (List<DownloadRecord> records) => records
            .where((DownloadRecord r) => r.isComplete)
            .map((DownloadRecord r) => r.contentId)
            .toSet(),
        orElse: () => ref.watch(downloadsRepositoryProvider).downloadedIds,
      );
});

/// The record for one shloka, or null. Drives per-item download state.
final downloadRecordProvider = Provider.family<DownloadRecord?, String>(
  (Ref ref, String contentId) {
    final AsyncValue<List<DownloadRecord>> records = ref.watch(downloadsProvider);
    return records.maybeWhen(
      data: (List<DownloadRecord> list) {
        for (final DownloadRecord record in list) {
          if (record.contentId == contentId) return record;
        }
        return null;
      },
      orElse: () => ref.watch(downloadsRepositoryProvider).getRecord(contentId),
    );
  },
);

/// Total bytes used by completed downloads.
final Provider<int> downloadStorageBytesProvider = Provider<int>((Ref ref) {
  ref.watch(downloadsProvider);
  return ref.watch(downloadsRepositoryProvider).totalBytes;
});

final Provider<int> downloadCountProvider =
    Provider<int>((Ref ref) => ref.watch(downloadedIdsProvider).length);

/// Progress of a bulk category download, or null when none is running.
class BulkDownloadProgress {
  const BulkDownloadProgress({
    required this.categoryId,
    required this.completed,
    required this.total,
  });

  final String categoryId;
  final int completed;
  final int total;

  double get fraction => total == 0 ? 0 : completed / total;
  bool get isDone => completed >= total;
}

class BulkDownloadNotifier extends Notifier<BulkDownloadProgress?> {
  @override
  BulkDownloadProgress? build() => null;

  /// Downloads every item in [items] that has audio.
  ///
  /// Returns the number downloaded. Zero can mean "nothing had audio", which
  /// the caller must distinguish from failure — in Phase 1 content that is the
  /// common case.
  Future<int> downloadCategory(String categoryId, List<ContentModel> items) async {
    final List<ContentModel> withAudio =
        items.where((ContentModel c) => c.hasAudio).toList(growable: false);

    if (withAudio.isEmpty) return 0;

    state = BulkDownloadProgress(
      categoryId: categoryId,
      completed: 0,
      total: withAudio.length,
    );

    final int downloaded = await ref.read(downloadsRepositoryProvider).downloadAll(
          withAudio,
          onProgress: (int completed, int total) {
            state = BulkDownloadProgress(
              categoryId: categoryId,
              completed: completed,
              total: total,
            );
          },
        );

    state = null;
    return downloaded;
  }

  void cancel() {
    ref.read(downloadsRepositoryProvider).cancelAll();
    state = null;
  }
}

final NotifierProvider<BulkDownloadNotifier, BulkDownloadProgress?> bulkDownloadProvider =
    NotifierProvider<BulkDownloadNotifier, BulkDownloadProgress?>(BulkDownloadNotifier.new);

/// Write-side actions for downloads.
class DownloadsController {
  const DownloadsController(this._ref);

  final Ref _ref;

  DownloadsRepository get _repository => _ref.read(downloadsRepositoryProvider);

  Future<bool> download(ContentModel content) => _repository.download(content);

  Future<void> delete(String contentId) => _repository.delete(contentId);

  Future<void> deleteAll() => _repository.deleteAll();

  void cancel(String contentId) => _repository.cancel(contentId);

  /// Toggles: downloads if absent, deletes if present.
  Future<bool> toggle(ContentModel content) async {
    if (_repository.isDownloaded(content.id)) {
      await _repository.delete(content.id);
      return false;
    }
    return _repository.download(content);
  }
}

final Provider<DownloadsController> downloadsControllerProvider =
    Provider<DownloadsController>(DownloadsController.new);
