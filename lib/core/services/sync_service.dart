import 'dart:async';

import '../../shared/models/sync_state.dart';
import '../../shared/models/user_model.dart';
import '../../shared/repositories/syncable.dart';
import '../constants/firestore_paths.dart';
import '../helpers/logger.dart';
import 'connectivity_service.dart';
import 'firebase_service.dart';
import 'local_storage_service.dart';

/// Runs the registered [Syncable]s and reports how it went.
///
/// ## Why this exists as one object
///
/// Sync used to be two hard-coded calls in the sign-in handler. That meant it
/// happened exactly once per session, at the one moment a user is least likely
/// to have anything queued, and never again — a favourite added on the metro
/// reached the server only if the app was killed and signed in again.
///
/// Centralising it buys three things that per-repository sync cannot:
///
///   * **Triggers.** Sign-in, regaining connectivity, returning to the app and
///     an explicit request all funnel here.
///   * **Serialisation.** Those triggers overlap constantly — coming back to
///     the app on a train hits resume and connectivity within a frame of each
///     other. A second run while one is in flight joins the first instead of
///     racing it.
///   * **One honest answer.** The user gets "everything is saved" or "3 things
///     waiting", not a per-collection status board they cannot act on.
///
/// ## What it does not do
///
/// It does not retry on a timer. A failed sync leaves every pending flag
/// exactly where it was, and the next trigger picks them up — which on a real
/// device means within seconds of the network coming back. A retry loop would
/// add battery cost and a second source of truth about what is queued, to save
/// a wait nobody is watching.
class SyncService {
  SyncService({
    required this._storage,
    required this._firebase,
    required this._connectivity,
    required this._syncables,
  });

  final LocalStorageService _storage;
  final FirebaseService _firebase;
  final ConnectivityService _connectivity;
  final List<Syncable> _syncables;

  /// The run currently in flight, if any. A second caller awaits this rather
  /// than starting its own.
  Future<SyncState>? _inFlight;

  DateTime? get lastSyncedAt => _storage.getDateTime(PrefKeys.lastSyncedAt);

  /// Total queued writes across every syncable. Local reads only — safe to call
  /// from a build method.
  int get pendingCount =>
      _syncables.fold(0, (int sum, Syncable s) => sum + s.pendingCount);

  /// The state to show when no run has been attempted this session.
  SyncState get idleState {
    return SyncState(
      status: SyncStatus.idle,
      lastSyncedAt: lastSyncedAt,
      pendingCount: pendingCount,
    );
  }

  /// Runs a sync, or joins the one already running.
  ///
  /// Never throws: a sync failure is a state, not an exception. Callers get a
  /// [SyncState] describing what happened and decide for themselves whether it
  /// is worth showing — which for everything except a manual run, it is not.
  Future<SyncState> sync({
    required AppUser user,
    required SyncTrigger trigger,
  }) {
    final Future<SyncState>? running = _inFlight;
    if (running != null) {
      Log.i('Sync already running; ${trigger.name} joins it');
      return running;
    }

    final Future<SyncState> run = _run(user, trigger)
      ..whenComplete(() => _inFlight = null);
    return _inFlight = run;
  }

  Future<SyncState> _run(AppUser user, SyncTrigger trigger) async {
    // Guests and Firebase-less builds are not a failure state. The app is
    // designed to work this way, and telling someone who never signed in that
    // their sync failed would be both wrong and alarming.
    if (user.isGuest || !_firebase.isAvailable) {
      return SyncState(
        status: SyncStatus.unavailable,
        lastSyncedAt: lastSyncedAt,
        pendingCount: pendingCount,
      );
    }

    if (_connectivity.isOffline) {
      return SyncState(
        status: SyncStatus.offline,
        lastSyncedAt: lastSyncedAt,
        pendingCount: pendingCount,
      );
    }

    // Regaining connectivity only asks "did my writes get out". Pulling the
    // whole account every time a train leaves a tunnel would be a lot of reads
    // to answer a question nobody asked.
    final bool pushOnly = trigger == SyncTrigger.connectivityRestored;

    final List<String> failed = <String>[];

    for (final Syncable syncable in _syncables) {
      try {
        if (pushOnly) {
          await syncable.syncPending(user);
        } else {
          await syncable.syncAll(user);
        }
      } on Object catch (error, stack) {
        // One collection failing must not abandon the others — they are
        // independent, and a permissions error on one is no reason to leave
        // favourites stranded.
        failed.add(syncable.syncId);
        Log.e('Sync failed for ${syncable.syncId}', error: error, stackTrace: stack);
        await _firebase.recordError(error, stack, reason: 'Sync: ${syncable.syncId}');
      }
    }

    if (failed.isEmpty) {
      final DateTime now = DateTime.now();
      await _storage.setDateTime(PrefKeys.lastSyncedAt, now);
      Log.i('Sync complete (${trigger.name})');

      return SyncState(
        status: SyncStatus.synced,
        lastSyncedAt: now,
        pendingCount: pendingCount,
      );
    }

    return SyncState(
      status: SyncStatus.failed,
      lastSyncedAt: lastSyncedAt,
      pendingCount: pendingCount,
      failureMessage: 'Could not sync ${failed.join(', ')}',
    );
  }
}
