import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/firebase_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/providers/core_providers.dart';

/// One onboarding page.
class _Page {
  const _Page({
    required this.emoji,
    required this.title,
    required this.body,
    required this.gradient,
  });

  final String emoji;
  final String title;
  final String body;
  final List<Color> gradient;
}

const List<_Page> _pages = <_Page>[
  _Page(
    emoji: '📖',
    title: 'Read in three scripts',
    body:
        'Every mantra and shloka in its original Sanskrit, with a clear meaning '
        'in Hindi and Gujarati beside it. No scholarship required.',
    gradient: <Color>[Color(0xFFB8860B), Color(0xFFF2D06B)],
  ),
  _Page(
    emoji: '🔖',
    title: 'Keep what moves you',
    body:
        'Bookmark any verse, pick up exactly where you left off, and find '
        'anything in seconds — by name, by deity, or by a half-remembered line.',
    gradient: <Color>[Color(0xFF8E2450), Color(0xFFE0709A)],
  ),
  _Page(
    emoji: '🪔',
    title: 'Works without signal',
    body:
        'The entire library lives on your device. On a train, in a temple, on a '
        'mountain — Vedamrita opens instantly and works exactly the same.',
    gradient: <Color>[Color(0xFFC2451F), Color(0xFFF2A25C)],
  ),
];

/// A three-page introduction, shown once on first launch.
///
/// It stays skippable at every step. Someone who downloaded a mantra app wants
/// to read a mantra, and a carousel they cannot escape is a tax on that.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _isLast => _index == _pages.length - 1;

  Future<void> _finish() async {
    await ref.read(settingsRepositoryProvider).completeOnboarding();
    await ref.read(firebaseServiceProvider).logEvent(AnalyticsEvents.onboardingComplete);
    if (!mounted) return;
    context.go(AppRoutes.signIn);
  }

  void _next() {
    if (_isLast) {
      _finish();
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            // Skip
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: TextButton(
                  onPressed: _finish,
                  child: Text(
                    'Skip',
                    style: context.text.labelLarge?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),

            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (int index) => setState(() => _index = index),
                itemBuilder: (BuildContext context, int index) =>
                    _OnboardingPage(page: _pages[index]),
              ),
            ),

            // Dots
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List<Widget>.generate(_pages.length, (int i) {
                final bool active = i == _index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOut,
                  margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                  width: active ? 26 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: active ? AppColors.saffron : context.colors.outline,
                    borderRadius: AppRadius.chip,
                  ),
                );
              }),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xxl,
                AppSpacing.xxl,
                AppSpacing.xxl,
                AppSpacing.lg,
              ),
              child: FilledButton(
                onPressed: _next,
                child: Text(_isLast ? 'Get Started' : 'Continue'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({required this.page});

  final _Page page;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxxl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 148,
            height: 148,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: page.gradient,
              ),
              borderRadius: BorderRadius.circular(48),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: page.gradient.last.withValues(alpha: 0.36),
                  blurRadius: 40,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(page.emoji, style: const TextStyle(fontSize: 62)),
          )
              .animate(key: ValueKey<String>(page.title))
              .scale(
                begin: const Offset(0.82, 0.82),
                end: const Offset(1, 1),
                duration: 420.ms,
                curve: Curves.easeOutBack,
              )
              .fadeIn(duration: 320.ms),

          const SizedBox(height: AppSpacing.huge),

          Text(
            page.title,
            textAlign: TextAlign.center,
            style: AppTypography.display(
              fontSize: 32,
              fontWeight: FontWeight.w700,
              color: context.colors.onSurface,
              height: 1.2,
            ),
          )
              .animate(key: ValueKey<String>('${page.title}-t'), delay: 90.ms)
              .fadeIn(duration: 380.ms)
              .slideY(begin: 0.2, end: 0),

          const SizedBox(height: AppSpacing.lg),

          Text(
            page.body,
            textAlign: TextAlign.center,
            style: context.text.bodyLarge?.copyWith(
              color: context.colors.onSurfaceVariant,
              height: 1.65,
            ),
          )
              .animate(key: ValueKey<String>('${page.title}-b'), delay: 180.ms)
              .fadeIn(duration: 460.ms),
        ],
      ),
    );
  }
}
