import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Minimal structured logger.
///
/// Wraps `dart:developer` so log calls survive `avoid_print` lint and are
/// stripped from release builds. Errors are additionally forwarded to
/// Crashlytics by [CrashReporter] when Firebase is available.
///
/// Every level is guarded, not only the chatty ones: warnings and errors
/// interpolate emails, document ids and exception text, and a release build
/// has no business emitting any of it. Crashlytics is the release channel.
abstract final class Log {
  static const String _name = 'Vedamrita';

  static void d(String message, {String? tag}) {
    if (kDebugMode) {
      developer.log(message, name: tag ?? _name, level: 500);
    }
  }

  static void i(String message, {String? tag}) {
    if (kDebugMode) {
      developer.log(message, name: tag ?? _name, level: 800);
    }
  }

  static void w(String message, {String? tag}) {
    if (kReleaseMode) return;
    developer.log(message, name: tag ?? _name, level: 900);
  }

  static void e(
    String message, {
    Object? error,
    StackTrace? stackTrace,
    String? tag,
  }) {
    if (kReleaseMode) return;
    developer.log(
      message,
      name: tag ?? _name,
      level: 1000,
      error: error,
      stackTrace: stackTrace,
    );
  }
}
