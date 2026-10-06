import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../extensions/context_extensions.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';

/// Reusable presentation widgets shared across features.

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

/// The app's standard card: rounded, hairline-bordered, softly shadowed.
///
/// Used instead of Material's [Card] so the border and shadow stay identical
/// everywhere and so tapping scales rather than ripples.
class AppCard extends StatelessWidget {
  const AppCard({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.color,
    this.borderRadius = AppRadius.card,
    this.elevated = false,
    this.border = true,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final BorderRadius borderRadius;
  final bool elevated;
  final bool border;

  @override
  Widget build(BuildContext context) {
    // A panel, not a floating tile. The fill sits a step *lighter* than the
    // page the way a pasted label does, the edge is a hairline, and `elevated`
    // now buys a whisper rather than a 28px warm-brown drop shadow — see
    // AppShadows on why nothing in a printed layout floats.
    final Widget surface = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? context.colors.surface,
        borderRadius: borderRadius,
        border: border
            ? Border.all(color: AppColors.rule(context.brightness))
            : null,
        boxShadow: elevated ? AppShadows.soft(context.brightness) : null,
      ),
      child: child,
    );

    if (onTap == null) return surface;

    return PressableScale(
      onTap: onTap!,
      borderRadius: borderRadius,
      child: surface,
    );
  }
}

/// Wraps a child so that pressing it scales down slightly.
///
/// This is the app's universal touch feedback, replacing Material's ink
/// splash. On a warm, card-based surface a ripple reads as cheap; a 2% scale
/// with a short curve reads as physical.
class PressableScale extends StatefulWidget {
  const PressableScale({
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.scale = 0.975,
    this.borderRadius,
    this.enableHaptics = true,
    super.key,
  });

  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final BorderRadius? borderRadius;
  final bool enableHaptics;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _setPressed({required bool value}) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(value: true),
      onTapUp: (_) => _setPressed(value: false),
      onTapCancel: () => _setPressed(value: false),
      onTap: () {
        if (widget.enableHaptics) HapticFeedback.selectionClick();
        widget.onTap();
      },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              HapticFeedback.mediumImpact();
              widget.onLongPress!();
            },
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Touch feedback for a full-width row: it dims while held.
///
/// [PressableScale] is right for a tile but wrong for a row that spans the
/// screen — shrinking a line of text reads as a glitch. The theme turns ink
/// splashes off, so without this a row gave no sign it had been touched.
class PressableRow extends StatefulWidget {
  const PressableRow({required this.child, required this.onTap, super.key});

  final Widget child;
  final VoidCallback onTap;

  @override
  State<PressableRow> createState() => _PressableRowState();
}

class _PressableRowState extends State<PressableRow> {
  bool _pressed = false;

  void _setPressed({required bool value}) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(value: true),
        onTapUp: (_) => _setPressed(value: false),
        onTapCancel: () => _setPressed(value: false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: AnimatedOpacity(
          opacity: _pressed ? 0.55 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      );
}

/// The [Hero] tag shared by a deity's artwork on Home and in its category
/// header, so the picture carries across the navigation.
String deityArtHeroTag(String categoryId) => 'deity-art-$categoryId';

/// Content easing in as it arrives: a short fade with a small rise.
///
/// For the moment a loading state resolves, so data replaces a skeleton
/// smoothly instead of snapping in. Deliberately one gentle motion per block
/// — never a cascade of staggered delays down the page.
extension AppearAnimation on Widget {
  Widget appear() => animate()
      .fadeIn(duration: 320.ms, curve: Curves.easeOut)
      .moveY(begin: 10, end: 0, duration: 320.ms, curve: Curves.easeOutCubic);
}

// ---------------------------------------------------------------------------
// Section headings
// ---------------------------------------------------------------------------

/// A titled section header with an optional trailing action.
/// The heading that opens a section.
///
/// ## Why it is a rule and a label, not just big text
///
/// Every section used to open with the same 18pt semibold line, so a screen of
/// six sections had six identical headings and no hierarchy — which is a large
/// part of why the app read as generated. A printed page separates sections
/// structurally: a rule across the measure, a small letter-spaced label sitting
/// on it, then the title in the display serif.
///
/// The rule does the dividing, so sections no longer need to be boxed in cards
/// to look separate. That is what lets the cards go away.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.pageH,
      AppSpacing.xxl,
      AppSpacing.pageH,
      AppSpacing.md,
    ),
    super.key,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final Color rule = AppColors.rule(context.brightness);

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(height: 1, color: rule),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // Small caps, not a headline. The section titles here are
                    // sentences — "You keep coming back to" — so setting them
                    // large competes with the verses underneath, which are the
                    // thing worth reading. A marker labels; it does not shout.
                    Text(
                      title.toUpperCase(),
                      style: AppTypography.ui(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: context.colors.onSurface,
                        letterSpacing: 1.7,
                      ),
                    ),
                    if (subtitle != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xs),
                      Text(subtitle!, style: context.text.bodySmall),
                    ],
                  ],
                ),
              ),
              if (actionLabel != null && onAction != null)
                Padding(
                  padding: const EdgeInsets.only(left: AppSpacing.md),
                  child: TextButton(
                    onPressed: onAction,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: AppTypography.ui(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    child: Text(actionLabel!.toUpperCase()),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Deity avatar
// ---------------------------------------------------------------------------

/// The circular gradient badge that stands in for deity artwork.
///
/// Phase 1 ships no images: sourcing devotional art that is both high quality
/// and correctly licensed is a real project, and a grid of broken image icons
/// would be far worse than none. The per-deity gradients in [AppColors] give
/// each category its own identity without a single network request.
class DeityAvatar extends StatelessWidget {
  const DeityAvatar({
    required this.categoryId,
    required this.emoji,
    this.size = 52,
    this.radius,
    super.key,
  });

  final String categoryId;
  final String emoji;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final List<Color> gradient = AppColors.gradientFor(categoryId);
    final String? art = AppColors.artFor(categoryId);

    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        // Kept underneath the artwork rather than replaced by it: it is what a
        // category with no picture still uses, and what shows for the moment an
        // image is decoding.
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradient,
        ),
        borderRadius: BorderRadius.circular(radius ?? size * 0.32),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: gradient.last.withValues(alpha: 0.28),
            blurRadius: size * 0.28,
            offset: Offset(0, size * 0.10),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: art == null
          ? Text(emoji, style: TextStyle(fontSize: size * 0.44))
          : Image.asset(
              art,
              fit: BoxFit.cover,
              width: size,
              height: size,
              // These are small — 36 to 52px — so the crop lands on the face
              // rather than the middle of a torso.
              alignment: Alignment.topCenter,
              // A missing asset falls back to the emoji it would have shown
              // anyway, not to a broken-image glyph.
              errorBuilder: (_, _, _) =>
                  Text(emoji, style: TextStyle(fontSize: size * 0.44)),
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Favourite button
// ---------------------------------------------------------------------------

/// An animated heart.
///
/// The bounce fires only on *favouriting*, never on removal — celebrating a
/// deletion is a small but real piece of interface tone-deafness.
class FavoriteButton extends StatelessWidget {
  const FavoriteButton({
    required this.isFavorite,
    required this.onTap,
    this.size = 24,
    this.tooltip,
    super.key,
  });

  final bool isFavorite;
  final VoidCallback onTap;
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final Widget icon = Icon(
      isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
      size: size,
      color: isFavorite ? AppColors.favorite : context.colors.onSurfaceVariant,
    );

    return IconButton(
      onPressed: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      tooltip: tooltip ?? (isFavorite ? 'Remove from favourites' : 'Add to favourites'),
      icon: isFavorite
          ? icon
              .animate(key: const ValueKey<String>('fav-on'))
              .scale(
                begin: const Offset(0.5, 0.5),
                end: const Offset(1.18, 1.18),
                duration: 180.ms,
                curve: Curves.easeOutBack,
              )
              .then()
              .scale(
                begin: const Offset(1.18, 1.18),
                end: const Offset(1, 1),
                duration: 120.ms,
              )
          : icon,
    );
  }
}

// ---------------------------------------------------------------------------
// Offline banner
// ---------------------------------------------------------------------------

/// A slim strip shown while the device has no connection.
///
/// Worded as reassurance rather than an error, because in this app being
/// offline genuinely costs the user almost nothing — the whole library is on
/// the device already.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.warning.withValues(alpha: context.isDark ? 0.18 : 0.14),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.pageH,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          const Icon(Icons.cloud_off_rounded, size: 15, color: AppColors.warning),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              'Offline — reading from your device',
              style: context.text.labelSmall?.copyWith(color: AppColors.warning),
            ),
          ),
        ],
      ),
    ).animate().slideY(begin: -1, end: 0, duration: 240.ms, curve: Curves.easeOut);
  }
}

// ---------------------------------------------------------------------------
// Chips & pills
// ---------------------------------------------------------------------------

/// A selectable pill, used for language tabs and filters.
class AppChip extends StatelessWidget {
  const AppChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final Color foreground =
        selected ? AppColors.saffronDeep : context.colors.onSurfaceVariant;

    return PressableScale(
      onTap: onTap,
      borderRadius: AppRadius.chip,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.saffron.withValues(alpha: context.isDark ? 0.20 : 0.14)
              : context.colors.surface,
          borderRadius: AppRadius.chip,
          border: Border.all(
            color: selected ? AppColors.saffron.withValues(alpha: 0.5) : context.colors.outline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 15, color: foreground),
              const SizedBox(width: AppSpacing.xs + 2),
            ],
            Text(
              label,
              style: context.text.labelMedium?.copyWith(
                color: foreground,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small count/label badge, e.g. "12 shlokas".
class CountBadge extends StatelessWidget {
  const CountBadge({required this.label, this.color, super.key});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final Color tint = color ?? AppColors.saffron;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm + 2, vertical: 3),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: context.isDark ? 0.18 : 0.12),
        borderRadius: AppRadius.chip,
      ),
      child: Text(
        label,
        style: context.text.labelSmall?.copyWith(
          color: context.isDark ? tint : Color.alphaBlend(tint.withValues(alpha: 0.85), Colors.black),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Layout
// ---------------------------------------------------------------------------

/// Constrains long-form text to a comfortable measure and centres it.
///
/// Without this, the reader on a tablet or desktop stretches lines to 1200px,
/// at which point the eye loses its place on every wrap.
class ReadingWidth extends StatelessWidget {
  const ReadingWidth({required this.child, this.maxWidth, super.key});

  final Widget child;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth ?? AppBreakpoints.readingMaxWidth),
          child: child,
        ),
      );
}

/// A horizontally scrolling rail of cards, with page-snap on phones.
class HorizontalRail extends StatelessWidget {
  const HorizontalRail({
    required this.itemCount,
    required this.itemBuilder,
    this.height = 190,
    this.itemExtent,
    super.key,
  });

  final int itemCount;
  final Widget Function(BuildContext, int) itemBuilder;
  final double height;
  final double? itemExtent;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
          physics: const BouncingScrollPhysics(),
          itemCount: itemCount,
          separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
          itemBuilder: (BuildContext context, int index) => SizedBox(
            width: itemExtent,
            child: itemBuilder(context, index),
          ),
        ),
      );
}
