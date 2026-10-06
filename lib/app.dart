import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/constants/app_constants.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'shared/models/sync_state.dart';
import 'shared/providers/settings_providers.dart';
import 'shared/providers/sync_providers.dart';

/// The root widget.
///
/// Deliberately thin: it wires the router and the theme, and does nothing else.
/// All state lives in providers, so this rebuilds only when the theme mode
/// changes.
///
/// ### On fonts
///
/// All five families are bundled in `assets/fonts/` and declared in
/// `pubspec.yaml`, so nothing is fetched at runtime. That is deliberate rather
/// than incidental: a first launch in airplane mode has to render Devanagari
/// and Gujarati correctly, and a fallback face for those scripts is not a
/// slightly different look — it is missing or wrongly-shaped glyphs. See
/// `AppFonts` in `core/theme/app_typography.dart`.
class VedamritaApp extends ConsumerStatefulWidget {
  const VedamritaApp({super.key});

  @override
  ConsumerState<VedamritaApp> createState() => _VedamritaAppState();
}

class _VedamritaAppState extends ConsumerState<VedamritaApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Reconciles on return to the app.
  ///
  /// This is the trigger that catches the case no other one can: reading on a
  /// tablet, putting it down, and picking up a phone. Neither device changed
  /// network state and neither signed in again, so without this the phone shows
  /// yesterday's progress until something else happens to sync.
  ///
  /// Cheap to fire liberally — the service returns early for guests, for
  /// offline, and for a run already in flight.
  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState != AppLifecycleState.resumed) return;
    ref.read(syncControllerProvider.notifier).syncNow(trigger: SyncTrigger.appResume);
  }

  @override
  Widget build(BuildContext context) {
    final GoRouter router = ref.watch(routerProvider);
    final ThemeMode themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      themeMode: themeMode,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),

      // Text size, for the *interface* as well as the scripture.
      //
      // The in-app size control used to reach scripture only, on the reasoning
      // that chrome should stay stable while the verse grows. That reasoning
      // was written for a reader who can read the buttons. For someone in their
      // seventies the buttons are the problem, and an app whose scripture
      // scales but whose navigation does not is an app that scaled the half
      // they could already manage.
      //
      // So the reader's choice now multiplies the OS scale here. Still clamped
      // at the top, because past about 1.5 the fixed-height cards break — and a
      // broken layout helps nobody either.
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData mq = MediaQuery.of(context);
        final double chrome = ref.watch(chromeScaleProvider);

        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(
              (mq.textScaler.scale(1) * chrome).clamp(0.85, 1.5),
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
