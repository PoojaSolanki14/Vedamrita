import 'package:flutter/material.dart';

import '../../shared/models/daily_activity.dart';
import '../extensions/context_extensions.dart';
import '../helpers/formatters.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_typography.dart';

/// Chart colours, chosen for the job rather than borrowed from the brand.
///
/// The obvious move was to reuse [AppColors.deityGradients] for a per-category
/// chart. Those were designed for large, well-separated gradient cards, and as
/// adjacent chart marks four of them are near-identical navies — validated at
/// ΔE 8.5 for normal vision, well under the 15 floor. They are unusable here.
///
/// So the charts encode magnitude with a **single hue** and let text labels
/// carry identity. Both steps below were validated against their surface:
/// ≥ 3:1 contrast, inside the lightness band, above the chroma floor.
abstract final class ChartColors {
  /// Validated against a white card surface.
  static const Color barLight = Color(0xFFC96A15);

  /// Validated against the dark card surface (#1A1917).
  static const Color barDark = Color(0xFFC98336);

  static Color bar(BuildContext context) => context.isDark ? barDark : barLight;

  /// Track behind each bar. Recessive by design — it is scaffolding, not data.
  static Color track(BuildContext context) =>
      context.colors.outline.withValues(alpha: context.isDark ? 0.5 : 0.7);
}

/// A 14-day reading-activity bar chart.
///
/// Design decisions worth stating:
///
/// * **One series, one hue.** Days are not categories; they are a magnitude
///   over time. Colouring each bar differently would encode nothing.
/// * **Today is marked with a ring, not a different colour.** State is
///   secondary encoding; changing hue would imply a second series.
/// * **No value label on every bar.** Only the peak and today are labelled —
///   a number above fourteen bars is noise that hides the shape.
/// * **Tap a bar to read it.** The mobile equivalent of hover; without it the
///   exact values are unreachable.
class ActivityChart extends StatefulWidget {
  const ActivityChart({required this.window, super.key});

  final ActivityWindow window;

  @override
  State<ActivityChart> createState() => _ActivityChartState();
}

class _ActivityChartState extends State<ActivityChart> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final ActivityWindow window = widget.window;
    final List<DailyActivity> days = window.days;

    if (days.isEmpty) return const SizedBox.shrink();

    final int selectedIndex = _selected ?? days.length - 1;
    final DailyActivity selected = days[selectedIndex];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Readout for the selected bar — this is the tooltip, made permanent
        // because a transient one is unusable on touch.
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Text(
              selected.seconds == 0 ? '—' : Formatters.readingTime(selected.seconds),
              style: AppTypography.display(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: context.colors.onSurface,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Text(
                _labelFor(selected.date, selectedIndex == days.length - 1),
                style: context.text.labelMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),

        SizedBox(
          height: 120,
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              // A 2px surface gap between adjacent bars, per the mark spec.
              const double gap = 2;
              final double slot = constraints.maxWidth / days.length;
              final double barWidth = (slot - gap).clamp(3.0, 22.0);

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (TapDownDetails details) {
                  final int index =
                      (details.localPosition.dx / slot).floor().clamp(0, days.length - 1);
                  setState(() => _selected = index);
                },
                child: CustomPaint(
                  size: Size(constraints.maxWidth, 120),
                  painter: _ActivityPainter(
                    days: days,
                    peakSeconds: window.peakSeconds,
                    selectedIndex: selectedIndex,
                    barColor: ChartColors.bar(context),
                    trackColor: ChartColors.track(context),
                    surface: context.colors.surface,
                    barWidth: barWidth,
                    slot: slot,
                  ),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: AppSpacing.sm),

        // Axis: only the ends and the middle are labelled. Fourteen date labels
        // would collide and none of them would be read.
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(_shortDate(days.first.date), style: context.text.labelSmall),
            Text(_shortDate(days[days.length ~/ 2].date), style: context.text.labelSmall),
            Text('Today', style: context.text.labelSmall),
          ],
        ),
      ],
    );
  }

  String _labelFor(DateTime date, bool isToday) {
    if (isToday) return 'today';
    final int daysAgo = DailyActivity.dayOf(DateTime.now()).difference(date).inDays;
    if (daysAgo == 1) return 'yesterday';
    return '$daysAgo days ago';
  }

  String _shortDate(DateTime date) => '${date.day}/${date.month}';
}

class _ActivityPainter extends CustomPainter {
  _ActivityPainter({
    required this.days,
    required this.peakSeconds,
    required this.selectedIndex,
    required this.barColor,
    required this.trackColor,
    required this.surface,
    required this.barWidth,
    required this.slot,
  });

  final List<DailyActivity> days;
  final int peakSeconds;
  final int selectedIndex;
  final Color barColor;
  final Color trackColor;
  final Color surface;
  final double barWidth;
  final double slot;

  @override
  void paint(Canvas canvas, Size size) {
    // 4px rounded data-ends, square where they meet the baseline — a bar is
    // anchored to zero, so rounding the bottom would detach it from the axis.
    const Radius cap = Radius.circular(4);

    final Paint trackPaint = Paint()..color = trackColor;
    final Paint barPaint = Paint()..color = barColor;

    for (int i = 0; i < days.length; i++) {
      final DailyActivity day = days[i];
      final double left = i * slot + (slot - barWidth) / 2;

      // Recessive track showing the full height, so empty days read as
      // "nothing recorded" rather than as a missing column.
      final RRect track = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, 0, barWidth, size.height),
        topLeft: cap,
        topRight: cap,
      );
      canvas.drawRRect(track, trackPaint..color = trackColor.withValues(alpha: 0.28));

      if (day.seconds > 0) {
        // A floor of 3px so a two-minute day is still visible rather than
        // rounding away to nothing.
        final double height =
            (day.seconds / peakSeconds * size.height).clamp(3.0, size.height);

        final RRect bar = RRect.fromRectAndCorners(
          Rect.fromLTWH(left, size.height - height, barWidth, height),
          topLeft: cap,
          topRight: cap,
        );
        canvas.drawRRect(bar, barPaint);
      }

      // Selection ring — a 2px surface gap plus an outline, so state is encoded
      // by shape rather than by a second hue.
      if (i == selectedIndex) {
        final RRect ring = RRect.fromRectAndCorners(
          Rect.fromLTWH(left - 2, -2, barWidth + 4, size.height + 2),
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        );
        canvas.drawRRect(
          ring,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = barColor.withValues(alpha: 0.55),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ActivityPainter old) =>
      old.selectedIndex != selectedIndex ||
      old.peakSeconds != peakSeconds ||
      old.barColor != barColor ||
      old.days != days;
}

/// A ranked horizontal bar showing one category's share of reading time.
///
/// Single hue, with the label carrying identity — the deity palette cannot be
/// used here (see [ChartColors]), and colouring by rank would be worse still:
/// the skill's rule is that colour follows the entity, never its position.
class CategoryBar extends StatelessWidget {
  const CategoryBar({
    required this.activity,
    required this.maxSeconds,
    super.key,
  });

  final CategoryActivity activity;
  final int maxSeconds;

  @override
  Widget build(BuildContext context) {
    final double fraction =
        maxSeconds <= 0 ? 0 : (activity.seconds / maxSeconds).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(activity.emoji, style: const TextStyle(fontSize: 15)),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  activity.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  // Text tokens, never the series colour.
                  style: context.text.titleSmall,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                Formatters.readingTime(activity.seconds),
                style: context.text.labelMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 6,
              backgroundColor: ChartColors.track(context).withValues(alpha: 0.28),
              valueColor: AlwaysStoppedAnimation<Color>(ChartColors.bar(context)),
            ),
          ),
        ],
      ),
    );
  }
}
