import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../core/constants/firestore_paths.dart';
import '../../core/helpers/logger.dart';
import '../../core/services/firebase_service.dart';
import '../../core/services/local_storage_service.dart';
import '../models/user_model.dart';
import '../utils/result.dart';

/// Authentication for Vedamrita.
///
/// * **Google** — required to use the app; the router keeps signed-out users on
///   the sign-in screen. Bookmarks and reading history sync across devices.
/// * **Guest** — no account, everything stored locally. Only offered on a build
///   without Firebase, where signing in is impossible.
class AuthRepository {
  AuthRepository({
    required this._firebase,
    required this._storage,
  });

  final FirebaseService _firebase;
  final LocalStorageService _storage;

  bool _googleInitialised = false;

  /// True when a real sign-in is even possible on this build.
  bool get canSignIn => _firebase.isAvailable;

  fb.FirebaseAuth? get _auth => _firebase.isAvailable ? fb.FirebaseAuth.instance : null;

  // ---------------------------------------------------------------------
  // Session stream
  // ---------------------------------------------------------------------

  /// The current user, updated on every auth state change.
  ///
  /// Always emits — never stays pending — so the router can make a redirect
  /// decision on the first frame. With Firebase absent it emits a permanent
  /// guest, which is exactly the right behaviour for a local-only build.
  Stream<AppUser> authStateChanges() {
    final fb.FirebaseAuth? auth = _auth;
    if (auth == null) {
      return Stream<AppUser>.value(const AppUser.guest());
    }
    return auth.authStateChanges().map(_mapFirebaseUser);
  }

  AppUser get currentUser {
    final fb.User? user = _auth?.currentUser;
    return user == null ? const AppUser.guest() : _mapFirebaseUser(user);
  }

  AppUser _mapFirebaseUser(fb.User? user) {
    if (user == null) return const AppUser.guest();
    return AppUser(
      uid: user.uid,
      mode: AuthMode.google,
      displayName: user.displayName,
      email: user.email,
      photoUrl: user.photoURL,
      createdAt: user.metadata.creationTime,
    );
  }

  // ---------------------------------------------------------------------
  // Guest
  // ---------------------------------------------------------------------

  /// Enters guest mode. Deliberately does not create a Firebase anonymous
  /// account: an anonymous uid that can be lost on reinstall is worse than an
  /// honest local-only session, and it avoids provisioning throwaway
  /// server-side records for users who never sign in.
  Future<Result<AppUser>> continueAsGuest() async {
    await _storage.setBool(PrefKeys.guestMode, value: true);
    await _firebase.logEvent(AnalyticsEvents.continueAsGuest);
    Log.i('Continuing as guest');
    return const Result<AppUser>.success(AppUser.guest());
  }

  bool get isGuestMode => _storage.getBool(PrefKeys.guestMode);

  // ---------------------------------------------------------------------
  // Google
  // ---------------------------------------------------------------------

  /// Signs in with Google and exchanges the credential with Firebase Auth.
  ///
  /// Web takes a different route than mobile: `google_sign_in` v7 does not
  /// implement `authenticate()` on web (it requires the rendered button flow),
  /// so web uses Firebase's own popup provider instead. Both paths land on the
  /// same `fb.User`, so everything downstream is identical.
  Future<Result<AppUser>> signInWithGoogle() async {
    final fb.FirebaseAuth? auth = _auth;
    if (auth == null) {
      return const Result<AppUser>.failure(
        AppFailure(
          'Sign-in is not available in this build. '
          'The app works fully without an account.',
          kind: FailureKind.auth,
        ),
      );
    }

    try {
      final fb.UserCredential credential =
          kIsWeb ? await _signInWithGoogleWeb(auth) : await _signInWithGoogleNative(auth);

      final AppUser user = _mapFirebaseUser(credential.user);
      await _storage.setBool(PrefKeys.guestMode, value: false);
      await _firebase.setUserId(user.uid);
      await _firebase.logEvent(AnalyticsEvents.signInGoogle);

      Log.i('Signed in as ${user.email}');
      return Result<AppUser>.success(user);
    } on GoogleSignInException catch (error, stack) {
      // A user closing the sheet is not an error worth a red banner.
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return const Result<AppUser>.failure(AppFailure.cancelled('Sign-in cancelled.'));
      }
      await _firebase.recordError(error, stack, reason: 'Google sign-in failed');
      return Result<AppUser>.failure(
        AppFailure(
          'Could not sign in with Google. Please try again.',
          kind: FailureKind.auth,
          cause: error,
          stackTrace: stack,
        ),
      );
    } on fb.FirebaseAuthException catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'Firebase auth failed');
      return Result<AppUser>.failure(
        AppFailure(_messageFor(error), kind: FailureKind.auth, cause: error),
      );
    } on Object catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'Sign-in failed');
      return Result<AppUser>.failure(
        AppFailure(
          'Something went wrong while signing in.',
          kind: FailureKind.auth,
          cause: error,
          stackTrace: stack,
        ),
      );
    }
  }

  Future<fb.UserCredential> _signInWithGoogleNative(fb.FirebaseAuth auth) async {
    if (!_googleInitialised) {
      // Reads the client ids from the native config files; explicit ids are
      // only needed for web and for non-standard setups.
      await GoogleSignIn.instance.initialize();
      _googleInitialised = true;
    }

    final GoogleSignInAccount account = await GoogleSignIn.instance.authenticate(
      scopeHint: const <String>['email', 'profile'],
    );

    final String? idToken = account.authentication.idToken;
    if (idToken == null) {
      throw fb.FirebaseAuthException(
        code: 'missing-id-token',
        message: 'Google did not return an ID token.',
      );
    }

    return auth.signInWithCredential(
      fb.GoogleAuthProvider.credential(idToken: idToken),
    );
  }

  Future<fb.UserCredential> _signInWithGoogleWeb(fb.FirebaseAuth auth) {
    final fb.GoogleAuthProvider provider = fb.GoogleAuthProvider()
      ..addScope('email')
      ..addScope('profile');
    return auth.signInWithPopup(provider);
  }

  // ---------------------------------------------------------------------
  // Sign out
  // ---------------------------------------------------------------------

  /// Signs out and clears user-scoped local data.
  ///
  /// [keepLocalData] leaves favourites and history on the device — useful when
  /// the same person signs out on their own phone and expects their bookmarks
  /// to still be there in guest mode.
  Future<Result<void>> signOut({bool keepLocalData = false}) async {
    try {
      if (!kIsWeb && _googleInitialised) {
        await GoogleSignIn.instance.signOut();
      }
      await _auth?.signOut();

      if (!keepLocalData) {
        await _storage.clearUserData();
      }
      await _storage.setBool(PrefKeys.guestMode, value: true);
      await _firebase.setUserId(null);
      await _firebase.logEvent(AnalyticsEvents.signOut);

      Log.i('Signed out');
      return const Result<void>.success(null);
    } on Object catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'Sign-out failed');
      return Result<void>.failure(
        AppFailure('Could not sign out. Please try again.', cause: error),
      );
    }
  }

  /// Permanently deletes the account and its cloud data. Required by both app
  /// stores for any app that offers account creation.
  Future<Result<void>> deleteAccount() async {
    final fb.User? user = _auth?.currentUser;
    if (user == null) {
      return const Result<void>.failure(AppFailure.auth('You are not signed in.'));
    }

    try {
      if (!kIsWeb && _googleInitialised) {
        await GoogleSignIn.instance.disconnect();
      }
      await user.delete();
      await _storage.clearUserData();
      await _storage.setBool(PrefKeys.guestMode, value: true);
      return const Result<void>.success(null);
    } on fb.FirebaseAuthException catch (error) {
      // Firebase requires a fresh credential before destructive operations.
      if (error.code == 'requires-recent-login') {
        return const Result<void>.failure(
          AppFailure(
            'For your security, please sign in again before deleting your account.',
            kind: FailureKind.auth,
          ),
        );
      }
      return Result<void>.failure(AppFailure(_messageFor(error), kind: FailureKind.auth));
    } on Object catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'Account deletion failed');
      return const Result<void>.failure(AppFailure('Could not delete your account.'));
    }
  }

  String _messageFor(fb.FirebaseAuthException error) => switch (error.code) {
        'network-request-failed' => 'No internet connection. Please check your network.',
        'account-exists-with-different-credential' =>
          'An account already exists with this email using a different sign-in method.',
        'invalid-credential' => 'Those sign-in details were not accepted. Please try again.',
        'user-disabled' => 'This account has been disabled.',
        'operation-not-allowed' =>
          'Google sign-in is not enabled for this project. Enable it in the Firebase console.',
        'popup-closed-by-user' => 'Sign-in cancelled.',
        _ => 'Sign-in failed. Please try again.',
      };
}
