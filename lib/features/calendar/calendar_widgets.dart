import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/l10n/gujarati_calendar.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/festival_model.dart';
import '../../shared/models/panchang_model.dart';

/// The seven weekday headers above the grid.
///
/// Sunday-first, which is how every printed Gujarati panchang is laid out —
/// not [DateTime.weekday]'s Monday-first ordering. The grid's offset maths
/// depends on this, so the two are derived from the same constant.
class CalendarWeekHeader extends StatelessWidget {
  const CalendarWeekHeader({super.key});

  @override
  Widget build(BuildContext context) => Row(
        children: <Widget>[
          for (final GujaratiName day in gujaratiWeekHeaders)
            Expanded(
              child: Center(
                child: Text(
                  day.gujarati,
                  style: AppTypography.gujarati(
                    scale: 1,
                    baseSize: 12.5,
                    color: context.colors.onSurfaceVariant,
                  ).copyWith(height: 1.2, fontWeight: FontWeight.w600),
                ),
              ),
            ),
        ],
      );
}

/// One cell: the Gregorian date, with its tithi beneath.
///
/// ## Why the tithi can be absent
///
/// The Gregorian date is always known; the tithi is fetched. So the cell is
/// built to look finished with the tithi line empty rather than showing a
/// spinner in thirty places at once — a grid of thirty spinners reads as
/// broken, a grid of dates that gain a second line reads as loading.
class CalendarDayCell extends StatelessWidget {
  const CalendarDayCell({
    required this.date,
    required this.panchang,
    required this.isToday,
    required this.isSelected,
    required this.isOutsideMonth,
    required this.onTap,
    this.festival,
    super.key,
  });

  final DateTime date;
  final PanchangDay? panchang;
  final bool isToday;
  final bool isSelected;

  /// True for the leading and trailing days that pad the grid to whole weeks.
  final bool isOutsideMonth;

  final FestivalOccurrence? festival;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = context.colors;

    // Sud and Vad are given different weight rather than different colour. The
    // fortnight is genuinely useful to see at a glance — it is half of how a
    // date is named — but colouring it would collide with today, selection and
    // festivals, which all already need colour here.
    final bool isVad = panchang != null && !panchang!.isSud;

    final Color dateColor = isSelected
        ? colors.onPrimary
        : isOutsideMonth
            ? colors.onSurfaceVariant.withValues(alpha: 0.38)
            : colors.onSurface;

    final Color tithiColor = isSelected
        ? colors.onPrimary.withValues(alpha: 0.86)
        : isOutsideMonth
            ? colors.onSurfaceVariant.withValues(alpha: 0.3)
            : isVad
                ? colors.onSurfaceVariant
                : AppColors.saffronDeep;

    return Semantics(
      selected: isSelected,
      button: true,
      label: _semanticLabel(),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.saffronDeep
                : isToday
                    ? AppColors.saffron.withValues(alpha: context.isDark ? 0.18 : 0.12)
                    : null,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: isToday && !isSelected
                ? Border.all(color: AppColors.saffron.withValues(alpha: 0.55))
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                '${date.day}',
                style: context.text.bodyMedium?.copyWith(
                  color: dateColor,
                  fontWeight: isToday || isSelected ? FontWeight.w700 : FontWeight.w500,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 1),
              // A fixed-height slot whether or not the tithi has arrived, so
              // cells do not resize as the month fills in and the grid does not
              // reflow under the user's finger.
              SizedBox(
                height: 15,
                child: panchang == null
                    ? null
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          panchang!.gridLabel,
                          style: AppTypography.gujarati(
                            scale: 1,
                            baseSize: 11,
                            color: tithiColor,
                          ).copyWith(
                            height: 1.1,
                            fontWeight: panchang!.tithiInPaksha == 15
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
              ),
              // Festival marker. A dot rather than a label: at this cell size
              // nothing readable fits, and the detail card below names it.
              SizedBox(
                height: 5,
                child: festival == null
                    ? null
                    : Center(
                        child: Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected ? colors.onPrimary : AppColors.gold,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Screen readers get the full name, not `12` — the whole point of the cell
  /// is the tithi, and "12" alone conveys none of it.
  String _semanticLabel() {
    final String gregorian = DateFormat('EEEE d MMMM y').format(date);
    final String tithi = panchang == null ? '' : ', ${panchang!.latinLabel}';
    final String marks = <String>[
      if (isToday) 'today',
      if (festival != null) festival!.festival.title,
    ].join(', ');
    return '$gregorian$tithi${marks.isEmpty ? '' : ', $marks'}';
  }
}

/// The header above the grid: which Gujarati month, and which Samvat year.
///
/// A Gregorian month almost always straddles two Gujarati ones, so this names
/// both when it must. Naming only the first would be wrong for the back half of
/// every grid.
class GujaratiMonthHeader extends StatelessWidget {
  const GujaratiMonthHeader({required this.month, super.key});

  final PanchangMonth month;

  @override
  Widget build(BuildContext context) {
    final List<PanchangDay> spans = month.monthSpans;

    if (spans.isEmpty) {
      // Nothing has loaded yet. The Gregorian month is still known, and saying
      // that is better than an empty bar that looks like a layout bug.
      return _Header(
        gujarati: DateFormat('MMMM y').format(month.yearMonth.firstDay),
        latin: 'Tithis loading…',
      );
    }

    final String gujaratiNames = spans
        .map((PanchangDay d) =>
            '${d.isAdhikaMonth ? 'અધિક ' : ''}${d.month?.gujarati ?? d.amantaMonthSanskrit}')
        .join(' · ');
    final String latinNames = spans
        .map((PanchangDay d) =>
            '${d.isAdhikaMonth ? 'Adhik ' : ''}${d.month?.latin ?? d.amantaMonthSanskrit}')
        .join(' · ');

    // The Samvat year is taken from the *last* span rather than the first, so
    // the grid containing Bestu Varas announces the year that is beginning
    // rather than the one that just ended.
    final int samvat = spans.last.gujaratiSamvat;

    return _Header(
      gujarati: '$gujaratiNames  ·  વિ.સં. ${gujaratiNumerals(samvat)}',
      latin: '$latinNames · Vikram Samvat $samvat',
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.gujarati, required this.latin});

  final String gujarati;
  final String latin;

  @override
  Widget build(BuildContext context) => Column(
        children: <Widget>[
          Text(
            gujarati,
            textAlign: TextAlign.center,
            style: AppTypography.gujarati(
              scale: 1,
              baseSize: 18,
              color: context.colors.onSurface,
            ).copyWith(height: 1.35, fontWeight: FontWeight.w600),
          ),
          Text(
            latin,
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(letterSpacing: 0.2),
          ),
        ],
      );
}

/// The panel below the grid: everything known about the selected day.
class PanchangDetailCard extends StatelessWidget {
  const PanchangDetailCard({
    required this.date,
    required this.panchang,
    required this.isToday,
    this.festival,
    super.key,
  });

  final DateTime date;
  final PanchangDay? panchang;
  final bool isToday;
  final FestivalOccurrence? festival;

  @override
  Widget build(BuildContext context) {
    final PanchangDay? day = panchang;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      DateFormat('EEEE, d MMMM y').format(date),
                      style: context.text.labelMedium?.copyWith(letterSpacing: 0.5),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    if (day != null) ...<Widget>[
                      Text(
                        day.gujaratiLabel,
                        style: AppTypography.gujarati(
                          scale: 1,
                          baseSize: 22,
                          color: context.colors.onSurface,
                        ).copyWith(height: 1.4, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        day.latinLabel,
                        style: context.text.bodyMedium?.copyWith(height: 1.4),
                      ),
                    ] else
                      Text(
                        'Tithi not available',
                        style: context.text.bodyMedium?.copyWith(
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                  ],
                ),
              ),
              if (isToday)
                const CountBadge(label: 'Today', color: AppColors.saffronDeep),
            ],
          ),

          if (day != null && day.isGujaratiNewYear) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            const _Highlight(
              emoji: '🪔',
              gujarati: 'બેસતું વર્ષ — નૂતન વર્ષાભિનંદન',
              latin: 'Bestu Varas — the Gujarati new year begins today.',
            ),
          ] else if (day != null && day.isPoonam) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            const _Highlight(
              emoji: '🌕',
              gujarati: 'પૂનમ',
              latin: 'Full moon.',
            ),
          ] else if (day != null && day.isAmas) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            const _Highlight(
              emoji: '🌑',
              gujarati: 'અમાસ',
              latin: 'New moon — the last day of the lunar month.',
            ),
          ],

          if (festival != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _Highlight(
              emoji: festival!.festival.emoji,
              gujarati: festival!.festival.sanskritTitle,
              latin: festival!.festival.title,
            ),
          ],

          if (day != null) ...<Widget>[
            const SizedBox(height: AppSpacing.lg),
            Divider(height: 1, color: context.colors.outline),
            const SizedBox(height: AppSpacing.md),
            _PanchangRows(day: day),
          ],
        ],
      ),
    );
  }
}

/// A named thing about the day — a festival, a full moon, the new year.
class _Highlight extends StatelessWidget {
  const _Highlight({required this.emoji, required this.gujarati, required this.latin});

  final String emoji;
  final String gujarati;
  final String latin;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.gold.withValues(alpha: context.isDark ? 0.14 : 0.11),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(emoji, style: const TextStyle(fontSize: 17)),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (gujarati.isNotEmpty)
                    Text(
                      gujarati,
                      style: AppTypography.gujarati(
                        scale: 1,
                        baseSize: 15,
                        color: context.colors.onSurface,
                      ).copyWith(height: 1.4, fontWeight: FontWeight.w600),
                    ),
                  Text(latin, style: context.text.bodySmall?.copyWith(height: 1.45)),
                ],
              ),
            ),
          ],
        ),
      );
}

/// The five limbs, plus sun and moon times.
class _PanchangRows extends StatelessWidget {
  const _PanchangRows({required this.day});

  final PanchangDay day;

  @override
  Widget build(BuildContext context) {
    final GujaratiName? nakshatra = day.nakshatra;
    final GujaratiName? ritu = day.ritu;

    return Column(
      children: <Widget>[
        _PanchangRow(
          label: 'Tithi',
          gujarati: '${day.paksha.gujarati} ${day.tithi?.gujarati ?? ''}'.trim(),
          latin: day.tithiSanskritName,
          trailing: _until(day.tithiEndsAt, day.date),
        ),
        _PanchangRow(
          label: 'Vaar',
          gujarati: gujaratiVaar(day.date).gujarati,
          latin: DateFormat('EEEE').format(day.date),
        ),
        if (nakshatra != null || day.nakshatraSanskritName.isNotEmpty)
          _PanchangRow(
            label: 'Nakshatra',
            gujarati: nakshatra?.gujarati ?? '',
            latin: nakshatra?.latin ?? day.nakshatraSanskritName,
            trailing: _until(day.nakshatraEndsAt, day.date),
          ),
        if (day.yogaName.isNotEmpty)
          _PanchangRow(label: 'Yoga', gujarati: '', latin: day.yogaName),
        if (day.karanaName.isNotEmpty)
          _PanchangRow(label: 'Karana', gujarati: '', latin: day.karanaName),
        if (ritu != null)
          _PanchangRow(label: 'Ritu', gujarati: ritu.gujarati, latin: ritu.latin),
        if (day.sunrise != null || day.sunset != null)
          _PanchangRow(
            label: 'Sun',
            gujarati: '',
            latin: '${_clock(day.sunrise)} — ${_clock(day.sunset)}',
          ),
        if (day.moonrise != null || day.moonset != null)
          _PanchangRow(
            label: 'Moon',
            gujarati: '',
            latin: '${_clock(day.moonrise)} — ${_clock(day.moonset)}',
          ),
        if (day.rahuKalam != null)
          _PanchangRow(
            label: 'Rahu kalam',
            gujarati: '',
            latin: '${_clock(day.rahuKalam!.start)} — ${_clock(day.rahuKalam!.end)}',
          ),
      ],
    );
  }

  static String _clock(DateTime? time) =>
      time == null ? '—' : DateFormat('HH:mm').format(time);

  /// `till 07:47`, or `till 00:13 next day` when the tithi runs past midnight.
  ///
  /// The qualifier is load-bearing, not a flourish. A tithi ending after
  /// midnight is the common case rather than the exception, and "till 00:13"
  /// unqualified reads as thirteen minutes past *this* morning — a tithi the
  /// user would take to be long expired when it in fact has most of a day to
  /// run. [PanchangDay] already folds the provider's `(+1d)` marker into the
  /// date, so the comparison below is against the day the panchang describes.
  static String? _until(DateTime? end, DateTime dayOfPanchang) {
    if (end == null) return null;
    final String clock = DateFormat('HH:mm').format(end);
    final DateTime endDay = DateTime(end.year, end.month, end.day);
    final DateTime base =
        DateTime(dayOfPanchang.year, dayOfPanchang.month, dayOfPanchang.day);
    return endDay.isAfter(base) ? 'till $clock next day' : 'till $clock';
  }
}

class _PanchangRow extends StatelessWidget {
  const _PanchangRow({
    required this.label,
    required this.gujarati,
    required this.latin,
    this.trailing,
  });

  final String label;
  final String gujarati;
  final String latin;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 94,
              child: Text(
                label,
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (gujarati.isNotEmpty)
                    Text(
                      gujarati,
                      style: AppTypography.gujarati(
                        scale: 1,
                        baseSize: 14.5,
                        color: context.colors.onSurface,
                      ).copyWith(height: 1.35),
                    ),
                  if (latin.isNotEmpty)
                    Text(
                      latin,
                      style: gujarati.isEmpty
                          ? context.text.bodyMedium?.copyWith(
                              color: context.colors.onSurface,
                              height: 1.35,
                            )
                          : context.text.bodySmall?.copyWith(height: 1.35),
                    ),
                  if (trailing != null)
                    Text(
                      trailing!,
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
}

/// The line under the calendar saying where these tithis are computed for.
///
/// Not a footnote. A tithi is evaluated at local sunrise, so the same morning
/// is a different tithi in Ahmedabad and in New Jersey — a calendar that does
/// not say which one it used is making a claim it cannot support. This is also
/// the only place the user can grant location or fall back to the default.
class PanchangPlaceBar extends StatelessWidget {
  const PanchangPlaceBar({
    required this.located,
    required this.onUseLocation,
    required this.onOpenSettings,
    super.key,
  });

  final LocatedPlace located;
  final VoidCallback onUseLocation;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final (String message, String? actionLabel, VoidCallback? action) = switch (
        located.source) {
      LocationSource.device || LocationSource.remembered => (
          'Tithis computed for your location, at local sunrise.',
          null,
          null,
        ),
      LocationSource.notRequested => (
          'Tithis computed for ${located.place.label} sunrise. '
              'A tithi turns at sunrise, so it can differ where you are.',
          'Use my location',
          onUseLocation,
        ),
      LocationSource.denied => (
          'Using ${located.place.label} sunrise — location is turned off for '
              'this app.',
          'Open settings',
          onOpenSettings,
        ),
      LocationSource.servicesDisabled => (
          'Using ${located.place.label} sunrise — location services are off.',
          'Try again',
          onUseLocation,
        ),
    };

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(
          located.isFallback
              ? Icons.location_off_outlined
              : Icons.location_on_outlined,
          size: 15,
          color: context.colors.onSurfaceVariant,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(message, style: context.text.bodySmall?.copyWith(height: 1.5)),
              if (actionLabel != null)
                TextButton(
                  onPressed: action,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(actionLabel),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
