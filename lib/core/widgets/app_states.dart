import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:shimmer/shimmer.dart';

import '../extensions/context_extensions.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';

/// The three states every data-driven screen must handle: nothing yet, nothing
/// at all, and something went wrong.
///
/// Centralised here because inconsistent empty and error states are the fastest
/// way to make an otherwise polished app feel unfinished.

// ---------------------------------------------------------------------------
// Loading — skeletons, not spinners
// ---------------------------------------------------------------------------

/// A shimmering placeholder block.
///
/// Skeletons beat spinners here for one concrete reason: they occupy the same
/// space the real content will, so nothing jumps when data arrives.
class AppSkeleton extends StatelessWidget {
  const AppSkeleton({
    this.width,
    this.height = 16,
    this.radius = AppRadius.xs,
    super.key,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final bool dark = context.isDark;

    return Shimmer.fromColors(
      baseColor: dark ? AppColors.darkSurfaceAlt : const Color(0xFFEFE4CE),
      highlightColor: dark ? const Color(0xFF322E29) : const Color(0xFFFAF3E4),
      period: const Duration(milliseconds: 1400),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }
}

/// Skeleton shaped like a content list row.
class ContentRowSkeleton extends StatelessWidget {
  const ContentRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        children: <Widget>[
          const AppSkeleton(width: 52, height: 52, radius: AppRadius.md),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                AppSkeleton(width: context.screenWidth * 0.45, height: 15),
                const SizedBox(height: AppSpacing.sm),
                AppSkeleton(width: context.screenWidth * 0.3, height: 12),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A list of [ContentRowSkeleton]s.
class ContentListSkeleton extends StatelessWidget {
  const ContentListSkeleton({this.count = 6, super.key});

  final int count;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
        child: Column(
          children: List<Widget>.generate(count, (_) => const ContentRowSkeleton()),
        ),
      );
}

/// Skeleton grid matching the Library layout.
class CategoryGridSkeleton extends StatelessWidget {
  const CategoryGridSkeleton({this.count = 6, super.key});

  final int count;

  @override
  Widget build(BuildContext context) => GridView.builder(
        padding: const EdgeInsets.all(AppSpacing.pageH),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: context.gridColumns,
          crossAxisSpacing: AppSpacing.md,
          mainAxisSpacing: AppSpacing.md,
          childAspectRatio: 0.92,
        ),
        itemCount: count,
        itemBuilder: (_, _) => const AppSkeleton(height: 160, radius: AppRadius.lg),
      );
}

// ---------------------------------------------------------------------------
// Empty
// ---------------------------------------------------------------------------

/// A considered empty state: an emoji, a headline, an explanation, and — when
/// there is something useful to do — one action.
///
/// The message is always specific to the screen. "No data" tells the user
/// nothing; "You haven't saved anything yet" tells them what happened and
/// implies what to do about it.
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.emoji,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String emoji;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxxl, vertical: AppSpacing.huge),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                color: context.colors.primary.withValues(alpha: context.isDark ? 0.14 : 0.10),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(emoji, style: const TextStyle(fontSize: 40)),
            ),
            const SizedBox(height: AppSpacing.xxl),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.text.titleLarge,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium,
            ),
            if (actionLabel != null && onAction != null) ...<Widget>[
              const SizedBox(height: AppSpacing.xxl),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(minimumSize: const Size(180, 48)),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ).animate().fadeIn(duration: 320.ms).slideY(begin: 0.06, end: 0, curve: Curves.easeOut),
    );
  }
}

// ---------------------------------------------------------------------------
// Error
// ---------------------------------------------------------------------------

/// An error state that tells the user what they can do about it.
///
/// Note the deliberate omission: the raw exception is never shown. It means
/// nothing to a reader looking for a mantra, and it makes the app feel broken
/// rather than momentarily unlucky. Exceptions go to Crashlytics instead.
class ErrorState extends StatelessWidget {
  const ErrorState({
    required this.message,
    this.title = 'Something went wrong',
    this.onRetry,
    this.emoji = '🪷',
    super.key,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String emoji;

  @override
  Widget build(BuildContext context) => EmptyState(
        emoji: emoji,
        title: title,
        message: message,
        actionLabel: onRetry != null ? 'Try Again' : null,
        onAction: onRetry,
      );
}

/// Full-screen no-connection state, used when there is genuinely nothing
/// cached to fall back on.
class NoInternetState extends StatelessWidget {
  const NoInternetState({this.onRetry, super.key});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => EmptyState(
        emoji: '📡',
        title: 'You are offline',
        message:
            'Your saved shlokas and the bundled library are still available. '
            'Anything new will load once you reconnect.',
        actionLabel: onRetry != null ? 'Retry' : null,
        onAction: onRetry,
      );
}
