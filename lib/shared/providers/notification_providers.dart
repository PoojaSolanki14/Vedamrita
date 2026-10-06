import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/helpers/logger.dart';
import '../../core/services/notification_service.dart';
import '../models/festival_model.dart';
import '../models/panchang_model.dart';
import '../models/reminder_settings.dart';
import '../repositories/panchang_repository.dart';
import 'core_providers.dart';
import 'festival_providers.dart';
import 'panchang_providers.dart';
import 'sync_providers.dart';

final Provider<NotificationService> notificationServiceProvider =
    Provider<NotificationService>((Ref ref) => NotificationService.instance);

/// Whether reminders can be scheduled on this platform/build at all.
final Provider<bool> notificationsAvailableProvider =
    Provider<bool>((Ref ref) => ref.watch(notificationServiceProvider).isAvailable);

const String _remindersKey = 'reminder_settings';
const String _festivalRemindersKey = 'festival_reminder_settings';
const String _ekadashiRemindersKey = 'ekadashi_reminder_settings';

/// Owns reminder configuration and keeps the OS schedule in sync with it.
///
/// The invariant this class exists to hold: **what the settings screen shows is
/// what is actually scheduled.** Every mutation persists and re-applies in the
/// same call, so the two can never drift.
class RemindersNotifier extends Notifier<ReminderSettings> {
  @override
  ReminderSettings build() {
    final String? raw = ref.read(localStorageProvider).getString(_remindersKey);
    if (raw == null) return ReminderSettings.defaults();

    try {
      return ReminderSettings.fromJson(jsonDecode(raw) as List<dynamic>);
    } on Object {
      return ReminderSettings.defaults();
    }
  }

  Future<void> _persistAndApply(ReminderSettings next) async {
    state = next;
    await ref.read(localStorageProvider).setString(_remindersKey, jsonEncode(next.toJson()));
    await ref.read(notificationServiceProvider).applyReminders(next);

    // Reminder *times* follow the account — a new phone that does not know you
    // read at 6am is a new phone that has to be set up again. The OS schedule
    // they produce stays device-local, which is why every device re-arms its
    // own alarms after a pull rather than trusting a synced schedule.
    await ref.read(accountRepositoryProvider).markPreferencesChanged();
    ref.read(syncControllerProvider.notifier).refreshPending();
  }

  /// Enables or disables a reminder.
  ///
  /// Returns false when enabling was blocked by a denied permission, so the UI
  /// can explain what happened instead of leaving a switch that silently
  /// flips back.
  Future<bool> setEnabled(ReminderKind kind, {required bool enabled}) async {
    if (enabled) {
      final bool granted = await ref.read(notificationServiceProvider).requestPermission();
      if (!granted) return false;
    }

    await _persistAndApply(state.withReminder(state[kind].copyWith(enabled: enabled)));
    return true;
  }

  Future<void> setTime(ReminderKind kind, TimeOfDay time) =>
      _persistAndApply(state.withReminder(state[kind].copyWith(time: time)));

  /// Re-applies the current schedule.
  ///
  /// Android clears scheduled alarms on reboot and on some vendor "app
  /// cleanup" actions, so this runs on every app start to re-arm anything the
  /// system quietly dropped.
  Future<void> reapply() =>
      ref.read(notificationServiceProvider).applyReminders(state);

  Future<void> disableAll() async {
    ReminderSettings next = state;
    for (final ReminderKind kind in ReminderKind.values) {
      next = next.withReminder(next[kind].copyWith(enabled: false));
    }
    await _persistAndApply(next);
  }
}

final NotifierProvider<RemindersNotifier, ReminderSettings> remindersProvider =
    NotifierProvider<RemindersNotifier, ReminderSettings>(RemindersNotifier.new);

/// Convenience count for the settings row summary.
final Provider<int> enabledReminderCountProvider = Provider<int>(
  (Ref ref) => ref.watch(remindersProvider.select((ReminderSettings s) => s.enabledCount)),
);

/// Owns festival reminders and keeps the armed alarms in step with the calendar.
///
/// The awkward part of this feature, and the reason it is a notifier rather
/// than a switch: festival reminders are one-shot alarms, so the set that is
/// armed goes stale simply by time passing. Every mutation *and* every app
/// start re-derives the next [AppConstants.festivalRemindersAhead] occurrences
/// and replaces the block wholesale. Rearming from scratch is cheap and has one
/// state; incrementally topping up has several, and most of them are wrong.
class FestivalRemindersNotifier extends Notifier<FestivalReminderSettings> {
  @override
  FestivalReminderSettings build() {
    final String? raw = ref.read(localStorageProvider).getString(_festivalRemindersKey);
    if (raw == null) return const FestivalReminderSettings();

    try {
      return FestivalReminderSettings.fromJson(
        (jsonDecode(raw) as Map<dynamic, dynamic>).cast<String, dynamic>(),
      );
    } on Object {
      return const FestivalReminderSettings();
    }
  }

  Future<void> _persistAndApply(FestivalReminderSettings next) async {
    state = next;
    await ref
        .read(localStorageProvider)
        .setString(_festivalRemindersKey, jsonEncode(next.toJson()));
    await reapply();
  }

  /// Returns false when enabling was blocked by a denied permission.
  Future<bool> setEnabled({required bool enabled}) async {
    if (enabled) {
      final bool granted = await ref.read(notificationServiceProvider).requestPermission();
      if (!granted) return false;
    }

    await _persistAndApply(state.copyWith(enabled: enabled));
    return true;
  }

  Future<void> setTime(TimeOfDay time) => _persistAndApply(state.copyWith(time: time));

  Future<void> setDaysBefore(int days) =>
      _persistAndApply(state.copyWith(daysBefore: days));

  /// Re-derives and re-arms the whole block from the current calendar.
  Future<void> reapply() async {
    final NotificationService service = ref.read(notificationServiceProvider);

    if (!state.enabled) {
      await service.cancelFestivalReminders();
      return;
    }

    final List<FestivalOccurrence> calendar =
        await ref.read(festivalCalendarProvider.future);

    await service.applyFestivalReminders(
      <FestivalNotification>[
        for (final FestivalOccurrence occurrence
            in calendar.take(AppConstants.festivalRemindersAhead))
          FestivalNotification(
            festivalId: occurrence.festival.id,
            title: _titleFor(occurrence.festival),
            body: _bodyFor(occurrence.festival, state.daysBefore),
            // Offsetting the date, not the alarm time, is what makes "two days
            // before at 6:30" mean 6:30 on that morning rather than 48 hours
            // subtracted from a moment on the festival itself.
            date: occurrence.start.subtract(Duration(days: state.daysBefore)),
            hour: state.time.hour,
            minute: state.time.minute,
          ),
      ],
    );
  }

  String _titleFor(FestivalModel festival) => festival.greeting.isNotEmpty
      ? '${festival.greeting} ${festival.emoji}'
      : '${festival.title} ${festival.emoji}';

  String _bodyFor(FestivalModel festival, int daysBefore) {
    final String when = switch (daysBefore) {
      0 => 'Today',
      1 => 'Tomorrow',
      _ => 'In $daysBefore days',
    };

    return festival.itemCount > 0
        ? '$when is ${festival.title}. ${festival.itemCount} verses are ready to read.'
        : '$when is ${festival.title}.';
  }
}

final NotifierProvider<FestivalRemindersNotifier, FestivalReminderSettings>
    festivalRemindersProvider =
    NotifierProvider<FestivalRemindersNotifier, FestivalReminderSettings>(
  FestivalRemindersNotifier.new,
);


/// Owns Ekadashi (Agiyaras) reminders and keeps the armed alarms in step with
/// the moon.
///
/// ## Why the dates are searched for rather than stored
///
/// Ekadashi is the eleventh tithi of each fortnight, which means it moves
/// against the Gregorian calendar and cannot be expressed as a recurrence the
/// OS understands — `DateTimeComponents.dayOfMonthAndTime` would drift a day or
/// two every single month. So the dates are derived from the panchang and armed
/// as one-shot alarms, exactly as festivals are.
///
/// [PanchangRepository.nextEkadashiDates] does the finding, and does it in
/// roughly three requests per date rather than fifteen — see its doc.
///
/// ## The re-arming window
///
/// [_ahead] Ekadashis is about four months. The block is re-derived on every
/// app start, so in normal use it is always topped up. An app left unopened
/// for longer than that runs out of armed alarms and goes quiet until it is
/// next opened — the same limitation the festival reminders have, and an
/// unavoidable one for any one-shot schedule.
class EkadashiRemindersNotifier extends Notifier<EkadashiReminderSettings> {
  /// How many Ekadashis to arm at once. Eight is ~4 months, and with the
  /// optional day-before alarm it fits the 16-slot id block exactly.
  static const int _ahead = 8;

  @override
  EkadashiReminderSettings build() {
    final String? raw = ref.read(localStorageProvider).getString(_ekadashiRemindersKey);
    if (raw == null) return const EkadashiReminderSettings();

    try {
      return EkadashiReminderSettings.fromJson(
        (jsonDecode(raw) as Map<dynamic, dynamic>).cast<String, dynamic>(),
      );
    } on Object {
      return const EkadashiReminderSettings();
    }
  }

  Future<void> _persistAndApply(EkadashiReminderSettings next) async {
    state = next;
    await ref
        .read(localStorageProvider)
        .setString(_ekadashiRemindersKey, jsonEncode(next.toJson()));
    await reapply();
  }

  /// Returns false when enabling was blocked by a denied permission.
  Future<bool> setEnabled({required bool enabled}) async {
    if (enabled) {
      final bool granted = await ref.read(notificationServiceProvider).requestPermission();
      if (!granted) return false;
    }

    await _persistAndApply(state.copyWith(enabled: enabled));
    return true;
  }

  Future<void> setTime(TimeOfDay time) => _persistAndApply(state.copyWith(time: time));

  Future<void> setNotifyDayBefore({required bool value}) =>
      _persistAndApply(state.copyWith(notifyDayBefore: value));

  /// Re-derives the next several Ekadashis and replaces the whole armed block.
  ///
  /// Failure here is deliberately silent. The dates come from a network call,
  /// so an offline start simply leaves whatever was already armed in place —
  /// which is the right outcome, because those alarms are still correct. Only a
  /// *successful* search replaces them.
  Future<void> reapply() async {
    final NotificationService service = ref.read(notificationServiceProvider);

    if (!state.enabled) {
      await service.cancelEkadashiReminders();
      return;
    }

    final PanchangRepository repository = ref.read(panchangRepositoryProvider);
    final PanchangPlace place = ref.read(panchangLocationProvider).place;
    final DateTime today = ref.read(todayProvider);

    final List<EkadashiDate> dates;
    try {
      dates = await repository.nextEkadashiDates(today, _ahead, place);
    } on Object catch (error) {
      Log.w('Could not derive Ekadashi dates — leaving existing alarms ($error)');
      return;
    }

    if (dates.isEmpty) return;

    final List<EkadashiNotification> reminders = <EkadashiNotification>[];
    for (final EkadashiDate ekadashi in dates) {
      final DateTime date = ekadashi.date;
      if (state.notifyDayBefore) {
        reminders.add(
          EkadashiNotification(
            // Dashami. Offsetting the date and not the time is what makes
            // "the evening before at 8pm" mean 8pm on Dashami rather than
            // twenty-four hours subtracted from a moment on Ekadashi.
            date: DateTime(date.year, date.month, date.day - 1),
            title: 'Agiyaras tomorrow 🌙',
            body: 'Ekadashi begins at sunrise tomorrow. '
                'The last meal is traditionally taken before sunset today.',
            hour: 19,
            minute: 0,
          ),
        );
      }

      reminders.add(
        EkadashiNotification(
          date: date,
          title: 'આજે અગિયારસ 🌙',
          body: _bodyFor(repository, ekadashi, place),
          hour: state.time.hour,
          minute: state.time.minute,
        ),
      );
    }

    await service.applyEkadashiReminders(reminders);
  }

  /// Names the fortnight when it is known — "Sud Agiyaras" and "Vad Agiyaras"
  /// are how the day is actually referred to, and the two are a fortnight apart.
  ///
  /// Reads the cache only. The date came from a search that just fetched this
  /// exact day, so it is warm; and a miss costs a plainer sentence rather than
  /// a second round of requests inside a notification scheduler.
  String _bodyFor(
    PanchangRepository repository,
    EkadashiDate ekadashi,
    PanchangPlace place,
  ) {
    // A kshaya fortnight is worth a sentence. The date will not match what a
    // reader gets by counting tithis off the calendar screen, and an unexplained
    // mismatch reads as a bug in the app rather than as the tradition working
    // the way it actually works.
    if (ekadashi.isKshaya) {
      return 'The Ekadashi fast is kept today. The tithi was kshaya this '
          'fortnight — it touched no sunrise — so it is observed on Baras.';
    }

    final PanchangDay? day = repository.cachedDay(ekadashi.date, place);
    if (day == null) return 'Today is Ekadashi — the Agiyaras fast.';

    final String month = day.month?.latin ?? '';
    final String prefix = month.isEmpty ? '' : '$month ';
    return 'Today is $prefix${day.paksha.latin} Agiyaras — Ekadashi.';
  }
}

final NotifierProvider<EkadashiRemindersNotifier, EkadashiReminderSettings>
    ekadashiRemindersProvider =
    NotifierProvider<EkadashiRemindersNotifier, EkadashiReminderSettings>(
  EkadashiRemindersNotifier.new,
);
