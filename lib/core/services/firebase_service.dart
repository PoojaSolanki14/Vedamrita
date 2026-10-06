import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../helpers/logger.dart';

/// Owns Firebase initialisation and exposes the SDK handles.
///
/// The central design rule: **Firebase is optional at runtime.**
///
/// Vedamrita ships a complete bundled library and a Hive cache, so the app is
/// fully usable with no Firebase project configured at all. That is not just a
/// developer convenience — it is what lets a user who has never had signal
/// open the app and read. [isAvailable] is the single flag every other layer
/// checks before reaching for the network.
class FirebaseService {
  FirebaseService._();

  static final FirebaseService instance = FirebaseService._();

  bool _available = false;

  /// True once Firebase initialised successfully.
  ///
  /// False when no `firebase_options.dart` has been generated, when the
  /// platform config files are missing, or when initialisation threw. In every
  /// one of those cases the app still runs — it just stays local-only.
  bool get isAvailable => _available;

  FirebaseFirestore? _firestore;
  FirebaseAnalytics? _analytics;

  FirebaseFirestore? get firestore => _firestore;
  FirebaseAnalytics? get analytics => _analytics;

  /// Attempts initialisation. Never throws.
  ///
  /// [options] comes from the generated `firebase_options.dart`; pass null to
  /// rely on the native platform config files (`google-services.json` /
  /// `GoogleService-Info.plist`).
  Future<void> init({FirebaseOptions? options}) async {
    try {
      await Firebase.initializeApp(options: options);

      _firestore = FirebaseFirestore.instance;

      // Firestore keeps its own on-device cache. Enabling it means a cold start
      // with no network can still serve the last-known server data, layered
      // over the Hive cache and the bundled seed.
      _firestore!.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );

      _analytics = FirebaseAnalytics.instance;

      await _installCrashHandlers();

      _available = true;
      Log.i('Firebase initialised');
    } on Object catch (error, stack) {
      _available = false;
      Log.w(
        'Firebase unavailable — running in local-only mode. '
        'Run `flutterfire configure` to enable cloud sync. ($error)',
      );
      if (kDebugMode) {
        Log.d('Firebase init stack: $stack');
      }
    }
  }

  /// Routes Flutter framework errors and uncaught async errors to Crashlytics.
  Future<void> _installCrashHandlers() async {
    // Crashlytics has no web implementation; wiring it there would throw.
    if (kIsWeb) return;

    final FirebaseCrashlytics crashlytics = FirebaseCrashlytics.instance;
    await crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode);

    final FlutterExceptionHandler? previousOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      previousOnError?.call(details);
      crashlytics.recordFlutterFatalError(details);
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      crashlytics.recordError(error, stack, fatal: true);
      return true;
    };
  }

  /// Records a non-fatal error. Safe to call when Firebase is unavailable.
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
  }) async {
    Log.e(reason ?? 'Handled error', error: error, stackTrace: stack);
    if (!_available || kIsWeb) return;
    await FirebaseCrashlytics.instance
        .recordError(error, stack, reason: reason, fatal: false);
  }

  /// Associates subsequent crash reports with a user id.
  Future<void> setUserId(String? uid) async {
    if (!_available) return;
    await _analytics?.setUserId(id: uid);
    if (!kIsWeb) {
      await FirebaseCrashlytics.instance.setUserIdentifier(uid ?? '');
    }
  }

  /// Logs an analytics event. A no-op when Firebase is unavailable, so call
  /// sites never need a null check.
  Future<void> logEvent(String name, {Map<String, Object>? parameters}) async {
    if (!_available) return;
    try {
      await _analytics?.logEvent(name: name, parameters: parameters);
    } on Object catch (error) {
      Log.w('Analytics event "$name" failed: $error');
    }
  }
}

/// Canonical analytics event names, so a typo cannot silently create a
/// second, near-identical event in the dashboard.
abstract final class AnalyticsEvents {
  static const String signInGoogle = 'sign_in_google';
  static const String continueAsGuest = 'continue_as_guest';
  static const String signOut = 'sign_out';
  static const String onboardingComplete = 'onboarding_complete';
  static const String viewCategory = 'view_category';
  static const String viewContent = 'view_content';
  static const String addFavorite = 'add_favorite';
  static const String removeFavorite = 'remove_favorite';
  static const String shareContent = 'share_content';
  static const String copyContent = 'copy_content';
  static const String playAudio = 'play_audio';
  static const String search = 'search';
  static const String changeTheme = 'change_theme';
  static const String changeFontSize = 'change_font_size';
}
