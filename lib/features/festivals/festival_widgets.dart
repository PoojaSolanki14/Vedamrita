import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/helpers/formatters.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/festival_model.dart';

/// How a festival's timing reads on a card.
///
/// Deliberately never renders a bare number of days for something happening
/// now: "Today", "Day 3 of 9" and "Tomorrow" are what a person actually wants
/// to know, and "in 0 days" is what a countdown says when nobody checked.
String festivalTiming(FestivalOccurrence? occurrence, DateTime today) {
  if (occurrence == null) return 'Date follows the lunar calendar';

  if (occurrence.isOngoing(today)) {
    if (!occurrence.isMultiDay) return 'Today';

    final int? day = occurrence.dayIndex(today);
    if (day == null) return 'Today';
    return day == 1 && occurrence.isMultiDay
        ? 'Begins today'
        : 'Day $day of ${occurrence.festival.durationDays}';
  }

  final int days = occurrence.daysUntil(today);
  if (days == 1) return 'Tomorrow';
  if (days < 7) return 'In $days days';
  if (days < 14) return 'Next week';
  return Formatters.festivalRange(occurrence.start, occurrence.end, now: today);
}

/// The dated line under a festival's name — always the actual date, even when
/// the timing chip is already saying "Tomorrow".
String festivalDateLine(FestivalOccurrence? occurrence, FestivalModel festival, DateTime today) {
  if (occurrence == null) return festival.lunarRule;
  return Formatters.festivalRange(occurrence.start, occurrence.end, now: today);
}

/// A pill showing when the festival is, tinted for urgency.
class FestivalTimingChip extends StatelessWidget {
  const FestivalTimingChip({
    required this.occurrence,
    required this.today,
    this.onGradient = false,
    super.key,
  });

  final FestivalOccurrence? occurrence;
  final DateTime today;

  /// True when the chip sits on a saturated gradient rather than a surface, in
  /// which case it needs its own translucent backing instead of a theme tint.
  final bool onGradient;

  @override
  Widget build(BuildContext context) {
    final bool live = occurrence?.isOngoing(today) ?? false;
    final String label = festivalTiming(occurrence, today);

    if (onGradient) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm + 2, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: live ? 0.28 : 0.18),
          borderRadius: AppRadius.chip,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (live) ...<Widget>[
              const _LiveDot(color: Colors.white),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: AppTypography.ui(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
      );
    }

    return CountBadge(
      label: label,
      color: live ? context.colors.primary : context.colors.onSurfaceVariant,
    );
  }
}

/// A small filled dot marking a festival that is happening now.
class _LiveDot extends StatelessWidget {
  const _LiveDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

/// Full-width festival card, used in the hub listing.
class FestivalCard extends StatelessWidget {
  const FestivalCard({
    required this.festival,
    required this.occurrence,
    required this.today,
    super.key,
  });

  final FestivalModel festival;
  final FestivalOccurrence? occurrence;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final List<Color> gradient = festival.colors;
    final bool live = occurrence?.isOngoing(today) ?? false;

    return PressableScale(
      onTap: () => context.push(AppRoutes.festival(festival.id)),
      borderRadius: AppRadius.card,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
          ),
          borderRadius: AppRadius.card,
          // A festival being observed today gets a ring rather than a bigger
          // card — it stays in the list's rhythm and still reads as different.
          border: live
              ? Border.all(color: Colors.white.withValues(alpha: 0.55), width: 2)
              : null,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: gradient.last.withValues(alpha: live ? 0.42 : 0.28),
              blurRadius: live ? 26 : 20,
              offset: const Offset(0, 9),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.20),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              alignment: Alignment.center,
              child: Text(festival.emoji, style: const TextStyle(fontSize: 25)),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    festival.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.ui(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    festivalDateLine(occurrence, festival, today),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.ui(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.88),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: 4,
                    children: <Widget>[
                      FestivalTimingChip(
                        occurrence: occurrence,
                        today: today,
                        onGradient: true,
                      ),
                      if (festival.itemCount > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm + 2,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.18),
                            borderRadius: AppRadius.chip,
                          ),
                          child: Text(
                            '${festival.itemCount} verses',
                            style: AppTypography.ui(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.md),
              child: Icon(Icons.chevron_right_rounded, color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact card for the Home screen rail.
class FestivalRailCard extends StatelessWidget {
  const FestivalRailCard({
    required this.occurrence,
    required this.today,
    super.key,
  });

  final FestivalOccurrence occurrence;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final FestivalModel festival = occurrence.festival;
    final List<Color> gradient = festival.colors;
    final bool live = occurrence.isOngoing(today);

    return PressableScale(
      onTap: () => context.push(AppRoutes.festival(festival.id)),
      borderRadius: AppRadius.card,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
          ),
          borderRadius: AppRadius.card,
          border: live
              ? Border.all(color: Colors.white.withValues(alpha: 0.55), width: 2)
              : null,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: gradient.last.withValues(alpha: 0.28),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(festival.emoji, style: const TextStyle(fontSize: 25)),
                FestivalTimingChip(
                  occurrence: occurrence,
                  today: today,
                  onGradient: true,
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  festival.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.ui(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1.25,
                  ),
                ),
                Text(
                  Formatters.festivalRange(
                    occurrence.start,
                    occurrence.end,
                    now: today,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.ui(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.82),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The banner shown on Home when a festival is being observed today.
///
/// Wide, greeted in Devanagari, and a single tap from the day's verses — on the
/// morning of Janmashtami this should be the first thing on the screen, not a
/// card in a horizontal rail the reader has to find.
class FestivalTodayBanner extends StatelessWidget {
  const FestivalTodayBanner({
    required this.occurrence,
    required this.today,
    super.key,
  });

  final FestivalOccurrence occurrence;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final FestivalModel festival = occurrence.festival;
    final List<Color> gradient = festival.colors;
    final String greeting =
        festival.greeting.isNotEmpty ? festival.greeting : festival.sanskritTitle;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageH,
        AppSpacing.sm,
        AppSpacing.pageH,
        AppSpacing.sm,
      ),
      child: PressableScale(
        onTap: () => context.push(AppRoutes.festival(festival.id)),
        borderRadius: AppRadius.card,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: gradient,
            ),
            borderRadius: AppRadius.card,
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: gradient.last.withValues(alpha: 0.36),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Stack(
            children: <Widget>[
              Positioned(
                right: -18,
                bottom: -22,
                child: Opacity(
                  opacity: 0.16,
                  child: Text(
                    festival.emoji,
                    style: const TextStyle(fontSize: 108),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    FestivalTimingChip(
                      occurrence: occurrence,
                      today: today,
                      onGradient: true,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      greeting,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      // Tightened from the scripture default: 1.95 line height
                      // is right for a verse and far too airy for a one-line
                      // greeting sitting on a card.
                      style: AppTypography.sanskrit(
                        scale: 1,
                        baseSize: 22,
                        color: Colors.white,
                      ).copyWith(height: 1.3),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      festival.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.ui(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white.withValues(alpha: 0.92),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: <Widget>[
                        Text(
                          festival.itemCount > 0
                              ? 'Read today\'s verses'
                              : 'About this festival',
                          style: AppTypography.ui(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
