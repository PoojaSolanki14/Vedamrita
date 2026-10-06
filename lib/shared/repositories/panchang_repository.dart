import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../core/constants/firestore_paths.dart';
import '../../core/helpers/logger.dart';
import '../../core/services/local_storage_service.dart';
import '../models/panchang_model.dart';

/// Fetches panchang days and remembers them forever.
///
/// ## The shape of the problem
///
/// The provider answers one day per request. A month grid therefore costs
/// around thirty of them, which forces three decisions:
///
/// * **Cache permanently, not with a TTL.** The panchang for a past date and a
///   fixed place is a fact about the solar system; it does not go stale. Every
///   month is paid for once per device, and revisiting one is free and offline.
/// * **Emit partially.** [monthStream] yields a [PanchangMonth] as days land
///   rather than once at the end, so the grid fills in instead of blocking on a
///   spinner, and a failure halfway through still leaves half a month on screen.
/// * **Throttle.** The endpoint allows 60 requests a minute. Swiping through
///   three uncached months would breach that in seconds, so requests go out in
///   small concurrent batches and a 429 backs off rather than failing the month.
class PanchangRepository {
  PanchangRepository({required this._storage, Dio? client})
      : _dio = client ?? _defaultClient();

  final LocalStorageService _storage;
  final Dio _dio;

  /// The public panchang service. No key, no account — which is the reason it
  /// was chosen over the several providers that are better documented: a key
  /// in a shipped app binary is a key that is already public, and adding a
  /// sign-up to a calendar screen was not worth the accuracy it would buy.
  static const String _baseUrl =
      'https://jagannatha-hora-359167915530.europe-west1.run.app';

  /// How many requests are in flight at once.
  ///
  /// Four, against a documented ceiling of sixty a minute. A full uncached
  /// month lands in roughly eight seconds, and the headroom is what lets a user
  /// swipe forward twice without tripping the limit.
  static const int _concurrency = 4;

  static Dio _defaultClient() => Dio(
        BaseOptions(
          baseUrl: _baseUrl,
          connectTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 20),
          contentType: Headers.jsonContentType,
          // 4xx and 5xx are handled as data below rather than thrown, so one
          // failed day never takes down the month it belongs to.
          validateStatus: (int? _) => true,
        ),
      );

  // -------------------------------------------------------------------------
  // Cache
  // -------------------------------------------------------------------------

  /// `2026-09-12@23.02,72.57` — the day *and* the place.
  ///
  /// The place belongs in the key because the tithi depends on it. Keying by
  /// date alone would serve a traveller the tithi for the city they left, which
  /// is the one error this feature exists to avoid.
  String _key(DateTime date, PanchangPlace place) {
    final String iso = '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    return '$iso@${place.cacheKey}';
  }

  PanchangDay? _cached(DateTime date, PanchangPlace place) {
    final Map<String, dynamic>? raw =
        _storage.get(HiveBoxes.panchang, _key(date, place));
    if (raw == null) return null;
    try {
      return PanchangDay.fromApi(raw, date);
    } on Object catch (error) {
      Log.w('Cached panchang for ${_key(date, place)} unreadable ($error)');
      return null;
    }
  }

  // -------------------------------------------------------------------------
  // One day
  // -------------------------------------------------------------------------

  /// One day's panchang, from cache when present.
  ///
  /// Returns null when it is not cached and cannot be fetched. Null is the
  /// supported "we do not know" state that the grid renders as a blank tithe
  /// line — never a thrown error, because one unknown day is not a broken
  /// calendar.
  Future<PanchangDay?> day(DateTime date, PanchangPlace place) async {
    final PanchangDay? hit = _cached(date, place);
    if (hit != null) return hit;
    return _fetch(date, place);
  }

  /// The cached day, without touching the network. Safe to call synchronously
  /// from a build.
  PanchangDay? cachedDay(DateTime date, PanchangPlace place) =>
      _cached(date, place);

  Future<PanchangDay?> _fetch(DateTime date, PanchangPlace place) async {
    // The UTC offset is read for *this date at noon*, not for today. A user in
    // a DST-observing zone looking at a month that straddles the changeover
    // would otherwise get one half of it computed against the wrong offset,
    // moving sunrise by an hour and, on a borderline morning, the tithi with it.
    final double timezone = DateTime(date.year, date.month, date.day, 12)
            .timeZoneOffset
            .inMinutes /
        60.0;

    try {
      final Response<dynamic> response = await _dio.post<dynamic>(
        '/panchang',
        data: <String, dynamic>{
          'date': _key(date, place).split('@').first,
          'latitude': place.latitude,
          'longitude': place.longitude,
          'timezone': timezone,
          'place': place.label,
        },
      );

      if (response.statusCode == 429) throw const _RateLimited();

      if (response.statusCode != 200 || response.data is! Map) {
        Log.w('Panchang ${_key(date, place)} → HTTP ${response.statusCode}');
        return null;
      }

      final Map<String, dynamic> body =
          (response.data as Map<dynamic, dynamic>).cast<String, dynamic>();
      final Object? inner = body['panchang'];
      if (inner is! Map) return null;

      final Map<String, dynamic> payload = inner.cast<String, dynamic>();
      final PanchangDay parsed = PanchangDay.fromApi(payload, date);

      // Cached as the API's own payload rather than the parsed model's, so the
      // cache stays readable by the same parser and a later model change can
      // reinterpret old records instead of discarding them.
      unawaited(_storage.put(HiveBoxes.panchang, _key(date, place), payload));
      return parsed;
    } on _RateLimited {
      rethrow;
    } on Object catch (error) {
      Log.w('Panchang ${_key(date, place)} failed ($error)');
      return null;
    }
  }

  // -------------------------------------------------------------------------
  // A month
  // -------------------------------------------------------------------------

  /// Emits the month as it fills in.
  ///
  /// The first event is always synchronous-ish and cache-only, so a month that
  /// has been opened before paints complete and offline with no request at all.
  /// Subsequent events add days in batches. The final event has
  /// [PanchangMonth.isComplete] set, whether or not every day resolved.
  Stream<PanchangMonth> monthStream(
    YearMonth yearMonth,
    PanchangPlace place,
  ) async* {
    final Map<int, PanchangDay> resolved = <int, PanchangDay>{};
    final List<DateTime> missing = <DateTime>[];

    for (final DateTime date in yearMonth.days) {
      final PanchangDay? hit = _cached(date, place);
      if (hit != null) {
        resolved[date.day] = hit;
      } else {
        missing.add(date);
      }
    }

    yield PanchangMonth(
      yearMonth: yearMonth,
      place: place,
      days: Map<int, PanchangDay>.unmodifiable(resolved),
      isComplete: missing.isEmpty,
    );

    if (missing.isEmpty) return;

    String? failure;

    for (int start = 0; start < missing.length; start += _concurrency) {
      final List<DateTime> batch =
          missing.sublist(start, (start + _concurrency).clamp(0, missing.length));

      List<PanchangDay?> results;
      try {
        results = await Future.wait(
          batch.map((DateTime date) => _fetch(date, place)),
        );
      } on _RateLimited {
        // Back off once and retry the same batch. A single pause is enough for
        // a per-minute window that is only ever breached by fast swiping; a
        // second failure means something else is wrong and the month settles
        // for what it has rather than looping.
        await Future<void>.delayed(const Duration(seconds: 5));
        try {
          results = await Future.wait(
            batch.map((DateTime date) => _fetch(date, place)),
          );
        } on Object {
          failure = 'The panchang service is busy. Some days are missing.';
          break;
        }
      } on Object catch (error) {
        Log.w('Panchang batch failed ($error)');
        failure = 'Some days could not be loaded.';
        break;
      }

      for (final PanchangDay? day in results) {
        if (day != null) resolved[day.date.day] = day;
      }

      yield PanchangMonth(
        yearMonth: yearMonth,
        place: place,
        days: Map<int, PanchangDay>.unmodifiable(resolved),
      );
    }

    if (failure == null && resolved.length < yearMonth.dayCount) {
      failure = resolved.isEmpty
          ? 'The panchang could not be loaded. Check your connection.'
          : 'Some days could not be loaded.';
    }

    yield PanchangMonth(
      yearMonth: yearMonth,
      place: place,
      days: Map<int, PanchangDay>.unmodifiable(resolved),
      isComplete: true,
      failureMessage: failure,
    );
  }

  // -------------------------------------------------------------------------
  // Ekadashi search
  // -------------------------------------------------------------------------

  /// The next [count] Ekadashi (Agiyaras) dates on or after [from].
  ///
  /// ## Why this is a search and not a scan
  ///
  /// Ekadashi falls twice a lunar month, so six months of them is twelve dates
  /// spread over ~180 days. Fetching every one of those days to find twelve
  /// would be 180 requests against an endpoint that allows 60 a minute — for a
  /// feature the user experiences as a single switch.
  ///
  /// A tithi advances by almost exactly one per day, so the distance in tithis
  /// to the next Ekadashi is a very good estimate of the distance in days. The
  /// loop below jumps that estimate *minus two* — deliberately landing short —
  /// and then walks the last few days one at a time. Undershooting is what
  /// makes it safe: a jump that overshot would sail past the target and only
  /// rediscover it a fortnight later.
  ///
  /// Cost is about four requests per Ekadashi rather than fifteen, and every
  /// one is cached, so a second call the same month is free.
  ///
  /// ## Kshaya fortnights
  ///
  /// The ordinary rule — the day whose sunrise the eleventh tithi is running at
  /// — has no answer in a fortnight where that tithi begins after one sunrise
  /// and ends before the next. It happens once or twice a year, and it happened
  /// to Prabodhini Ekadashi in November 2026, one of the most widely kept of
  /// them. Returning nothing there would have been a silent and very visible
  /// failure.
  ///
  /// So the walk also watches for the signature: two consecutive days whose
  /// sunrise tithis are 10 and then 12, with 11 nowhere. The fast is kept on
  /// that second morning, and the date is returned with [EkadashiDate.isKshaya]
  /// set. Detecting it is only possible because the final approach steps one
  /// day at a time — a jump would land on one side or the other and see an
  /// ordinary Dwadashi.
  Future<List<EkadashiDate>> nextEkadashiDates(
    DateTime from,
    int count,
    PanchangPlace place,
  ) async {
    if (count <= 0) return const <EkadashiDate>[];

    final List<EkadashiDate> found = <EkadashiDate>[];
    DateTime cursor = DateTime(from.year, from.month, from.day);

    /// The previous day's in-paksha tithi, but *only* when that day was the
    /// immediately preceding one. Reset on every jump, because the kshaya test
    /// is meaningless across a gap.
    int? previousTithi;

    // A hard request budget. Without one a run of failed fetches — offline, or
    // a rate limit that does not clear — would step forward a day at a time
    // forever, issuing hundreds of requests for a switch flipped once.
    int budget = count * 10 + 30;

    while (found.length < count && budget > 0) {
      budget--;

      final PanchangDay? day = await this.day(cursor, place);
      if (day == null) {
        // Unknown day. Step one and keep going rather than abandoning the whole
        // schedule for one unreachable date, but drop the kshaya context — a
        // missing day means the pair is no longer known to be consecutive.
        cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
        previousTithi = null;
        continue;
      }

      final int tithi = day.tithiInPaksha;

      if (tithi == _ekadashiTithi) {
        found.add(EkadashiDate(date: cursor));
        // The next Ekadashi is a fortnight away. Jumping most of that is safe
        // and stops the same date being matched twice.
        cursor = DateTime(cursor.year, cursor.month, cursor.day + 12);
        previousTithi = null;
        continue;
      }

      // Dashami yesterday, Dwadashi today, no Ekadashi in between.
      if (tithi == _ekadashiTithi + 1 && previousTithi == _ekadashiTithi - 1) {
        found.add(EkadashiDate(date: cursor, isKshaya: true));
        cursor = DateTime(cursor.year, cursor.month, cursor.day + 12);
        previousTithi = null;
        continue;
      }

      final int step = daysToNextEkadashi(day.tithiNumber);
      cursor = DateTime(cursor.year, cursor.month, cursor.day + step);
      // Only a single-day step leaves the next reading adjacent to this one.
      previousTithi = step == 1 ? tithi : null;
    }

    return List<EkadashiDate>.unmodifiable(found);
  }

  /// The eleventh of either fortnight.
  static const int _ekadashiTithi = 11;

  /// How far to jump from a day whose whole-month tithi index is [tithiNumber].
  ///
  /// Ekadashi is index 11 in the bright fortnight and 26 in the dark one. Dart's
  /// `%` returns a non-negative result for a positive divisor, so the wrap needs
  /// no branch.
  ///
  /// Within four tithis of the target it steps one day at a time. Further out it
  /// jumps to two short of the estimate. Both halves exist to guarantee the
  /// cursor approaches from below — see the class doc on why overshooting is the
  /// expensive mistake — and the one-day approach is also what makes the kshaya
  /// pair visible.
  @visibleForTesting
  static int daysToNextEkadashi(int tithiNumber) {
    final int toShukla = (11 - tithiNumber) % 30;
    final int toKrishna = (26 - tithiNumber) % 30;

    final int distance = math.min(
      toShukla == 0 ? 30 : toShukla,
      toKrishna == 0 ? 30 : toKrishna,
    );

    return distance <= 4 ? 1 : distance - 2;
  }

  /// Drops every cached day. Called when the user changes location, since every
  /// key in the box is scoped to the place it was computed for and the old ones
  /// can never be hit again.
  Future<void> clearCache() => _storage.clearBox(HiveBoxes.panchang);

  void dispose() => _dio.close(force: true);
}

/// Thrown internally on HTTP 429 so the batch loop can tell "slow down" apart
/// from "this day is unavailable".
class _RateLimited implements Exception {
  const _RateLimited();
}
