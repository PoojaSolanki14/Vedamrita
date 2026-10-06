import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/helpers/logger.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/sync_service.dart';
import '../models/sync_state.dart';
import '../models/user_model.dart';
import 'auth_providers.dart';
import 'core_providers.dart';
import 'notification_providers.dart';
import 'settings_providers.dart';

/// Owns sync state and the triggers that produce it.
///
/// The controller is the only thing that calls [SyncService.sync]. Screens ask
/// it to run and read the resulting [SyncState]; they never touch a repository's
/// sync methods directly, which is what keeps "when do we sync" answerable by
/// reading one file.
class SyncController extends Notifier<SyncState> {
  StreamSubscription<NetworkStatus>? _connectivitySubscription;

  @override
  SyncState build() {
    final SyncService service = ref.watch(syncServiceProvider);

    // Regaining a connection is the highest-value trigger there is: it is the
    // exact moment a queued write can finally leave the device, and the user is
    // rarely watching. Push-only, so a flaky signal cannot cause repeated full
    // account reads.
    _connectivitySubscription =
        ref.watch(connectivityServiceProvider).onStatusChange.listen(
      (NetworkStatus status) {
        if (status.isOffline) return;
        if (service.pendingCount == 0) return;
        unawaited(syncNow(trigger: SyncTrigger.connectivityRestored));
      },
    );

    ref.onDispose(() => _connectivitySubscription?.cancel());

    return service.idleState;
  }

  AppUser get _user => ref.read(currentUserProvider);

  /// Refreshes the pending count without touching the network.
  ///
  /// Called after a local write so the profile screen's "3 waiting" is true the
  /// moment it changes, rather than at the next sync.
  void refreshPending() {
    final SyncService service = ref.read(syncServiceProvider);
    if (state.status.isBusy) return;
    state = state.copyWith(pendingCount: service.pendingCount);
  }

  /// Runs a sync and records the outcome.
  ///
  /// Background triggers deliberately do not leave the state in `failed`: a
  /// silent attempt that could not reach the server is not something to put a
  /// warning on someone's profile screen for, and the pending count already
  /// says everything actionable. Only a run the user asked for reports failure.
  Future<SyncState> syncNow({SyncTrigger trigger = SyncTrigger.manual}) async {
    final SyncService service = ref.read(syncServiceProvider);
    final AppUser user = _user;

    state = state.copyWith(status: SyncStatus.syncing, clearFailure: true);

    final SyncState result = await service.sync(user: user, trigger: trigger);

    if (result.status == SyncStatus.failed && !trigger.isUserInitiated) {
      Log.w('Background sync failed (${trigger.name}); staying quiet');
      state = SyncState(
        status: SyncStatus.idle,
        lastSyncedAt: result.lastSyncedAt,
        pendingCount: result.pendingCount,
      );
      return result;
    }

    state = result;

    // A pull can replace this device's preferences with another device's. The
    // notifiers holding them read at build time, so they have to be rebuilt or
    // the screen keeps showing what was there before the sync.
    if (result.status == SyncStatus.synced && trigger != SyncTrigger.connectivityRestored) {
      ref.invalidate(settingsProvider);
      ref.invalidate(remindersProvider);
    }

    return result;
  }
}

final NotifierProvider<SyncController, SyncState> syncControllerProvider =
    NotifierProvider<SyncController, SyncState>(SyncController.new);
