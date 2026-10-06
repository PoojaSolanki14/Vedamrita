import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../main.dart' show warmUp;
import '../../shared/providers/core_providers.dart';

/// The launch screen.
///
/// Two jobs, run concurrently:
///   1. Play the ॐ reveal animation.
///   2. Warm the content repository so Home has data on arrival.
///
/// It waits for *both* — [AppConstants.splashMinDuration] and the warm-up — so
/// the animation is never cut off mid-way on a fast device, and never leaves
/// the user staring at a static logo on a slow one.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    // Deferred to post-frame: navigating during initState would run before the
    // router has finished building its first route.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_proceed()));
  }

  Future<void> _proceed() async {
    await Future.wait<void>(<Future<void>>[
      warmUp(ref),
      Future<void>.delayed(AppConstants.splashMinDuration),
    ]);

    if (!mounted) return;

    // Something may have navigated while the splash was still on screen: a
    // widget tap, a notification, any deep link. Those arrive as an incoming
    // route the moment the engine starts, well inside this screen's minimum
    // display time.
    //
    // Going to Home unconditionally stomps them, and it did — a widget tap
    // opened the right verse and was then thrown back to Home a second later,
    // which is exactly the case the widget exists for. The router's current
    // location is the authority here, not this widget's own mounted-ness.
    if (GoRouter.of(context).state.matchedLocation != AppRoutes.splash) return;

    final bool onboarded = ref.read(settingsRepositoryProvider).hasCompletedOnboarding;
    context.go(onboarded ? AppRoutes.home : AppRoutes.onboarding);
  }

  @override
  Widget build(BuildContext context) {
    final bool dark = context.isDark;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? const <Color>[Color(0xFF1A1512), AppColors.darkBackground]
                : const <Color>[Color(0xFFFFF3DB), AppColors.lightBackground],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              // Glowing ॐ mark.
              Container(
                width: 132,
                height: 132,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[AppColors.saffron, AppColors.gold],
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: AppColors.saffron.withValues(alpha: 0.42),
                      blurRadius: 48,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: const Text(
                  'ॐ',
                  style: TextStyle(
                    fontSize: 62,
                    color: Colors.white,
                    height: 1.25,
                  ),
                ),
              )
                  .animate()
                  .scale(
                    begin: const Offset(0.6, 0.6),
                    end: const Offset(1, 1),
                    duration: 620.ms,
                    curve: Curves.easeOutBack,
                  )
                  .fadeIn(duration: 420.ms)
                  .then()
                  .shimmer(duration: 1100.ms, color: Colors.white.withValues(alpha: 0.45)),

              const SizedBox(height: AppSpacing.xxxl),

              Text(
                AppConstants.appName,
                style: AppTypography.display(
                  fontSize: 42,
                  fontWeight: FontWeight.w700,
                  color: context.colors.onSurface,
                  letterSpacing: 0.5,
                ),
              ).animate(delay: 260.ms).fadeIn(duration: 520.ms).slideY(begin: 0.25, end: 0),

              const SizedBox(height: AppSpacing.sm),

              Text(
                AppConstants.appTagline,
                textAlign: TextAlign.center,
                style: AppTypography.ui(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: context.colors.onSurfaceVariant,
                  letterSpacing: 1.6,
                ),
              ).animate(delay: 460.ms).fadeIn(duration: 620.ms),
            ],
          ),
        ),
      ),
    );
  }
}
