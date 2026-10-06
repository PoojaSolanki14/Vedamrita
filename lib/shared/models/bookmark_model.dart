import 'package:flutter/foundation.dart';

/// A favourited shloka.
///
/// Stored locally in Hive keyed by [contentId] and mirrored to
/// `users/{uid}/bookmarks/{contentId}` when signed in.
///
/// The record denormalises [title], [subtitle] and [categoryId] so the
/// Favorites screen renders instantly from one box read, without having to
/// join against the content cache — and so a favourite still displays even if
/// its content document has been evicted from cache.
@immutable
class Bookmark {
  const Bookmark({
    required this.contentId,
    required this.categoryId,
    required this.title,
    required this.subtitle,
    required this.createdAt,
    this.pendingSync = false,
    this.deleted = false,
  });

  final String contentId;
  final String categoryId;
  final String title;
  final String subtitle;
  final DateTime createdAt;

  /// True when the local record has not yet reached Firestore.
  ///
  /// Favouriting offline must feel instant, so the write goes to Hive first
  /// and this flag marks it for the next sync pass.
  final bool pendingSync;

  /// Tombstone. An un-favourite made offline cannot simply delete the row —
  /// the next sync would see "absent locally, present remotely" and resurrect
  /// it. The row is kept, flagged deleted, and removed after the delete lands.
  final bool deleted;

  Bookmark copyWith({bool? pendingSync, bool? deleted}) => Bookmark(
        contentId: contentId,
        categoryId: categoryId,
        title: title,
        subtitle: subtitle,
        createdAt: createdAt,
        pendingSync: pendingSync ?? this.pendingSync,
        deleted: deleted ?? this.deleted,
      );

  factory Bookmark.fromJson(Map<String, dynamic> json) => Bookmark(
        contentId: json['contentId'] as String,
        categoryId: json['categoryId'] as String? ?? '',
        title: json['title'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
        pendingSync: json['pendingSync'] as bool? ?? false,
        deleted: json['deleted'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'contentId': contentId,
        'categoryId': categoryId,
        'title': title,
        'subtitle': subtitle,
        'createdAt': createdAt.toIso8601String(),
        'pendingSync': pendingSync,
        'deleted': deleted,
      };

  /// Firestore payload — sync bookkeeping fields are local-only.
  Map<String, dynamic> toFirestore() => <String, dynamic>{
        'contentId': contentId,
        'categoryId': categoryId,
        'title': title,
        'subtitle': subtitle,
        'createdAt': createdAt.toIso8601String(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Bookmark &&
          other.contentId == contentId &&
          other.pendingSync == pendingSync &&
          other.deleted == deleted;

  @override
  int get hashCode => Object.hash(contentId, pendingSync, deleted);
}
