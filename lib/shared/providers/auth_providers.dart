import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/sync_state.dart';
import '../models/user_model.dart';
import '../repositories/auth_repository.dart';
import '../utils/result.dart';
import 'core_providers.dart';
import 'sync_providers.dart';

/// The live authentication session.
///
/// Backed by `authStateChanges()`, so a token expiring, a sign-out on another
/// device, or an account deletion all propagate without any manual refresh.
final StreamProvider<AppUser> authStateProvider = StreamProvider<AppUser>((Ref ref) {
  final AuthRepository repository = ref.watch(authRepositoryProvider);
  return repository.authStateChanges();
});

/// The current user, resolved synchronously.
///
/// Falls back to guest while the stream is still connecting. This is what lets
/// the router redirect on frame one instead of parking on a spinner — and it is
/// safe, because guest is a fully functional state, not a degraded one.
final Provider<AppUser> currentUserProvider = Provider<AppUser>((Ref ref) {
  return ref.watch(authStateProvider).maybeWhen(
        data: (AppUser user) => user,
        orElse: () => const AppUser.guest(),
      );
});

final Provider<bool> isSignedInProvider = Provider<bool>(
  (Ref ref) => ref.watch(currentUserProvider).isSignedIn,
);

/// Drives the sign-in screen's button state.
enum AuthActionStatus { idle, loading, success, failure }

class AuthAction {
  const AuthAction({this.status = AuthActionStatus.idle, this.failure});

  final AuthActionStatus status;
  final AppFailure? failure;

  bool get isLoading => status == AuthActionStatus.loading;

  /// A user-cancelled sheet is not worth an error message.
  String? get errorMessage =>
      failure != null && failure!.kind != FailureKind.cancelled ? failure!.message : null;
}

/// Coordinates sign-in / sign-out and the post-sign-in data sync.
class AuthController extends Notifier<AuthAction> {
  @override
  AuthAction build() => const AuthAction();

  AuthRepository get _repository => ref.read(authRepositoryProvider);

  Future<bool> signInWithGoogle() async {
    state = const AuthAction(status: AuthActionStatus.loading);

    final Result<AppUser> result = await _repository.signInWithGoogle();

    return result.when(
      success: (AppUser user) {
        state = const AuthAction(status: AuthActionStatus.success);
        // Sync in the background: the user should land on Home immediately,
        // not watch a progress bar reconcile their bookmarks.
        unawaited(_syncUserData(user));
        return true;
      },
      failure: (AppFailure failure) {
        state = AuthAction(status: AuthActionStatus.failure, failure: failure);
        return false;
      },
    );
  }

  Future<bool> continueAsGuest() async {
    state = const AuthAction(status: AuthActionStatus.loading);
    final Result<AppUser> result = await _repository.continueAsGuest();
    state = const AuthAction(status: AuthActionStatus.success);
    return result.isSuccess;
  }

  Future<bool> signOut({bool keepLocalData = false}) async {
    state = const AuthAction(status: AuthActionStatus.loading);
    final Result<void> result = await _repository.signOut(keepLocalData: keepLocalData);

    return result.when(
      success: (_) {
        state = const AuthAction(status: AuthActionStatus.success);
        return true;
      },
      failure: (AppFailure failure) {
        state = AuthAction(status: AuthActionStatus.failure, failure: failure);
        return false;
      },
    );
  }

  Future<Result<void>> deleteAccount() async {
    state = const AuthAction(status: AuthActionStatus.loading);
    final Result<void> result = await _repository.deleteAccount();
    state = AuthAction(
      status: result.isSuccess ? AuthActionStatus.success : AuthActionStatus.failure,
      failure: result.failureOrNull,
    );
    return result;
  }

  /// Reconciles everything the account owns with what this device has.
  ///
  /// This is also the guest-to-signed-in migration: every syncable merges
  /// rather than replaces, so a session's worth of reading done before signing
  /// in is adopted into the account instead of being overwritten by an empty
  /// one. There is no separate migration path, because a merge that is correct
  /// on the tenth sync is correct on the first.
  ///
  /// Errors are logged, never surfaced: a sync failure right after a successful
  /// sign-in would read to the user as "sign-in failed", which is both wrong
  /// and alarming. The pending flags survive for the next attempt.
  Future<void> _syncUserData(AppUser user) async {
    if (user.isGuest) return;
    await ref
        .read(syncControllerProvider.notifier)
        .syncNow(trigger: SyncTrigger.signIn);
  }

  void clearError() => state = const AuthAction();
}

final NotifierProvider<AuthController, AuthAction> authControllerProvider =
    NotifierProvider<AuthController, AuthAction>(AuthController.new);
