import 'dart:async';

import '../../core/constants/firestore_paths.dart';
import '../../core/helpers/logger.dart';
import '../../core/services/local_storage_service.dart';
import '../models/video_model.dart';

/// Saved videos.
///
/// ## Why this is not the existing favourites box
///
/// [FavoritesRepository] is keyed by content id and syncs to
/// `users/{uid}/bookmarks`, whose Firestore rules require and validate a
/// `contentId` field. Most videos here are attached to a whole category rather
/// than to a verse, so they have no content id to give — the write would be
/// rejected server-side, and locally they would surface in the Favorites tab as
/// shlokas that cannot be opened.
///
/// So this is a second, local-only box. That is a real limitation and worth
/// stating: **saved videos do not follow the account to another device.** They
/// could, with a `users/{uid}/saved_videos` collection and a rule for it, but
/// that is a sync surface rather than a screen, and the screen is what was
/// asked for.
class VideoFavoritesRepository {
  VideoFavoritesRepository({required this._storage});

  final LocalStorageService _storage;

  /// Emits on every change, so the heart and the list stay in step without
  /// anything manually invalidating.
  Stream<void> watch() => _storage.watch(HiveBoxes.videoFavorites).map((_) {});

  /// Saved videos, newest first.
  List<SavedVideo> getAll() {
    final List<SavedVideo> saved = <SavedVideo>[];

    for (final Map<String, dynamic> json in _storage.getAll(HiveBoxes.videoFavorites)) {
      try {
        saved.add(SavedVideo.fromJson(json));
      } on Object catch (error) {
        Log.w('Skipping malformed saved video: $error');
      }
    }

    saved.sort((SavedVideo a, SavedVideo b) => b.savedAt.compareTo(a.savedAt));
    return saved;
  }

  bool isSaved(String videoId) =>
      _storage.contains(HiveBoxes.videoFavorites, videoId);

  int get count => _storage.count(HiveBoxes.videoFavorites);

  /// Saves or unsaves, returning true when it is now saved.
  ///
  /// The whole video is stored rather than just its id: the saved list has to
  /// render without loading the video index, and — more importantly — a video
  /// removed from `videos.json` should stay watchable for whoever saved it
  /// rather than vanishing from their list.
  Future<bool> toggle(
    YoutubeVideo video, {
    required String categoryId,
    String? contentId,
  }) async {
    if (isSaved(video.id)) {
      await _storage.delete(HiveBoxes.videoFavorites, video.id);
      return false;
    }

    await _storage.put(
      HiveBoxes.videoFavorites,
      video.id,
      SavedVideo(
        video: video,
        categoryId: categoryId,
        contentId: contentId,
        savedAt: DateTime.now(),
      ).toJson(),
    );
    return true;
  }

  Future<void> clear() => _storage.clearBox(HiveBoxes.videoFavorites);
}

/// A video the reader has kept, with enough context to show it on its own.
class SavedVideo {
  const SavedVideo({
    required this.video,
    required this.categoryId,
    required this.savedAt,
    this.contentId,
  });

  final YoutubeVideo video;
  final String categoryId;
  final String? contentId;
  final DateTime savedAt;

  factory SavedVideo.fromJson(Map<String, dynamic> json) => SavedVideo(
        video: YoutubeVideo.fromJson(
          (json['video'] as Map<dynamic, dynamic>).cast<String, dynamic>(),
        ),
        categoryId: json['categoryId'] as String? ?? '',
        contentId: json['contentId'] as String?,
        savedAt: DateTime.tryParse(json['savedAt'] as String? ?? '') ?? DateTime(1970),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'video': video.toJson(),
        'categoryId': categoryId,
        if (contentId != null) 'contentId': contentId,
        'savedAt': savedAt.toIso8601String(),
      };
}
