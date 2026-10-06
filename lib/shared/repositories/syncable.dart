import '../models/user_model.dart';

/// The contract every cloud-backed repository implements.
///
/// Before this existed, each repository carried its own `_canSync`, its own
/// push helpers and its own `syncAll`, and the only thing that ever called them
/// was a hard-coded pair in the sign-in handler. Adding a fifth synced
/// collection meant editing that list and hoping. The engine now iterates
/// whatever is registered, so a new syncable is registered once and picked up
/// by every trigger.
///
/// ## Why push and pull are separate
///
/// [syncPending] is the cheap pass: flush what this device has queued and stop.
/// It runs on regaining connectivity, where the only question is whether local
/// writes made it out.
///
/// [syncAll] is the expensive one: reconcile in both directions. It runs on
/// sign-in and on an explicit request, where the question is whether this
/// device agrees with every other one.
///
/// Keeping them apart is what stops a flaky connection from pulling the whole
/// account down every time the signal returns.
abstract interface class Syncable {
  /// Stable identifier, used in logs and nowhere else. Not persisted, so it is
  /// safe to rename.
  String get syncId;

  /// Records written locally that have not been acknowledged by the server.
  ///
  /// Read from local storage only — it must never touch the network, because
  /// the profile screen reads it on every rebuild.
  int get pendingCount;

  /// Pushes queued local writes. Must be safe to call when already up to date.
  Future<void> syncPending(AppUser user);

  /// Full two-way reconcile. Must be idempotent: the triggers can and do
  /// overlap, and a run that lands twice must not double anything.
  Future<void> syncAll(AppUser user);
}
