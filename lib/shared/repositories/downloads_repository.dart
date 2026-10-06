import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/constants/firestore_paths.dart';
import '../../core/helpers/logger.dart';
import '../../core/services/local_storage_service.dart';
import '../models/content_model.dart';
import '../models/download_model.dart';

/// Downloads recitation audio for offline listening.
///
/// ## Storage layout
///
/// Files live in `<app support>/audio/<contentId>.<ext>`. Application-support
/// rather than documents or cache, for two specific reasons:
///
/// * **Not cache** — the OS reclaims cache directories under storage pressure,
///   which would silently delete downloads the user explicitly asked to keep.
/// * **Not documents** — on iOS, documents is user-visible and iCloud-backed;
///   backing up re-downloadable audio wastes the user's iCloud quota.
///
/// Only the *file name* is persisted, never the absolute path: iOS rewrites
/// the application container path on reinstall and on some OS updates, so a
/// stored absolute path goes stale and every download appears to vanish.
class DownloadsRepository {
  DownloadsRepository({required this._storage, Dio? dio})
      : _dio = dio ?? Dio();

  final LocalStorageService _storage;
  final Dio _dio;

  /// Cancel handles for in-flight downloads, keyed by content id.
  final Map<String, CancelToken> _inFlight = <String, CancelToken>{};

  /// Emits on every change so the Downloads screen stays live during a
  /// multi-file category download.
  final StreamController<void> _changes = StreamController<void>.broadcast();
  Stream<void> get onChanged => _changes.stream;

  Directory? _audioDir;

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  /// Resolves (and creates) the audio directory.
  Future<Directory> _directory() async {
    final Directory? cached = _audioDir;
    if (cached != null) return cached;

    final Directory base = await getApplicationSupportDirectory();
    final Directory dir = Directory('${base.path}${Platform.pathSeparator}audio');
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return _audioDir = dir;
  }

  /// Absolute path for a record, recomputed from the current container.
  Future<String> pathFor(DownloadRecord record) async {
    final Directory dir = await _directory();
    return '${dir.path}${Platform.pathSeparator}${record.fileName}';
  }

  // ---------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------

  List<DownloadRecord> getAll() {
    final List<DownloadRecord> records = <DownloadRecord>[];

    for (final Map<String, dynamic> json in _storage.getAll(HiveBoxes.downloads)) {
      try {
        records.add(DownloadRecord.fromJson(json));
      } on Object catch (error) {
        Log.w('Skipping malformed download record: $error');
      }
    }

    records.sort((DownloadRecord a, DownloadRecord b) => b.createdAt.compareTo(a.createdAt));
    return records;
  }

  List<DownloadRecord> getCompleted() =>
      getAll().where((DownloadRecord r) => r.isComplete).toList(growable: false);

  DownloadRecord? getRecord(String contentId) {
    final Map<String, dynamic>? json = _storage.get(HiveBoxes.downloads, contentId);
    if (json == null) return null;
    try {
      return DownloadRecord.fromJson(json);
    } on Object {
      return null;
    }
  }

  bool isDownloaded(String contentId) => getRecord(contentId)?.isComplete ?? false;

  bool isDownloading(String contentId) => _inFlight.containsKey(contentId);

  Set<String> get downloadedIds =>
      getCompleted().map((DownloadRecord r) => r.contentId).toSet();

  /// Total bytes occupied by completed downloads.
  int get totalBytes {
    int total = 0;
    for (final DownloadRecord record in getCompleted()) {
      total += record.sizeBytes;
    }
    return total;
  }

  /// Local path for [contentId] if it is downloaded *and the file still
  /// exists*, otherwise null.
  ///
  /// The existence check matters: a user can clear app storage from Android
  /// settings, which deletes the files but leaves the Hive metadata intact.
  /// Trusting the record alone would hand the player a path to nothing.
  Future<String?> localPathFor(String contentId) async {
    final DownloadRecord? record = getRecord(contentId);
    if (record == null || !record.isComplete) return null;

    final String path = await pathFor(record);
    if (File(path).existsSync()) return path;

    // Self-heal: the file is gone, so the record is a lie. Drop it.
    await _storage.delete(HiveBoxes.downloads, contentId);
    _notify();
    return null;
  }

  // ---------------------------------------------------------------------
  // Downloading
  // ---------------------------------------------------------------------

  /// Downloads the audio for [content].
  ///
  /// Returns false when the shloka has no recording, is already downloaded, or
  /// the transfer fails. Never throws — download is a convenience, and a
  /// failure must not take a screen down.
  Future<bool> download(ContentModel content) async {
    if (kIsWeb) return false;

    final String? url = content.audioUrl;
    if (url == null || url.isEmpty) return false;
    if (isDownloaded(content.id) || isDownloading(content.id)) return false;

    final String fileName = '${content.id}${_extensionFor(url)}';
    final Directory dir = await _directory();
    final String target = '${dir.path}${Platform.pathSeparator}$fileName';

    // Download to a temporary name first, then rename on success. A partial
    // file left at the real name after a killed app would look complete and
    // play as silence or a truncated clip.
    final String temp = '$target.part';

    DownloadRecord record = DownloadRecord(
      contentId: content.id,
      categoryId: content.categoryId,
      title: content.title,
      subtitle: content.subtitle,
      fileName: fileName,
      status: DownloadStatus.downloading,
      createdAt: DateTime.now(),
    );

    await _put(record);

    final CancelToken token = CancelToken();
    _inFlight[content.id] = token;

    try {
      await _dio.download(
        url,
        temp,
        cancelToken: token,
        onReceiveProgress: (int received, int total) {
          record = record.copyWith(
            receivedBytes: received,
            sizeBytes: total > 0 ? total : record.sizeBytes,
          );
          // Deliberately not awaited: a Hive write per progress tick would
          // serialise the transfer behind disk I/O.
          unawaited(_put(record));
        },
      );

      final File partial = File(temp);
      if (!partial.existsSync()) {
        throw const FileSystemException('Downloaded file is missing');
      }

      // Replace any stale file at the target before renaming.
      final File destination = File(target);
      if (destination.existsSync()) await destination.delete();
      await partial.rename(target);

      final int size = destination.existsSync() ? destination.lengthSync() : record.sizeBytes;

      await _put(
        record.copyWith(
          status: DownloadStatus.complete,
          sizeBytes: size,
          receivedBytes: size,
          clearError: true,
        ),
      );

      Log.i('Downloaded ${content.id} (${formatBytes(size)})');
      return true;
    } on DioException catch (error) {
      await _cleanupPartial(temp);

      if (CancelToken.isCancel(error)) {
        // A cancelled download should leave no trace, not a failed row.
        await _storage.delete(HiveBoxes.downloads, content.id);
        _notify();
        return false;
      }

      await _put(
        record.copyWith(
          status: DownloadStatus.failed,
          error: _messageFor(error),
        ),
      );
      return false;
    } on Object catch (error, stack) {
      Log.e('Download failed for ${content.id}', error: error, stackTrace: stack);
      await _cleanupPartial(temp);
      await _put(
        record.copyWith(
          status: DownloadStatus.failed,
          error: 'Download failed. Please try again.',
        ),
      );
      return false;
    } finally {
      _inFlight.remove(content.id);
    }
  }

  /// Downloads every item in [items] that has audio, one at a time.
  ///
  /// Sequential rather than parallel on purpose: a category of forty
  /// recitations fired at once saturates a phone connection, makes every
  /// individual download slower, and produces a progress display nobody can
  /// read. [onProgress] reports completed-of-total.
  Future<int> downloadAll(
    List<ContentModel> items, {
    void Function(int completed, int total)? onProgress,
  }) async {
    final List<ContentModel> withAudio =
        items.where((ContentModel c) => c.hasAudio && !isDownloaded(c.id)).toList();

    int completed = 0;
    for (final ContentModel item in withAudio) {
      await download(item);
      completed++;
      onProgress?.call(completed, withAudio.length);
    }
    return completed;
  }

  void cancel(String contentId) {
    _inFlight[contentId]?.cancel('Cancelled by user');
    _inFlight.remove(contentId);
  }

  void cancelAll() {
    for (final CancelToken token in _inFlight.values) {
      token.cancel('Cancelled by user');
    }
    _inFlight.clear();
  }

  // ---------------------------------------------------------------------
  // Deleting
  // ---------------------------------------------------------------------

  Future<void> delete(String contentId) async {
    cancel(contentId);

    final DownloadRecord? record = getRecord(contentId);
    if (record != null) {
      final String path = await pathFor(record);
      final File file = File(path);
      if (file.existsSync()) {
        try {
          await file.delete();
        } on Object catch (error) {
          Log.w('Could not delete $path: $error');
        }
      }
    }

    await _storage.delete(HiveBoxes.downloads, contentId);
    _notify();
  }

  Future<void> deleteAll() async {
    cancelAll();

    final Directory dir = await _directory();
    if (dir.existsSync()) {
      try {
        await dir.delete(recursive: true);
        _audioDir = null;
      } on Object catch (error) {
        Log.w('Could not clear audio directory: $error');
      }
    }

    await _storage.clearBox(HiveBoxes.downloads);
    _notify();
  }

  /// Drops records whose files no longer exist.
  ///
  /// Run at startup, because "Clear storage" in Android settings and iOS
  /// offloading both delete the files without telling the app.
  Future<int> reconcile() async {
    if (kIsWeb) return 0;

    int removed = 0;
    for (final DownloadRecord record in getAll()) {
      // An in-flight download legitimately has no final file yet.
      if (record.isActive && isDownloading(record.contentId)) continue;

      final String path = await pathFor(record);
      if (!File(path).existsSync()) {
        await _storage.delete(HiveBoxes.downloads, record.contentId);
        removed++;
      }
    }

    if (removed > 0) {
      Log.i('Reconciled downloads: dropped $removed orphaned record(s)');
      _notify();
    }
    return removed;
  }

  // ---------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------

  Future<void> _put(DownloadRecord record) async {
    await _storage.put(HiveBoxes.downloads, record.contentId, record.toJson());
    _notify();
  }

  Future<void> _cleanupPartial(String path) async {
    try {
      final File file = File(path);
      if (file.existsSync()) await file.delete();
    } on Object {
      // Nothing useful to do — a stray .part file is harmless and will be
      // overwritten on the next attempt.
    }
  }

  /// File extension from the URL, defaulting to `.mp3`.
  ///
  /// Firebase Storage URLs carry a long query string, so the path has to be
  /// isolated before looking for a dot.
  String _extensionFor(String url) {
    try {
      final String path = Uri.parse(url).path;
      final int dot = path.lastIndexOf('.');
      if (dot == -1 || dot == path.length - 1) return '.mp3';

      final String ext = path.substring(dot).toLowerCase();
      const Set<String> known = <String>{'.mp3', '.m4a', '.aac', '.wav', '.ogg', '.opus'};
      return known.contains(ext) ? ext : '.mp3';
    } on Object {
      return '.mp3';
    }
  }

  String _messageFor(DioException error) => switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout =>
          'The download timed out. Check your connection and try again.',
        DioExceptionType.connectionError =>
          'No internet connection.',
        DioExceptionType.badResponse =>
          'This recitation is not available right now.',
        _ => 'Download failed. Please try again.',
      };

  Future<void> dispose() async {
    cancelAll();
    await _changes.close();
  }
}
