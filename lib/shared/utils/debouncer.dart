import 'dart:async';

import 'package:flutter/foundation.dart';

/// Collapses a burst of calls into a single trailing invocation.
///
/// Used by the search field so that typing "hanuman" issues one query rather
/// than seven. Always call [dispose] — a pending timer that fires after its
/// owner is gone is a classic source of "setState called after dispose".
class Debouncer {
  Debouncer({this.duration = const Duration(milliseconds: 300)});

  final Duration duration;
  Timer? _timer;

  bool get isPending => _timer?.isActive ?? false;

  void run(VoidCallback action) {
    _timer?.cancel();
    _timer = Timer(duration, action);
  }

  /// Cancels any pending call without running it.
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  /// Runs the pending action immediately, if there is one. Used when the user
  /// presses the keyboard's search key and should not wait out the debounce.
  void flush(VoidCallback action) {
    if (isPending) {
      cancel();
      action();
    }
  }

  void dispose() => cancel();
}
