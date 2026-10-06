import 'package:intl/intl.dart';

/// Presentation-layer formatting helpers.
abstract final class Formatters {
  /// `03:47` / `1:03:47` — used by the audio player.
  static String duration(Duration d) {
    final int hours = d.inHours;
    final String mm = (d.inMinutes % 60).toString().padLeft(hours > 0 ? 2 : 1, '0');
    final String ss = (d.inSeconds % 60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  }

  /// Compact reading-time summary for the profile screen: `4h 12m`, `18m`.
  static String readingTime(int totalSeconds) {
    if (totalSeconds < 60) return '${totalSeconds}s';
    final int minutes = totalSeconds ~/ 60;
    if (minutes < 60) return '${minutes}m';
    final int hours = minutes ~/ 60;
    final int remainder = minutes % 60;
    return remainder == 0 ? '${hours}h' : '${hours}h ${remainder}m';
  }

  /// `Just now`, `12 min ago`, `Yesterday`, `12 Mar`.
  static String relativeDate(DateTime time, {DateTime? now}) {
    final DateTime reference = now ?? DateTime.now();
    final Duration diff = reference.difference(time);

    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24 && reference.day == time.day) {
      return '${diff.inHours} hr ago';
    }
    if (diff.inDays < 2) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    if (reference.year == time.year) return DateFormat('d MMM').format(time);
    return DateFormat('d MMM y').format(time);
  }

  /// `Monday, 12 March` — the Home screen date line.
  static String longDate(DateTime date) => DateFormat('EEEE, d MMMM').format(date);

  /// `Sep` — the month under a day number, as a printed calendar sets it.
  static String shortMonth(DateTime date) => DateFormat('MMM').format(date);

  /// `1.2K`, `18` — used for counts in the profile statistics.
  static String compactCount(int value) => NumberFormat.compact().format(value);

  /// `15 Feb`, or `15 Feb 2027` when it is not the current year.
  ///
  /// The year is shown only when it is doing work. A festival list that reads
  /// "6 Mar 2027" for everything in January is noise; one that reads "6 Mar"
  /// until December and then "9 Dec 2027" tells the reader something.
  static String festivalDate(DateTime date, {DateTime? now}) {
    final DateTime reference = now ?? DateTime.now();
    return reference.year == date.year
        ? DateFormat('d MMM').format(date)
        : DateFormat('d MMM y').format(date);
  }

  /// `11–19 Oct`, `28 Sep – 6 Oct`, or a single date when the span is one day.
  ///
  /// Collapses the month when both ends share it, which is the common case for
  /// Navratri and Diwali and reads far better than repeating it.
  static String festivalRange(DateTime start, DateTime end, {DateTime? now}) {
    if (!end.isAfter(start)) return festivalDate(start, now: now);

    if (start.month == end.month && start.year == end.year) {
      return '${DateFormat('d').format(start)}–${festivalDate(end, now: now)}';
    }
    return '${DateFormat('d MMM').format(start)} – ${festivalDate(end, now: now)}';
  }

  /// Yields a deterministic index in `[0, length)` that changes once per
  /// calendar day. Backs "Today's Shloka" and "Daily Quote" so every user sees
  /// the same verse on the same day, with no server round-trip.
  static int dailyIndex(DateTime date, int length) {
    if (length <= 0) return 0;
    final int dayNumber = DateTime.utc(date.year, date.month, date.day)
            .difference(DateTime.utc(2024))
            .inDays &
        0x7FFFFFFF;
    return dayNumber % length;
  }
}
