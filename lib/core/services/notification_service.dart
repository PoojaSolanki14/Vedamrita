import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../shared/models/reminder_settings.dart';
import '../helpers/logger.dart';

/// One festival notification, already resolved to a wall-clock moment.
///
/// The service takes these rather than festival models so it stays ignorant of
/// the calendar: deciding *which* festivals to arm and *when* relative to them
/// is a product question, and this class is the seam between that question and
/// the platform.
@immutable
class FestivalNotification {
  const FestivalNotification({
    required this.festivalId,
    required this.title,
    required this.body,
    required this.date,
    required this.hour,
    required this.minute,
  });

  final String festivalId;
  final String title;
  final String body;

  /// Local date the notification should appear on.
  final DateTime date;

  final int hour;
  final int minute;
}

/// One Ekadashi notification, already resolved to a wall-clock moment.
///
/// Like [FestivalNotification], this keeps the service ignorant of the
/// calendar: *which* days are Ekadashi is a panchang question answered in the
/// repository, and this is the seam.
@immutable
class EkadashiNotification {
  const EkadashiNotification({
    required this.date,
    required this.title,
    required this.body,
    required this.hour,
    required this.minute,
  });

  /// Local date the notification appears on. For a day-before reminder this is
  /// Dashami, not the Ekadashi itself.
  final DateTime date;

  final String title;
  final String body;
  final int hour;
  final int minute;
}

/// Local daily reminders.
///
/// ## Why `zonedSchedule` and not a plain delay
///
/// A reminder must fire at 7:00 *local* time every day, including the days a
/// timezone changes. Scheduling "24 hours from now" drifts an hour twice a year
/// and breaks entirely when the user flies somewhere. `zonedSchedule` with
/// [DateTimeComponents.time] hands the recurrence to the OS, which is the only
/// thing that actually knows the local calendar.
///
/// ## Why every failure is swallowed
///
/// Reminders are a convenience, never a dependency. A denied permission, a
/// vendor that kills background alarms, or a missing exact-alarm grant must
/// leave the app perfectly usable — so nothing here throws into the UI.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  static const String _channelId = 'vedamrita_daily_reminders';
  static const String _channelName = 'Daily reminders';
  static const String _channelDescription =
      'Gentle daily reminders to read a shloka';

  /// A separate channel so a reader can silence daily nudges and keep festival
  /// mornings, or the reverse, from the system settings — which is where people
  /// actually go to turn a notification off.
  static const String _festivalChannelId = 'vedamrita_festivals';
  static const String _festivalChannelName = 'Festivals';
  static const String _festivalChannelDescription =
      'A note on the morning of a festival';

  /// A third channel, so Ekadashi can be silenced without losing festival
  /// mornings or the daily nudge. Twenty-four notifications a year is enough
  /// that someone will want exactly this control.
  static const String _ekadashiChannelId = 'vedamrita_ekadashi';
  static const String _ekadashiChannelName = 'Ekadashi';
  static const String _ekadashiChannelDescription =
      'A note on the morning of Agiyaras (Ekadashi)';

  /// Id range reserved for Ekadashi reminders.
  ///
  /// Sixteen slots — eight Ekadashis, each of which may also carry a
  /// day-before alarm. Well clear of the festival block at 2000, because two
  /// features sharing an id range means one of them silently cancelling the
  /// other's alarms.
  static const int _ekadashiIdBase = 3000;
  static const int _ekadashiIdCount = 16;

  /// Id range reserved for festival reminders.
  ///
  /// One-shot alarms need distinct ids, and the whole block is cancelled before
  /// rescheduling so a festival dropped from the calendar cannot leave an alarm
  /// behind that fires for something the app no longer knows about.
  static const int _festivalIdBase = 2000;
  static const int _festivalIdCount = 32;

  bool _initialised = false;
  bool _available = false;

  /// True when notifications initialised and can be scheduled.
  bool get isAvailable => _available;

  /// Emits the payload of a tapped notification, so the router can deep-link
  /// into the reader. Broadcast because both the app shell and any open screen
  /// may want to react.
  final StreamController<String> _tapController = StreamController<String>.broadcast();
  Stream<String> get onNotificationTap => _tapController.stream;

  /// Payload captured from a notification that launched the app from cold.
  ///
  /// A cold start delivers the tap *before* any widget is listening, so it has
  /// to be stashed and replayed once the UI is ready — otherwise tapping a
  /// reminder from a killed app silently drops you on Home.
  String? _launchPayload;
  String? consumeLaunchPayload() {
    final String? payload = _launchPayload;
    _launchPayload = null;
    return payload;
  }

  Future<void> init() async {
    if (_initialised) return;
    _initialised = true;

    // Web has no local-notification implementation; skip rather than throw.
    if (kIsWeb) {
      _available = false;
      return;
    }

    try {
      tz_data.initializeTimeZones();

      const InitializationSettings settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          // Permission is requested explicitly later, when the user actually
          // enables a reminder — asking on first launch, before the user knows
          // what the app is, reliably earns a "Don't Allow".
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        macOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: _onTap,
      );

      // Recover a tap that launched the app from a killed state.
      final NotificationAppLaunchDetails? launch =
          await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        _launchPayload = launch?.notificationResponse?.payload;
      }

      _available = true;
      Log.i('Notifications ready');
    } on Object catch (error, stack) {
      _available = false;
      Log.e('Notification init failed', error: error, stackTrace: stack);
    }
  }

  void _onTap(NotificationResponse response) {
    final String? payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    if (!_tapController.isClosed) _tapController.add(payload);
  }

  // ---------------------------------------------------------------------
  // Permissions
  // ---------------------------------------------------------------------

  /// Requests notification permission. Returns whether it was granted.
  ///
  /// Called at the moment the user toggles a reminder on — the one point where
  /// the request has obvious context and a good chance of being accepted.
  Future<bool> requestPermission() async {
    if (!_available) return false;

    try {
      final AndroidFlutterLocalNotificationsPlugin? android =
          _plugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();

      if (android != null) {
        // Android 13+ (API 33) requires POST_NOTIFICATIONS at runtime. On
        // older versions this returns true without showing anything.
        final bool granted = await android.requestNotificationsPermission() ?? false;
        if (!granted) return false;

        // Exact alarms are a separate, stricter grant on Android 14+. If it is
        // refused, scheduling falls back to inexact mode rather than failing:
        // a reminder that arrives within a few minutes of 7:00 is still a
        // useful reminder.
        await android.requestExactAlarmsPermission();
        return true;
      }

      final IOSFlutterLocalNotificationsPlugin? ios =
          _plugin.resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        return await ios.requestPermissions(alert: true, badge: true, sound: true) ?? false;
      }

      return true;
    } on Object catch (error, stack) {
      Log.e('Notification permission request failed', error: error, stackTrace: stack);
      return false;
    }
  }

  /// Whether exact alarms are permitted. Used only to decide the schedule mode.
  Future<bool> _canScheduleExact() async {
    try {
      final AndroidFlutterLocalNotificationsPlugin? android =
          _plugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) return true; // iOS has no equivalent restriction.
      return await android.canScheduleExactNotifications() ?? false;
    } on Object {
      return false;
    }
  }

  // ---------------------------------------------------------------------
  // Scheduling
  // ---------------------------------------------------------------------

  /// Applies [settings], scheduling enabled reminders and cancelling the rest.
  ///
  /// Always cancels before scheduling, so calling this repeatedly is safe and
  /// idempotent — which matters because it runs on every settings change.
  Future<void> applyReminders(ReminderSettings settings, {String? previewBody}) async {
    if (!_available) return;

    for (final ReminderKind kind in ReminderKind.values) {
      final Reminder reminder = settings[kind];
      await cancel(kind);
      if (reminder.enabled) {
        await _schedule(reminder, body: previewBody);
      }
    }
  }

  Future<void> _schedule(Reminder reminder, {String? body}) async {
    try {
      final bool exact = await _canScheduleExact();

      const NotificationDetails details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          // A reminder to read scripture should feel like a temple bell, not
          // an alarm. No full-screen intent, no vibration pattern, no lights.
          playSound: true,
          enableVibration: false,
          styleInformation: BigTextStyleInformation(''),
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: false,
          presentSound: true,
        ),
      );

      await _plugin.zonedSchedule(
        id: reminder.kind.id,
        title: _titleFor(reminder.kind),
        body: body ?? _bodyFor(reminder.kind),
        scheduledDate: _nextOccurrence(reminder.time.hour, reminder.time.minute),
        notificationDetails: details,
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        // Repeat daily at the same wall-clock time.
        matchDateTimeComponents: DateTimeComponents.time,
        payload: 'reminder:${reminder.kind.name}',
      );

      Log.i('Scheduled ${reminder.kind.name} at ${reminder.storageValue} (exact: $exact)');
    } on Object catch (error, stack) {
      Log.e('Failed to schedule ${reminder.kind.name}', error: error, stackTrace: stack);
    }
  }

  /// The next time [hour]:[minute] occurs in the device's local zone.
  ///
  /// If today's slot has already passed, rolls to tomorrow — otherwise the
  /// platform would fire immediately on a same-day schedule.
  tz.TZDateTime _nextOccurrence(int hour, int minute) {
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime next =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);

    if (!next.isAfter(now)) {
      next = next.add(const Duration(days: 1));
    }
    return next;
  }

  String _titleFor(ReminderKind kind) => switch (kind) {
        ReminderKind.morning => 'सुप्रभातम् 🌅',
        ReminderKind.evening => 'शुभ सायंकालम् 🪔',
        ReminderKind.dailyShloka => "Today's Shloka 🕉",
      };

  String _bodyFor(ReminderKind kind) => switch (kind) {
        ReminderKind.morning => 'Begin your day with a verse.',
        ReminderKind.evening => 'A moment of stillness before the day ends.',
        ReminderKind.dailyShloka => 'Your verse for today is ready.',
      };

  // ---------------------------------------------------------------------
  // Festival reminders
  // ---------------------------------------------------------------------

  /// Replaces every armed festival reminder with [reminders].
  ///
  /// Cancels the whole reserved id block first, so this is idempotent and so a
  /// festival that has passed — or that a corrected date table moved — cannot
  /// leave a stale alarm behind.
  ///
  /// Anything already in the past is skipped rather than scheduled: platforms
  /// differ on whether a past `zonedSchedule` fires immediately or is dropped,
  /// and a notification saying "Diwali is today" in December is the worse of
  /// the two outcomes.
  Future<void> applyFestivalReminders(List<FestivalNotification> reminders) async {
    if (!_available) return;

    await cancelFestivalReminders();
    if (reminders.isEmpty) return;

    final bool exact = await _canScheduleExact();
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);

    int slot = 0;
    for (final FestivalNotification reminder in reminders) {
      if (slot >= _festivalIdCount) break;

      final tz.TZDateTime when = tz.TZDateTime(
        tz.local,
        reminder.date.year,
        reminder.date.month,
        reminder.date.day,
        reminder.hour,
        reminder.minute,
      );
      if (!when.isAfter(now)) continue;

      try {
        await _plugin.zonedSchedule(
          id: _festivalIdBase + slot,
          title: reminder.title,
          body: reminder.body,
          scheduledDate: when,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              _festivalChannelId,
              _festivalChannelName,
              channelDescription: _festivalChannelDescription,
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
              enableVibration: false,
              styleInformation: BigTextStyleInformation(''),
            ),
            iOS: DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: false,
              presentSound: true,
            ),
          ),
          androidScheduleMode: exact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
          // Deliberately no matchDateTimeComponents: a festival is one date,
          // not a recurrence. Repeating it annually would be wrong — next
          // year's date is a different day.
          payload: 'festival:${reminder.festivalId}',
        );
        slot++;
      } on Object catch (error) {
        Log.w('Failed to schedule festival ${reminder.festivalId}: $error');
      }
    }

    Log.i('Scheduled $slot festival reminders');
  }

  Future<void> cancelFestivalReminders() async {
    if (!_available) return;
    for (int i = 0; i < _festivalIdCount; i++) {
      try {
        await _plugin.cancel(id: _festivalIdBase + i);
      } on Object {
        // Cancelling an id that was never scheduled is not an error worth
        // logging thirty-two times.
      }
    }
  }

  // ---------------------------------------------------------------------
  // Ekadashi reminders
  // ---------------------------------------------------------------------

  /// Replaces every armed Ekadashi reminder with [reminders].
  ///
  /// Same contract as [applyFestivalReminders] and for the same reasons:
  /// the whole block is cancelled first so the call is idempotent, and dates
  /// already past are skipped rather than scheduled — platforms disagree about
  /// whether a past `zonedSchedule` fires immediately, and "Ekadashi is today"
  /// arriving on Baras is worse than nothing.
  Future<void> applyEkadashiReminders(List<EkadashiNotification> reminders) async {
    if (!_available) return;

    await cancelEkadashiReminders();
    if (reminders.isEmpty) return;

    final bool exact = await _canScheduleExact();
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);

    int slot = 0;
    for (final EkadashiNotification reminder in reminders) {
      if (slot >= _ekadashiIdCount) break;

      final tz.TZDateTime when = tz.TZDateTime(
        tz.local,
        reminder.date.year,
        reminder.date.month,
        reminder.date.day,
        reminder.hour,
        reminder.minute,
      );
      if (!when.isAfter(now)) continue;

      try {
        await _plugin.zonedSchedule(
          id: _ekadashiIdBase + slot,
          title: reminder.title,
          body: reminder.body,
          scheduledDate: when,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              _ekadashiChannelId,
              _ekadashiChannelName,
              channelDescription: _ekadashiChannelDescription,
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
              enableVibration: false,
              styleInformation: BigTextStyleInformation(''),
            ),
            iOS: DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: false,
              presentSound: true,
            ),
          ),
          androidScheduleMode: exact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
          // No matchDateTimeComponents, for the same reason festivals have
          // none: Ekadashi is not a fixed calendar recurrence. It moves with
          // the moon, so next month's is a different day of the month.
          payload: 'calendar',
        );
        slot++;
      } on Object catch (error) {
        Log.w('Failed to schedule Ekadashi ${reminder.date}: $error');
      }
    }

    Log.i('Scheduled $slot Ekadashi reminders');
  }

  Future<void> cancelEkadashiReminders() async {
    if (!_available) return;
    for (int i = 0; i < _ekadashiIdCount; i++) {
      try {
        await _plugin.cancel(id: _ekadashiIdBase + i);
      } on Object {
        // Cancelling an id that was never scheduled is not worth logging.
      }
    }
  }

  Future<void> cancel(ReminderKind kind) async {
    if (!_available) return;
    try {
      await _plugin.cancel(id: kind.id);
    } on Object catch (error) {
      Log.w('Failed to cancel ${kind.name}: $error');
    }
  }

  Future<void> cancelAll() async {
    if (!_available) return;
    try {
      await _plugin.cancelAll();
    } on Object catch (error) {
      Log.w('Failed to cancel notifications: $error');
    }
  }

  /// Everything currently scheduled — used by the settings screen to show the
  /// user what is actually armed rather than what the app believes is armed.
  Future<List<PendingNotificationRequest>> pending() async {
    if (!_available) return const <PendingNotificationRequest>[];
    try {
      return await _plugin.pendingNotificationRequests();
    } on Object {
      return const <PendingNotificationRequest>[];
    }
  }

  /// Fires a notification immediately, so the user can confirm reminders work
  /// on their device without waiting until tomorrow morning. On the vendor
  /// Androids that silently kill scheduled alarms, this is the only honest way
  /// to tell them something is wrong.
  Future<void> showTestNotification() async {
    if (!_available) return;
    try {
      await _plugin.show(
        id: 9999,
        title: 'Reminders are working 🕉',
        body: 'This is how your daily reminder will look.',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            enableVibration: false,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    } on Object catch (error) {
      Log.w('Test notification failed: $error');
    }
  }

  Future<void> dispose() async {
    await _tapController.close();
  }
}
