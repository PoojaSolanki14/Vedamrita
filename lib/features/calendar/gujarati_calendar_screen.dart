import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_dimens.dart';
import '../../shared/models/festival_model.dart';
import '../../shared/models/panchang_model.dart';
import '../../shared/providers/festival_providers.dart';
import '../../shared/providers/panchang_providers.dart';
import '../shell/app_shell.dart';
import 'calendar_widgets.dart';

/// The Gujarati calendar — ગુજરાતી પંચાંગ.
///
/// ## What it is for
///
/// One question, asked constantly in a Gujarati household and answerable
/// nowhere else in this app: *what tithi is it?* Everything on the screen
/// serves that — the grid answers it for a whole month at a glance, the detail
/// card answers it completely for one day.
///
/// ## Why the grid is Gregorian
///
/// A purely lunar grid, one row per paksha, is how a printed panchang is laid
/// out and it was the obvious first shape. It is wrong for a phone: the user
/// already knows today's Gregorian date and knows the date of the thing they
/// are planning around, and a grid they cannot locate either in is a grid they
/// cannot use. So the frame is the familiar month and the tithi is what is
/// written *into* it — which is also, not coincidentally, how every Gujarati
/// wall calendar actually prints.
///
/// ## Why months are a PageView
///
/// Swiping is how a calendar is browsed, and it lets each month be its own
/// provider — so swiping back to a month already seen is instant and offline,
/// while a new one streams in. See [panchangMonthProvider].
class GujaratiCalendarScreen extends ConsumerStatefulWidget {
  const GujaratiCalendarScreen({super.key});

  @override
  ConsumerState<GujaratiCalendarScreen> createState() =>
      _GujaratiCalendarScreenState();
}

class _GujaratiCalendarScreenState extends ConsumerState<GujaratiCalendarScreen> {
  /// Months are addressed by their [YearMonth.ordinal], offset so that today's
  /// month sits in the middle of the page range. The offset exists because a
  /// PageView cannot have a negative page, and the user must be able to swipe
  /// backwards as far as forwards.
  late final int _initialOrdinal;
  late final PageController _controller;
  late YearMonth _visibleMonth;

  /// Roughly a century either way. Not unbounded: each page builds a provider,
  /// and an infinite range makes "jump to today" arithmetic that can silently
  /// overflow rather than a clamp.
  static const int _pageRadius = 1200;

  @override
  void initState() {
    super.initState();
    final DateTime today = ref.read(todayProvider);
    _visibleMonth = YearMonth.of(today);
    _initialOrdinal = _visibleMonth.ordinal;
    _controller = PageController(initialPage: _pageRadius);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  YearMonth _monthForPage(int page) =>
      YearMonth.fromOrdinal(_initialOrdinal + (page - _pageRadius));

  void _jumpToToday() {
    final DateTime today = ref.read(todayProvider);
    ref.read(selectedCalendarDayProvider.notifier).select(today);
    _controller.animateToPage(
      _pageRadius + (YearMonth.of(today).ordinal - _initialOrdinal),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final DateTime today = ref.watch(todayProvider);
    final DateTime selected = ref.watch(selectedCalendarDayProvider);
    final LocatedPlace located = ref.watch(panchangLocationProvider);

    final bool isOnCurrentMonth = _visibleMonth == YearMonth.of(today);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gujarati Calendar'),
        actions: <Widget>[
          if (!isOnCurrentMonth)
            TextButton(
              onPressed: _jumpToToday,
              child: const Text('Today'),
            ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.only(bottom: shellScrollPadding(context).bottom),
          children: <Widget>[
            _MonthNavigator(
              month: _visibleMonth,
              onPrevious: () => _controller.previousPage(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOut,
              ),
              onNext: () => _controller.nextPage(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOut,
              ),
            ),

            // A fixed height, not a shrink-wrap. A PageView cannot size itself
            // to its children, and letting each month pick its own height would
            // make the page jump as a 5-row month slides past a 6-row one.
            SizedBox(
              height: _gridHeight(context),
              child: PageView.builder(
                controller: _controller,
                itemCount: _pageRadius * 2,
                onPageChanged: (int page) =>
                    setState(() => _visibleMonth = _monthForPage(page)),
                itemBuilder: (BuildContext context, int page) =>
                    _MonthPage(yearMonth: _monthForPage(page), today: today),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageH,
                AppSpacing.lg,
                AppSpacing.pageH,
                0,
              ),
              child: _SelectedDayPanel(date: selected, today: today),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageH,
                AppSpacing.lg,
                AppSpacing.pageH,
                AppSpacing.sm,
              ),
              child: PanchangPlaceBar(
                located: located,
                onUseLocation: () =>
                    ref.read(panchangLocationProvider.notifier).requestPermission(),
                onOpenSettings: () =>
                    ref.read(locationServiceProvider).openSettings(),
              ),
            ),

            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
              child: _PanchangSourceNote(),
            ),
          ],
        ),
      ),
    );
  }

  /// Six rows of cells plus the weekday header.
  ///
  /// Always six, even for a month that fits in five. A grid that changes height
  /// between months makes the detail card below it jump on every swipe, which
  /// is far more distracting than one empty row.
  double _gridHeight(BuildContext context) {
    final double cellWidth = (context.screenWidth - AppSpacing.pageH * 2) / 7;
    final double cellHeight = (cellWidth * 1.06).clamp(46.0, 66.0);
    return cellHeight * 6 + 58;
  }
}

/// The month title with its arrows.
class _MonthNavigator extends StatelessWidget {
  const _MonthNavigator({
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });

  final YearMonth month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.xs,
        ),
        child: Row(
          children: <Widget>[
            IconButton(
              onPressed: onPrevious,
              icon: const Icon(Icons.chevron_left_rounded),
              tooltip: 'Previous month',
            ),
            Expanded(
              child: Text(
                DateFormat('MMMM y').format(month.firstDay),
                textAlign: TextAlign.center,
                style: context.text.titleMedium,
              ),
            ),
            IconButton(
              onPressed: onNext,
              icon: const Icon(Icons.chevron_right_rounded),
              tooltip: 'Next month',
            ),
          ],
        ),
      );
}

/// One month's grid.
class _MonthPage extends ConsumerWidget {
  const _MonthPage({required this.yearMonth, required this.today});

  final YearMonth yearMonth;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<PanchangMonth> async =
        ref.watch(panchangMonthProvider(yearMonth));
    final DateTime selected = ref.watch(selectedCalendarDayProvider);

    // `valueOrNull` rather than `when`: the stream re-enters loading between
    // batches, and branching on that would blank a grid that is half full. The
    // partial month is the value, and the absence of one is the only real
    // loading state.
    final PanchangMonth month = async.value ??
        PanchangMonth(
          yearMonth: yearMonth,
          place: ref.watch(panchangLocationProvider).place,
          days: const <int, PanchangDay>{},
        );

    final Map<int, FestivalOccurrence> festivals =
        ref.watch(festivalsByDayProvider(yearMonth));

    // How many blanks precede the 1st. `weekday` is 1 for Monday and 7 for
    // Sunday; `% 7` maps Sunday to 0, which is the grid's first column.
    final int leadingBlanks = yearMonth.firstDay.weekday % 7;
    final DateTime gridStart =
        yearMonth.firstDay.subtract(Duration(days: leadingBlanks));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
      child: Column(
        children: <Widget>[
          GujaratiMonthHeader(month: month),
          const SizedBox(height: AppSpacing.sm),
          const CalendarWeekHeader(),
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: 42,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                childAspectRatio: 0.94,
              ),
              itemBuilder: (BuildContext context, int index) {
                // Adding days to a DateTime rather than `Duration(days: n)`:
                // across a DST changeover a duration shifts the clock and can
                // land on the previous day at 23:00.
                final DateTime date = DateTime(
                  gridStart.year,
                  gridStart.month,
                  gridStart.day + index,
                );
                final bool inMonth =
                    date.month == yearMonth.month && date.year == yearMonth.year;

                return CalendarDayCell(
                  date: date,
                  // Only this month's days have panchang here. A trailing day
                  // belongs to the next month's provider, and reaching across
                  // for it would fetch a second month to fill six cells.
                  panchang: inMonth ? month.days[date.day] : null,
                  isToday: _isSameDay(date, today),
                  isSelected: _isSameDay(date, selected),
                  isOutsideMonth: !inMonth,
                  festival: inMonth ? festivals[date.day] : null,
                  onTap: () {
                    ref.read(selectedCalendarDayProvider.notifier).select(date);
                  },
                );
              },
            ),
          ),
          if (month.failureMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: _GapNotice(
                message: month.failureMessage!,
                onRetry: () => ref.invalidate(panchangMonthProvider(yearMonth)),
              ),
            ),
        ],
      ),
    );
  }
}

/// The detail card for whichever day is selected.
///
/// A widget of its own so that selecting a day rebuilds this and not the grid —
/// which matters because the grid is six rows of animated cells and the card is
/// one.
class _SelectedDayPanel extends ConsumerWidget {
  const _SelectedDayPanel({required this.date, required this.today});

  final DateTime date;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final YearMonth month = YearMonth.of(date);
    final PanchangDay? day =
        ref.watch(panchangMonthProvider(month)).value?.dayOf(date);
    final FestivalOccurrence? festival =
        ref.watch(festivalsByDayProvider(month))[date.day];

    return PanchangDetailCard(
      date: date,
      panchang: day,
      isToday: _isSameDay(date, today),
      festival: festival,
    ).animate(key: ValueKey<String>('$date')).fadeIn(duration: 220.ms);
  }
}

/// Shown under a grid that could not be filled completely.
class _GapNotice extends StatelessWidget {
  const _GapNotice({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Row(
        children: <Widget>[
          Icon(Icons.cloud_off_rounded, size: 14, color: context.colors.onSurfaceVariant),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: context.text.bodySmall?.copyWith(fontSize: 11.5),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 30),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Retry'),
          ),
        ],
      );
}

/// The standing note about where these tithis come from.
///
/// The same principle as `FestivalDatesNote`, and for the same reason: panchangs
/// differ by tradition, and an app that presents one reading as *the* reading is
/// overclaiming. The specific disclosures here are the ones that actually move a
/// date — the Amanta/Purnimanta split and the sunrise rule.
class _PanchangSourceNote extends StatelessWidget {
  const _PanchangSourceNote();

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            Icons.info_outline_rounded,
            size: 15,
            color: context.colors.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Months follow the Amanta reckoning Gujarat keeps, so Vad runs to '
              'Amas and the next month begins. Each day shows the tithi at '
              'sunrise; a tithi that turns later in the day is named in the '
              'card above. Your family\'s panchang is the one that counts.',
              style: context.text.bodySmall?.copyWith(height: 1.55),
            ),
          ),
        ],
      );
}

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
