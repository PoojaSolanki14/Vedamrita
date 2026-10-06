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
import '../../shared/providers/auth_providers.dart';
import '../../shared/providers/core_providers.dart';

/// Sign-in.
///
/// Google sign-in is required to use the app; the router keeps signed-out users
/// here. A build without Firebase cannot sign anyone in, so only there does the
/// screen offer to continue locally instead.
class SignInScreen extends ConsumerWidget {
  const SignInScreen({super.key});

  Future<void> _signInWithGoogle(BuildContext context, WidgetRef ref) async {
    final bool ok = await ref.read(authControllerProvider.notifier).signInWithGoogle();
    if (!context.mounted) return;

    if (ok) {
      context.go(AppRoutes.home);
      return;
    }

    final String? message = ref.read(authControllerProvider).errorMessage;
    if (message != null) {
      context.showSnack(message, icon: Icons.error_outline_rounded);
    }
  }

  /// Only reachable on a build without Firebase.
  Future<void> _continueAsGuest(BuildContext context, WidgetRef ref) async {
    await ref.read(authControllerProvider.notifier).continueAsGuest();
    if (!context.mounted) return;
    context.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuthAction action = ref.watch(authControllerProvider);
    final bool canSignIn = ref.watch(authRepositoryProvider).canSignIn;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xxxl,
              vertical: AppSpacing.xxl,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: <Color>[AppColors.saffron, AppColors.gold],
                      ),
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: AppColors.saffron.withValues(alpha: 0.34),
                          blurRadius: 32,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'ॐ',
                      style: TextStyle(fontSize: 46, color: Colors.white, height: 1.25),
                    ),
                  ).animate().scale(
                        begin: const Offset(0.7, 0.7),
                        end: const Offset(1, 1),
                        duration: 460.ms,
                        curve: Curves.easeOutBack,
                      ),

                  const SizedBox(height: AppSpacing.xxxl),

                  Text(
                    'Welcome to ${AppConstants.appName}',
                    textAlign: TextAlign.center,
                    style: AppTypography.display(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      color: context.colors.onSurface,
                      height: 1.2,
                    ),
                  ),

                  const SizedBox(height: AppSpacing.md),

                  Text(
                    canSignIn
                        ? 'Sign in with Google to start reading. Your bookmarks and '
                            'reading progress stay in sync across your devices.'
                        : 'Sign-in is not available in this build.',
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium?.copyWith(height: 1.6),
                  ),

                  const SizedBox(height: AppSpacing.huge),

                  if (canSignIn)
                    _GoogleButton(
                      isLoading: action.isLoading,
                      onPressed: action.isLoading ? null : () => _signInWithGoogle(context, ref),
                    )
                  else
                    OutlinedButton(
                      onPressed: action.isLoading ? null : () => _continueAsGuest(context, ref),
                      child: const Text('Continue offline'),
                    ),

                  const SizedBox(height: AppSpacing.xxl),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 14,
                        color: context.colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Flexible(
                        child: Text(
                          canSignIn
                              ? 'We only use your name and email to sync your data.'
                              : 'Running in offline mode — the full library is available.',
                          textAlign: TextAlign.center,
                          style: context.text.labelSmall,
                        ),
                      ),
                    ],
                  ),
                ],
              ).animate().fadeIn(duration: 460.ms),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Google sign-in button.
///
/// Hand-built to Google's brand requirements (white surface, grey border, the
/// four-colour G) rather than themed, because the branding guidelines are
/// prescriptive and a saffron Google button would fail review.
class _GoogleButton extends StatelessWidget {
  const _GoogleButton({required this.isLoading, required this.onPressed});

  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF1F1F1F),
          disabledBackgroundColor: Colors.white70,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: const BorderSide(color: Color(0xFFDADCE0)),
          ),
        ),
        child: isLoading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: Color(0xFF5F6368)),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  const _GoogleLogo(size: 20),
                  const SizedBox(width: AppSpacing.md),
                  Text(
                    'Continue with Google',
                    style: AppTypography.ui(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF1F1F1F),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The Google "G", drawn rather than shipped as an asset.
class _GoogleLogo extends StatelessWidget {
  const _GoogleLogo({this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _GoogleLogoPainter(),
      );
}

class _GoogleLogoPainter extends CustomPainter {
  static const Color _blue = Color(0xFF4285F4);
  static const Color _red = Color(0xFFEA4335);
  static const Color _yellow = Color(0xFFFBBC05);
  static const Color _green = Color(0xFF34A853);

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double stroke = w * 0.22;
    final Rect rect = Rect.fromLTWH(stroke / 2, stroke / 2, w - stroke, w - stroke);

    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    // Four arcs, one per brand colour, starting at the right and going clockwise.
    canvas
      ..drawArc(rect, -0.5, 1.15, false, paint..color = _blue)
      ..drawArc(rect, 0.72, 1.35, false, paint..color = _green)
      ..drawArc(rect, 2.10, 1.30, false, paint..color = _yellow)
      ..drawArc(rect, 3.42, 1.45, false, paint..color = _red);

    // The horizontal bar of the G.
    canvas.drawRect(
      Rect.fromLTWH(w * 0.5, w * 0.40, w * 0.5 - stroke * 0.1, stroke),
      Paint()..color = _blue,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
