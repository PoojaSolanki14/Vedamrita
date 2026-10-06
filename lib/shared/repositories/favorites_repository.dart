import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/firestore_paths.dart';
import '../../core/helpers/logger.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/firebase_service.dart';
import '../../core/services/local_storage_service.dart';
import '../models/bookmark_model.dart';
import '../models/content_model.dart';
import '../models/user_model.dart';
import 'syncable.dart';

/// Bookmarks / favourites, local-first with opportunistic cloud sync.
///
/// ## Why local-first
///
/// Tapping a heart must feel instantaneous and must work on the metro with no
/// signal. So every mutation writes to Hive synchronously and returns; the
/// Firestore write is fire-and-forget and, if it fails, the record keeps its
/// `pendingSync` flag for the next [syncPending] pass.
///
/// ## Why un-favouriting writes a tombstone
///
/// Deleting the local row outright would make the next sync see "missing
/// locally, present remotely" and helpfully restore the favourite the user
/// just removed. Instead the row is kept with `deleted: true` and only really
/// erased once Firestore confirms the delete.
class FavoritesRepository implements Syncable {
  FavoritesRepository({
    required this._storage,
    required this._firebase,
    required this._connectivity,
  });

  final LocalStorageService _storage;
  final FirebaseService _firebase;
  final ConnectivityService _connectivity;

  /// Emits on every local change so providers can rebuild.
  Stream<void> watch() => _storage.watch(HiveBoxes.favorites).map((_) {});

  // ---------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------

  /// All favourites, newest first, excluding tombstones.
  List<Bookmark> getAll() {
    final List<Bookmark> bookmarks = <Bookmark>[];

    for (final Map<String, dynamic> json in _storage.getAll(HiveBoxes.favorites)) {
      try {
        final Bookmark bookmark = Bookmark.fromJson(json);
        if (!bookmark.deleted) bookmarks.add(bookmark);
      } on Object catch (error) {
        Log.w('Skipping malformed bookmark: $error');
      }
    }

    bookmarks.sort((Bookmark a, Bookmark b) => b.createdAt.compareTo(a.createdAt));
    return bookmarks;
  }

  bool isFavorite(String contentId) {
    final Map<String, dynamic>? json = _storage.get(HiveBoxes.favorites, contentId);
    if (json == null) return false;
    try {
      return !Bookmark.fromJson(json).deleted;
    } on Object {
      return false;
    }
  }

  int get count => getAll().length;

  Set<String> get favoriteIds =>
      getAll().map((Bookmark b) => b.contentId).toSet();

  // ---------------------------------------------------------------------
  // Mutations
  // ---------------------------------------------------------------------

  /// Adds or removes a favourite. Returns the resulting state, so the caller
  /// can animate the heart without re-reading storage.
  Future<bool> toggle(ContentModel content, {required AppUser user}) async {
    final bool nowFavorite = !isFavorite(content.id);

    if (nowFavorite) {
      await add(content, user: user);
    } else {
      await remove(content.id, user: user);
    }
    return nowFavorite;
  }

  Future<void> add(ContentModel content, {required AppUser user}) async {
    final Bookmark bookmark = Bookmark(
      contentId: content.id,
      categoryId: content.categoryId,
      title: content.title,
      subtitle: content.subtitle,
      createdAt: DateTime.now(),
      pendingSync: true,
    );

    await _storage.put(HiveBoxes.favorites, content.id, bookmark.toJson());
    await _firebase.logEvent(
      AnalyticsEvents.addFavorite,
      parameters: <String, Object>{'content_id': content.id},
    );

    unawaited(_pushAdd(bookmark, user));
  }

  Future<void> remove(String contentId, {required AppUser user}) async {
    final Map<String, dynamic>? existing = _storage.get(HiveBoxes.favorites, contentId);
    if (existing == null) return;

    if (user.isGuest) {
      // A guest has no cloud copy to reconcile against, so a hard delete is
      // safe and keeps the box from accumulating tombstones forever.
      await _storage.delete(HiveBoxes.favorites, contentId);
    } else {
      // A signed-in user always gets a tombstone first — never a hard delete,
      // even when online. If the Firestore delete fails, a hard-deleted row
      // reads to the next sync as "absent locally, present remotely", and the
      // bookmark the user just removed comes straight back. The tombstone
      // records the intent; `_pushDelete` erases it once the server confirms.
      final Bookmark tombstone =
          Bookmark.fromJson(existing).copyWith(deleted: true, pendingSync: true);
      await _storage.put(HiveBoxes.favorites, contentId, tombstone.toJson());
    }

    await _firebase.logEvent(
      AnalyticsEvents.removeFavorite,
      parameters: <String, Object>{'content_id': contentId},
    );

    unawaited(_pushDelete(contentId, user));
  }

  Future<void> clearAll({required AppUser user}) async {
    final List<Bookmark> all = getAll();

    if (user.isGuest) {
      await _storage.clearBox(HiveBoxes.favorites);
      return;
    }

    // Same reasoning as [remove]: tombstone every row rather than clearing the
    // box, so a partial network failure cannot restore half the list.
    for (final Bookmark bookmark in all) {
      await _storage.put(
        HiveBoxes.favorites,
        bookmark.contentId,
        bookmark.copyWith(deleted: true, pendingSync: true).toJson(),
      );
      unawaited(_pushDelete(bookmark.contentId, user));
    }
  }

  // ---------------------------------------------------------------------
  // Sync
  // ---------------------------------------------------------------------

  @override
  String get syncId => 'favourites';

  bool get _canSync => _firebase.isAvailable && _connectivity.isOnline;

  @override
  int get pendingCount {
    int pending = 0;
    for (final Map<String, dynamic> json in _storage.getAll(HiveBoxes.favorites)) {
      // Tombstones count: an un-favourite that has not reached the server is
      // just as unsynced as an addition, and the number the profile screen
      // shows has to mean "writes still in the queue", not "hearts still lit".
      if (json['pendingSync'] == true) pending++;
    }
    return pending;
  }

  CollectionReference<Map<String, dynamic>>? _collection(AppUser user) {
    if (user.isGuest || !_firebase.isAvailable) return null;
    return _firebase.firestore?.collection(FirestorePaths.userBookmarks(user.uid));
  }

  Future<void> _pushAdd(Bookmark bookmark, AppUser user) async {
    final CollectionReference<Map<String, dynamic>>? collection = _collection(user);
    if (collection == null || !_canSync) return;

    try {
      await collection.doc(bookmark.contentId).set(bookmark.toFirestore());
      // Clear the flag only after the server confirms, and only if the record
      // still exists — the user may have un-favourited during the round-trip.
      if (_storage.contains(HiveBoxes.favorites, bookmark.contentId)) {
        await _storage.put(
          HiveBoxes.favorites,
          bookmark.contentId,
          bookmark.copyWith(pendingSync: false).toJson(),
        );
      }
    } on Object catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'Bookmark push failed');
    }
  }

  Future<void> _pushDelete(String contentId, AppUser user) async {
    final CollectionReference<Map<String, dynamic>>? collection = _collection(user);
    if (collection == null || !_canSync) return;

    try {
      await collection.doc(contentId).delete();
      await _storage.delete(HiveBoxes.favorites, contentId);
    } on Object catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'Bookmark delete failed');
    }
  }

  /// Two-way reconcile, run on sign-in and on regaining connectivity.
  ///
  /// Union rather than last-writer-wins: a favourite is a low-stakes,
  /// user-intended addition, so the cost of keeping one the user removed on
  /// another device is far lower than silently losing one they added.
  /// Tombstones are the exception — an explicit removal is always honoured.
  @override
  Future<void> syncAll(AppUser user) async {
    final CollectionReference<Map<String, dynamic>>? collection = _collection(user);
    if (collection == null || !_canSync) return;

    try {
      // 1. Flush anything queued locally.
      await syncPending(user);

      // 2. Pull the server set and add anything missing locally.
      final QuerySnapshot<Map<String, dynamic>> snapshot = await collection.get();

      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snapshot.docs) {
        if (_storage.contains(HiveBoxes.favorites, doc.id)) continue;
        final Bookmark remote =
            Bookmark.fromJson(<String, dynamic>{...doc.data(), 'contentId': doc.id});
        await _storage.put(HiveBoxes.favorites, doc.id, remote.toJson());
      }

      Log.i('Favourites synced: ${snapshot.docs.length} remote, $count local');
    } on Object catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'Favourites sync failed');
      rethrow;
    }
  }

  /// Pushes only the records flagged [Bookmark.pendingSync].
  @override
  Future<void> syncPending(AppUser user) async {
    final CollectionReference<Map<String, dynamic>>? collection = _collection(user);
    if (collection == null || !_canSync) return;

    for (final Map<String, dynamic> json in _storage.getAll(HiveBoxes.favorites)) {
      final Bookmark bookmark;
      try {
        bookmark = Bookmark.fromJson(json);
      } on Object {
        continue;
      }
      if (!bookmark.pendingSync) continue;

      if (bookmark.deleted) {
        await _pushDelete(bookmark.contentId, user);
      } else {
        await _pushAdd(bookmark, user);
      }
    }
  }
}
