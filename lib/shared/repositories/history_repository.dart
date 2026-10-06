import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/helpers/logger.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/firebase_service.dart';
import '../../core/services/local_storage_service.dart';
import '../models/content_model.dart';
import '../models/daily_activity.dart';
import '../models/reading_history_model.dart';
import '../models/user_model.dart';
import 'syncable.dart';

/// Reading history — the data behind "Continue Reading", "Recently Viewed" and
/// the reading-time statistic.
///
/// Like favourites, this is local-first: history is written on every open and
/// on every scroll milestone, which would be far too chatty to send straight
/// to Firestore. Records accumulate locally and are flushed in batches.
class HistoryRepository implements Syncable {
  HistoryRepository({
    required this._storage,
    required this._firebase,
    required this._connectivity,
  });

  final LocalStorageService _storage;
  final FirebaseService _firebase;
  final ConnectivityService _connectivity;

  Stream<void> watch() => _storage.watch(HiveBoxes.history).map((_) {});

  // ---------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------

  /// Every entry, most recently read first.
  List<ReadingHistoryEntry> getAll() {
    final List<ReadingHistoryEntry> entries = <ReadingHistoryEntry>[];

    for (final Map<String, dynamic> json in _storage.getAll(HiveBoxes.history)) {
      try {
        entries.add(ReadingHistoryEntry.fromJson(json));
      } on Object catch (error) {
        Log.w('Skipping malformed history entry: $error');
      }
    }

    entries.sort(
      (ReadingHistoryEntry a, ReadingHistoryEntry b) => b.lastReadAt.compareTo(a.lastReadAt),
    );
    return entries;
  }

  /// The most recent N entries, for the Home screen's "Recently Viewed" rail.
  List<ReadingHistoryEntry> getRecent({int limit = AppConstants.recentlyViewedLimit}) {
    final List<ReadingHistoryEntry> all = getAll();
    return all.length <= limit ? all : all.sublist(0, limit);
  }

  /// The shloka to resume.
  ///
  /// Deliberately the most recent *unfinished* entry, not simply the most
  /// recent one — offering to "continue" something the user already read to the
  /// end is noise. Returns null when everything recent is complete, and the
  /// Home screen then hides the card entirely rather than showing an empty one.
  ReadingHistoryEntry? getContinueReading() {
    for (final ReadingHistoryEntry entry in getAll()) {
      if (!entry.isComplete) return entry;
    }
    return null;
  }

  ReadingHistoryEntry? getEntry(String contentId) {
    final Map<String, dynamic>? json = _storage.get(HiveBoxes.history, contentId);
    if (json == null) return null;
    try {
      return ReadingHistoryEntry.fromJson(json);
    } on Object {
      return null;
    }
  }

  /// Total seconds spent reading, across all content.
  int get totalReadingSeconds {
    int total = 0;
    for (final ReadingHistoryEntry entry in getAll()) {
      total += entry.secondsRead;
    }
    return total;
  }

  int get itemsReadCount => getAll().where((ReadingHistoryEntry e) => e.isComplete).length;

  /// Distinct calendar days on which something was read — the "days active"
  /// statistic on the profile.
  int get activeDayCount => getAll()
      .map((ReadingHistoryEntry e) =>
          DateTime(e.lastReadAt.year, e.lastReadAt.month, e.lastReadAt.day))
      .toSet()
      .length;

  // ---------------------------------------------------------------------
  // Daily activity
  // ---------------------------------------------------------------------

  /// All per-day records, keyed `yyyy-MM-dd`, this device's own reading summed
  /// with every other device's.
  ///
  /// The two live in separate boxes and are only ever added here. Merging them
  /// on write would make the local record unreportable — this device could no
  /// longer tell which of the seconds in it were its own, and every sync would
  /// re-upload the total as if it had read it all again.
  Map<String, DailyActivity> dailyActivityByKey() {
    final Map<String, DailyActivity> result = <String, DailyActivity>{};

    for (final Map<String, dynamic> json in _storage.getAll(HiveBoxes.dailyActivity)) {
      try {
        final DailyActivity day = DailyActivity.fromJson(json);
        result[day.key] = day;
      } on Object catch (error) {
        Log.w('Skipping malformed daily activity record: $error');
      }
    }

    for (final String key in _storage.keys(HiveBoxes.remoteActivity)) {
      final Map<String, dynamic>? devices =
          _storage.get(HiveBoxes.remoteActivity, key);
      if (devices == null) continue;

      final DateTime date = DateTime.tryParse(key) ?? DailyActivity.dayOf(DateTime.now());

      result[key] = DailyActivity.sumAcrossDevices(
        own: result[key] ?? DailyActivity(date: date),
        others: devices.values,
      );
    }

    return result;
  }

  /// A gap-filled window of the last [length] days.
  ActivityWindow activityWindow({int length = 14, DateTime? endingOn}) =>
      ActivityWindow.build(
        byKey: dailyActivityByKey(),
        length: length,
        endingOn: endingOn,
      );

  /// Reading time grouped by category, busiest first.
  ///
  /// Derived from the history entries rather than stored separately: history
  /// already carries `categoryId` and `secondsRead`, and a second source of
  /// truth would inevitably disagree with the first.
  List<CategoryActivity> categoryBreakdown({
    required Map<String, String> titles,
    required Map<String, String> emojis,
    int limit = 5,
  }) {
    final Map<String, int> seconds = <String, int>{};
    final Map<String, int> counts = <String, int>{};

    for (final ReadingHistoryEntry entry in getAll()) {
      if (entry.categoryId.isEmpty) continue;
      seconds[entry.categoryId] = (seconds[entry.categoryId] ?? 0) + entry.secondsRead;
      counts[entry.categoryId] = (counts[entry.categoryId] ?? 0) + 1;
    }

    final List<CategoryActivity> all = seconds.entries
        .map(
          (MapEntry<String, int> e) => CategoryActivity(
            categoryId: e.key,
            title: titles[e.key] ?? e.key,
            emoji: emojis[e.key] ?? '🕉',
            seconds: e.value,
            items: counts[e.key] ?? 0,
          ),
        )
        .toList()
      ..sort((CategoryActivity a, CategoryActivity b) {
        final int bySeconds = b.seconds.compareTo(a.seconds);
        // Ties broken by item count, then title, so the order is stable across
        // rebuilds rather than reshuffling on every frame.
        if (bySeconds != 0) return bySeconds;
        final int byItems = b.items.compareTo(a.items);
        return byItems != 0 ? byItems : a.title.compareTo(b.title);
      });

    return all.length <= limit ? all : all.sublist(0, limit);
  }

  /// Adds [seconds] and the given counters to today's record.
  Future<void> _recordDailyActivity({
    int seconds = 0,
    int opens = 0,
    int completions = 0,
  }) async {
    final DateTime today = DailyActivity.dayOf(DateTime.now());
    final String key = DailyActivity.keyFor(today);

    final Map<String, dynamic>? existing = _storage.get(HiveBoxes.dailyActivity, key);
    DailyActivity day = DailyActivity(date: today);

    if (existing != null) {
      try {
        day = DailyActivity.fromJson(existing);
      } on Object {
        // A corrupt record is replaced rather than allowed to block today's
        // tracking entirely.
      }
    }

    await _storage.put(
      HiveBoxes.dailyActivity,
      key,
      day
          .copyWith(
            seconds: day.seconds + seconds,
            opens: day.opens + opens,
            completions: day.completions + completions,
          )
          .toJson(),
    );

    await _markActivityDayPending(key);
  }

  /// Records that a day's own-device figures have moved on since the server
  /// last heard them.
  Future<void> _markActivityDayPending(String dateKey) async {
    final List<String> pending = _storage.getStringList(PrefKeys.activityPendingDays);
    if (pending.contains(dateKey)) return;
    await _storage.setStringList(
      PrefKeys.activityPendingDays,
      <String>[...pending, dateKey],
    );
  }

  /// Caps the daily-activity box to roughly two years.
  ///
  /// The dashboard never looks back further, and an uncapped box on a device
  /// used daily for a decade is pure waste.
  Future<void> _trimDailyActivity() async {
    const int keepDays = 730;
    final List<String> keys = _storage.keys(HiveBoxes.dailyActivity)..sort();
    if (keys.length <= keepDays) return;

    await _storage.deleteAll(
      HiveBoxes.dailyActivity,
      keys.sublist(0, keys.length - keepDays),
    );
  }

  // ---------------------------------------------------------------------
  // Mutations
  // ---------------------------------------------------------------------

  /// Records that the user opened [content].
  Future<void> recordOpen(ContentModel content, {required AppUser user}) async {
    final ReadingHistoryEntry? existing = getEntry(content.id);

    final ReadingHistoryEntry entry = existing == null
        ? ReadingHistoryEntry(
            contentId: content.id,
            categoryId: content.categoryId,
            title: content.title,
            subtitle: content.subtitle,
            lastReadAt: DateTime.now(),
            pendingSync: true,
          )
        : existing.copyWith(
            lastReadAt: DateTime.now(),
            openCount: existing.openCount + 1,
            pendingSync: true,
          );

    await _storage.put(HiveBoxes.history, content.id, entry.toJson());
    await _storage.setString(PrefKeys.lastReadContentId, content.id);
    await _trimToLimit();
    await _recordActiveDay();
    await _recordDailyActivity(opens: 1);
    await _trimDailyActivity();

    await _firebase.logEvent(
      AnalyticsEvents.viewContent,
      parameters: <String, Object>{
        'content_id': content.id,
        'category_id': content.categoryId,
      },
    );
  }

  /// Updates scroll progress and accumulated reading time when the reader is
  /// closed.
  ///
  /// [secondsSpent] below [AppConstants.minReadSeconds] is discarded: a user
  /// who taps into a shloka and immediately backs out has not read anything,
  /// and counting it would make the reading-time statistic meaningless.
  Future<void> recordProgress(
    String contentId, {
    required double progress,
    required int secondsSpent,
    required AppUser user,
  }) async {
    final ReadingHistoryEntry? existing = getEntry(contentId);
    if (existing == null) return;

    final int credited = secondsSpent >= AppConstants.minReadSeconds ? secondsSpent : 0;
    if (credited == 0 && progress <= existing.progress) return;

    final ReadingHistoryEntry updated = existing.copyWith(
      progress: progress,
      secondsRead: existing.secondsRead + credited,
      lastReadAt: DateTime.now(),
      pendingSync: true,
    );

    await _storage.put(HiveBoxes.history, contentId, updated.toJson());

    // Credit today's aggregate. `completions` fires only on the transition to
    // complete, so re-reading a finished shloka cannot inflate the count.
    final bool justCompleted = !existing.isComplete && updated.isComplete;
    if (credited > 0 || justCompleted) {
      await _recordDailyActivity(
        seconds: credited,
        completions: justCompleted ? 1 : 0,
      );
    }

    unawaited(_push(updated, user));
  }

  Future<void> clearAll({required AppUser user}) async {
    await _storage.clearBox(HiveBoxes.history);
    await _storage.clearBox(HiveBoxes.dailyActivity);
    await _storage.removeKey(PrefKeys.lastReadContentId);
    await _storage.removeKey(PrefKeys.activeDays);

    final CollectionReference<Map<String, dynamic>>? collection = _collection(user);
    if (collection == null || !_canSync) return;

    try {
      final QuerySnapshot<Map<String, dynamic>> snapshot = await collection.get();
      final WriteBatch batch = _firebase.firestore!.batch();
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } on Object catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'History clear failed');
    }
  }

  /// Caps the box so history cannot grow without bound on a device used daily
  /// for years.
  Future<void> _trimToLimit() async {
    const int hardLimit = 200;
    final List<ReadingHistoryEntry> all = getAll();
    if (all.length <= hardLimit) return;

    await _storage.deleteAll(
      HiveBoxes.history,
      all.sublist(hardLimit).map((ReadingHistoryEntry e) => e.contentId),
    );
  }

  Future<void> _recordActiveDay() async {
    final DateTime now = DateTime.now();
    final String today = '${now.year}-${now.month}-${now.day}';
    final List<String> days = _storage.getStringList(PrefKeys.activeDays);
    if (days.contains(today)) return;
    await _storage.setStringList(PrefKeys.activeDays, <String>[...days, today]);
  }

  // ---------------------------------------------------------------------
  // Sync
  // ---------------------------------------------------------------------

  @override
  String get syncId => 'history';

  bool get _canSync => _firebase.isAvailable && _connectivity.isOnline;

  CollectionReference<Map<String, dynamic>>? _collection(AppUser user) {
    if (user.isGuest || !_firebase.isAvailable) return null;
    return _firebase.firestore?.collection(FirestorePaths.userHistory(user.uid));
  }

  CollectionReference<Map<String, dynamic>>? _activityCollection(AppUser user) {
    if (user.isGuest || !_firebase.isAvailable) return null;
    return _firebase.firestore?.collection(FirestorePaths.userActivity(user.uid));
  }

  @override
  int get pendingCount {
    int pending = 0;
    for (final ReadingHistoryEntry entry in getAll()) {
      if (entry.pendingSync) pending++;
    }
    return pending + _storage.getStringList(PrefKeys.activityPendingDays).length;
  }

  @override
  Future<void> syncPending(AppUser user) async {
    for (final ReadingHistoryEntry entry in getAll()) {
      if (entry.pendingSync) await _push(entry, user);
    }
    await _pushActivity(user);
  }

  // ---------------------------------------------------------------------
  // Activity
  //
  // Every other collection here merges by picking a winner. Reading time
  // cannot: twelve minutes on a phone and five on a tablet on the same day is
  // seventeen minutes, and both "12" and "5" are wrong answers.
  //
  // Summing on read is not safe either, because a sync that runs twice would
  // count the same minutes again. So each day's document holds one entry *per
  // device*, each written only by the device that owns it, and the total is the
  // sum across entries. That is correct, and it is idempotent — re-running a
  // sync rewrites the same bucket with the same value.
  // ---------------------------------------------------------------------

  Future<void> _pushActivity(AppUser user) async {
    final CollectionReference<Map<String, dynamic>>? collection =
        _activityCollection(user);
    if (collection == null || !_canSync) return;

    final List<String> pending = _storage.getStringList(PrefKeys.activityPendingDays);
    if (pending.isEmpty) return;

    final String deviceId = _storage.deviceId;
    final List<String> sent = <String>[];

    for (final String dateKey in pending) {
      final Map<String, dynamic>? own = _storage.get(HiveBoxes.dailyActivity, dateKey);
      if (own == null) {
        sent.add(dateKey); // Trimmed away since; nothing left to report.
        continue;
      }

      try {
        await collection.doc(dateKey).set(<String, dynamic>{
          'devices': <String, dynamic>{
            deviceId: <String, dynamic>{
              'seconds': (own['seconds'] as num?)?.toInt() ?? 0,
              'opens': (own['opens'] as num?)?.toInt() ?? 0,
              'completions': (own['completions'] as num?)?.toInt() ?? 0,
            },
          },
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        sent.add(dateKey);
      } on Object catch (error, stack) {
        await _firebase.recordError(error, stack, reason: 'Activity push failed');
      }
    }

    await _storage.setStringList(
      PrefKeys.activityPendingDays,
      pending.where((String key) => !sent.contains(key)).toList(growable: false),
    );
  }

  Future<void> _pullActivity(AppUser user) async {
    final CollectionReference<Map<String, dynamic>>? collection =
        _activityCollection(user);
    if (collection == null || !_canSync) return;

    final QuerySnapshot<Map<String, dynamic>> snapshot = await collection.get();
    final String deviceId = _storage.deviceId;

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snapshot.docs) {
      final Object? devices = doc.data()['devices'];
      if (devices is! Map<dynamic, dynamic>) continue;

      // This device's own bucket is dropped: it is already in the local box,
      // and keeping both copies would double every day it has read.
      final Map<String, dynamic> others = <String, dynamic>{
        for (final MapEntry<dynamic, dynamic> entry in devices.entries)
          if ('${entry.key}' != deviceId && entry.value is Map<dynamic, dynamic>)
            '${entry.key}': (entry.value as Map<dynamic, dynamic>).cast<String, dynamic>(),
      };

      if (others.isEmpty) {
        await _storage.delete(HiveBoxes.remoteActivity, doc.id);
      } else {
        await _storage.put(HiveBoxes.remoteActivity, doc.id, others);
      }
    }
  }

  Future<void> _push(ReadingHistoryEntry entry, AppUser user) async {
    final CollectionReference<Map<String, dynamic>>? collection = _collection(user);
    if (collection == null || !_canSync) return;

    try {
      await collection.doc(entry.contentId).set(entry.toFirestore());
      if (_storage.contains(HiveBoxes.history, entry.contentId)) {
        await _storage.put(
          HiveBoxes.history,
          entry.contentId,
          entry.copyWith(pendingSync: false).toJson(),
        );
      }
    } on Object catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'History push failed');
    }
  }

  /// Merges local and remote history.
  ///
  /// Unlike favourites, history genuinely has a "more correct" version per
  /// field: the higher progress, the larger accumulated time and the later
  /// timestamp all win, regardless of which device produced them. Reading the
  /// same verse on a phone and a tablet should sum, not overwrite.
  @override
  Future<void> syncAll(AppUser user) async {
    final CollectionReference<Map<String, dynamic>>? collection = _collection(user);
    if (collection == null || !_canSync) return;

    try {
      final QuerySnapshot<Map<String, dynamic>> snapshot = await collection.get();

      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snapshot.docs) {
        final ReadingHistoryEntry remote = ReadingHistoryEntry.fromJson(
          <String, dynamic>{...doc.data(), 'contentId': doc.id},
        );
        final ReadingHistoryEntry? local = getEntry(doc.id);

        if (local == null) {
          await _storage.put(HiveBoxes.history, doc.id, remote.toJson());
          continue;
        }

        final ReadingHistoryEntry merged = local.copyWith(
          progress: remote.progress > local.progress ? remote.progress : local.progress,
          secondsRead:
              remote.secondsRead > local.secondsRead ? remote.secondsRead : local.secondsRead,
          openCount: remote.openCount > local.openCount ? remote.openCount : local.openCount,
          lastReadAt:
              remote.lastReadAt.isAfter(local.lastReadAt) ? remote.lastReadAt : local.lastReadAt,
          pendingSync: true,
        );
        await _storage.put(HiveBoxes.history, doc.id, merged.toJson());
      }

      // Push everything still flagged.
      for (final ReadingHistoryEntry entry in getAll()) {
        if (entry.pendingSync) await _push(entry, user);
      }

      await _pushActivity(user);
      await _pullActivity(user);

      Log.i('History synced: ${snapshot.docs.length} remote entries');
    } on Object catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'History sync failed');
      rethrow;
    }
  }
}
