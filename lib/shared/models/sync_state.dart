import 'package:flutter/foundation.dart';

/// Where a sync run currently stands.
enum SyncStatus {
  /// Nothing in flight. The normal resting state.
  idle,

  syncing,

  /// The last run finished and pushed or pulled everything it had.
  synced,

  /// The last run failed. Local data is untouched and the pending flags
  /// survive, so this is a "try again later", not a data-loss state.
  failed,

  /// Signed out, or running without a Firebase project. Not an error — the app
  /// is designed to work this way, and saying "sync failed" to someone who
  /// never asked to sync would be a lie.
  unavailable,

  /// Signed in, with work queued, but no network to send it over.
  offline;

  bool get isBusy => this == SyncStatus.syncing;

  /// Whether this state is worth drawing attention to. `unavailable` is not —
  /// it is the guest experience working as designed.
  bool get isProblem => this == SyncStatus.failed;
}

/// What kicked off a sync run.
///
/// Carried through so a failure can be reported differently depending on
/// whether the user asked for it. A manual "Sync now" that fails must say so;
/// a background attempt on regaining Wi-Fi must not interrupt anyone.
enum SyncTrigger {
  signIn,
  connectivityRestored,
  appResume,
  manual;

  /// Only a run the user explicitly asked for may surface its failure.
  bool get isUserInitiated => this == SyncTrigger.manual;
}

/// A snapshot of sync health, for the profile screen and nothing else.
///
/// Deliberately not a per-collection breakdown. "Favourites synced, history
/// pending" is information the user can do nothing with, and it invites them to
/// worry about bookkeeping the app is supposed to be handling.
@immutable
class SyncState {
  const SyncState({
    this.status = SyncStatus.idle,
    this.lastSyncedAt,
    this.pendingCount = 0,
    this.failureMessage,
  });

  final SyncStatus status;

  /// When a run last completed successfully. Null until the first one does —
  /// which is also the state a brand-new signed-in device is in.
  final DateTime? lastSyncedAt;

  /// Records written locally that have not reached the server yet.
  ///
  /// Zero is the interesting value: it is the only honest way to say "your
  /// data is safe", and it is what the profile screen leads with.
  final int pendingCount;

  final String? failureMessage;

  bool get hasPending => pendingCount > 0;

  /// True when everything local has reached the server.
  ///
  /// Requires a successful run to have happened: pending == 0 before the first
  /// sync means "nothing queued", not "everything is backed up", and conflating
  /// the two would tell a user their data was safe when it had never been sent.
  bool get isFullySynced => lastSyncedAt != null && pendingCount == 0;

  SyncState copyWith({
    SyncStatus? status,
    DateTime? lastSyncedAt,
    int? pendingCount,
    String? failureMessage,
    bool clearFailure = false,
  }) =>
      SyncState(
        status: status ?? this.status,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
        pendingCount: pendingCount ?? this.pendingCount,
        failureMessage: clearFailure ? null : (failureMessage ?? this.failureMessage),
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SyncState &&
          other.status == status &&
          other.lastSyncedAt == lastSyncedAt &&
          other.pendingCount == pendingCount &&
          other.failureMessage == failureMessage;

  @override
  int get hashCode => Object.hash(status, lastSyncedAt, pendingCount, failureMessage);
}
