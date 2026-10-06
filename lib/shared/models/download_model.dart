import 'package:flutter/foundation.dart';

/// Lifecycle of one downloaded recitation.
enum DownloadStatus {
  /// Queued but not yet started.
  pending,
  downloading,

  /// On disk and playable offline.
  complete,
  failed,
}

/// A downloaded (or downloading) audio file.
///
/// Denormalises the title and category so the Downloads screen renders from a
/// single box read, and so an entry still displays if its content document has
/// been evicted from cache.
@immutable
class DownloadRecord {
  const DownloadRecord({
    required this.contentId,
    required this.categoryId,
    required this.title,
    required this.subtitle,
    required this.fileName,
    required this.status,
    required this.createdAt,
    this.sizeBytes = 0,
    this.receivedBytes = 0,
    this.error,
  });

  final String contentId;
  final String categoryId;
  final String title;
  final String subtitle;

  /// File name within the app's downloads directory.
  ///
  /// Deliberately *not* an absolute path: iOS changes the application
  /// container path on every reinstall and on some OS updates, so a stored
  /// absolute path goes stale and every download appears to vanish. The
  /// absolute path is recomputed at read time from the current directory.
  final String fileName;

  final DownloadStatus status;
  final DateTime createdAt;

  /// Total size in bytes, once the server reports Content-Length.
  final int sizeBytes;
  final int receivedBytes;

  final String? error;

  bool get isComplete => status == DownloadStatus.complete;
  bool get isActive =>
      status == DownloadStatus.pending || status == DownloadStatus.downloading;

  /// Download progress `0.0`–`1.0`. Returns 0 when the total is unknown, which
  /// the UI renders as an indeterminate bar rather than a wrong number.
  double get progress {
    if (sizeBytes <= 0) return 0;
    return (receivedBytes / sizeBytes).clamp(0.0, 1.0);
  }

  DownloadRecord copyWith({
    DownloadStatus? status,
    int? sizeBytes,
    int? receivedBytes,
    String? error,
    bool clearError = false,
  }) =>
      DownloadRecord(
        contentId: contentId,
        categoryId: categoryId,
        title: title,
        subtitle: subtitle,
        fileName: fileName,
        status: status ?? this.status,
        createdAt: createdAt,
        sizeBytes: sizeBytes ?? this.sizeBytes,
        receivedBytes: receivedBytes ?? this.receivedBytes,
        error: clearError ? null : (error ?? this.error),
      );

  factory DownloadRecord.fromJson(Map<String, dynamic> json) => DownloadRecord(
        contentId: json['contentId'] as String,
        categoryId: json['categoryId'] as String? ?? '',
        title: json['title'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        fileName: json['fileName'] as String? ?? '',
        status: DownloadStatus.values.firstWhere(
          (DownloadStatus s) => s.name == json['status'],
          orElse: () => DownloadStatus.failed,
        ),
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
        sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
        receivedBytes: (json['receivedBytes'] as num?)?.toInt() ?? 0,
        error: json['error'] as String?,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'contentId': contentId,
        'categoryId': categoryId,
        'title': title,
        'subtitle': subtitle,
        'fileName': fileName,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        'sizeBytes': sizeBytes,
        'receivedBytes': receivedBytes,
        'error': error,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DownloadRecord &&
          other.contentId == contentId &&
          other.status == status &&
          other.receivedBytes == receivedBytes &&
          other.sizeBytes == sizeBytes;

  @override
  int get hashCode => Object.hash(contentId, status, receivedBytes, sizeBytes);
}

/// Formats a byte count for display: `4.2 MB`, `812 KB`.
String formatBytes(int bytes) {
  if (bytes <= 0) return '0 KB';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
