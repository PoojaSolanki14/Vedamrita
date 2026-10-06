import 'package:flutter/material.dart';

/// The three daily reminders Vedamrita can schedule.
///
/// Each has a fixed notification id so rescheduling replaces the previous
/// alarm rather than stacking a second one — the classic local-notification
/// bug where a user who changes the time twice gets three notifications.
enum ReminderKind {
  morning(
    id: 1001,
    label: 'Morning reminder',
    description: 'A gentle nudge to start the day with a shloka',
    defaultHour: 7,
    defaultMinute: 0,
    icon: Icons.wb_twilight_rounded,
  ),
  evening(
    id: 1002,
    label: 'Evening reminder',
    description: 'Wind down with a verse before the day ends',
    defaultHour: 19,
    defaultMinute: 30,
    icon: Icons.nightlight_round,
  ),
  dailyShloka(
    id: 1003,
    label: "Today's Shloka",
    description: 'The verse of the day, delivered once each morning',
    defaultHour: 8,
    defaultMinute: 30,
    icon: Icons.auto_awesome_rounded,
  );

  const ReminderKind({
    required this.id,
    required this.label,
    required this.description,
    required this.defaultHour,
    required this.defaultMinute,
    required this.icon,
  });

  final int id;
  final String label;
  final String description;
  final int defaultHour;
  final int defaultMinute;
  final IconData icon;

  TimeOfDay get defaultTime => TimeOfDay(hour: defaultHour, minute: defaultMinute);

  static ReminderKind fromName(String name) => ReminderKind.values.firstWhere(
        (ReminderKind k) => k.name == name,
        orElse: () => ReminderKind.morning,
      );
}

/// Festival reminder configuration.
///
/// Kept apart from [ReminderSettings] because the two are different mechanisms,
/// not different rows of the same one. A daily reminder is a single recurring
/// alarm the OS repeats forever; a festival reminder is a handful of one-shot
/// alarms on specific mornings that have to be re-armed as the calendar
/// advances. Modelling them together would have meant one of them lying about
/// what it is.
@immutable
class FestivalReminderSettings {
  const FestivalReminderSettings({
    this.enabled = false,
    this.time = const TimeOfDay(hour: 6, minute: 30),
    this.daysBefore = 0,
  });

  final bool enabled;

  /// When on the chosen day the reminder fires. Defaults early — most festival
  /// observance starts before sunrise, so a 9am notification is a notification
  /// about something you have already missed the beginning of.
  final TimeOfDay time;

  /// 0 fires on the morning of the festival, 1 the morning before.
  final int daysBefore;

  static const List<int> daysBeforeOptions = <int>[0, 1, 2];

  String get daysBeforeLabel => switch (daysBefore) {
        0 => 'On the day',
        1 => 'The day before',
        _ => '$daysBefore days before',
      };

  FestivalReminderSettings copyWith({
    bool? enabled,
    TimeOfDay? time,
    int? daysBefore,
  }) =>
      FestivalReminderSettings(
        enabled: enabled ?? this.enabled,
        time: time ?? this.time,
        daysBefore: daysBefore ?? this.daysBefore,
      );

  factory FestivalReminderSettings.fromJson(Map<String, dynamic> json) {
    final List<String> parts = (json['time'] as String? ?? '').split(':');

    return FestivalReminderSettings(
      enabled: json['enabled'] as bool? ?? false,
      time: parts.length == 2
          ? TimeOfDay(
              hour: int.tryParse(parts[0])?.clamp(0, 23) ?? 6,
              minute: int.tryParse(parts[1])?.clamp(0, 59) ?? 30,
            )
          : const TimeOfDay(hour: 6, minute: 30),
      daysBefore: (json['daysBefore'] as num?)?.toInt().clamp(0, 7) ?? 0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'enabled': enabled,
        'time': '${time.hour.toString().padLeft(2, '0')}:'
            '${time.minute.toString().padLeft(2, '0')}',
        'daysBefore': daysBefore,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FestivalReminderSettings &&
          other.enabled == enabled &&
          other.time == time &&
          other.daysBefore == daysBefore;

  @override
  int get hashCode => Object.hash(enabled, time, daysBefore);
}

/// Ekadashi (Agiyaras) reminder configuration.
///
/// Its own type rather than a row in [ReminderSettings] for the same reason
/// [FestivalReminderSettings] is: this is a set of one-shot alarms on dates
/// that have to be re-derived as the calendar advances, not a recurring daily
/// alarm the OS repeats forever.
///
/// It is separate from [FestivalReminderSettings] too, and that is deliberate.
/// Ekadashi comes round twenty-four times a year against a festival calendar's
/// handful, and the two are wanted independently — plenty of people who keep
/// the Ekadashi fast do not want a notification for every festival, and the
/// reverse. Folding them together would have forced one switch on both.
@immutable
class EkadashiReminderSettings {
  const EkadashiReminderSettings({
    this.enabled = false,
    this.time = const TimeOfDay(hour: 8, minute: 0),
    this.notifyDayBefore = false,
  });

  final bool enabled;

  /// When on the day the reminder fires.
  ///
  /// Eight in the morning by default: the fast runs sunrise to sunrise, so a
  /// reminder is useful early in the day it applies to and useless by evening.
  final TimeOfDay time;

  /// Also fire on Dashami, the evening before.
  ///
  /// Off by default. Offered because the observance genuinely begins the night
  /// before — the last meal is taken before sunset on Dashami — so for anyone
  /// keeping the full fast a notification on the morning of is already late.
  final bool notifyDayBefore;

  EkadashiReminderSettings copyWith({
    bool? enabled,
    TimeOfDay? time,
    bool? notifyDayBefore,
  }) =>
      EkadashiReminderSettings(
        enabled: enabled ?? this.enabled,
        time: time ?? this.time,
        notifyDayBefore: notifyDayBefore ?? this.notifyDayBefore,
      );

  factory EkadashiReminderSettings.fromJson(Map<String, dynamic> json) {
    final List<String> parts = (json['time'] as String? ?? '').split(':');

    return EkadashiReminderSettings(
      enabled: json['enabled'] as bool? ?? false,
      time: parts.length == 2
          ? TimeOfDay(
              hour: int.tryParse(parts[0])?.clamp(0, 23) ?? 8,
              minute: int.tryParse(parts[1])?.clamp(0, 59) ?? 0,
            )
          : const TimeOfDay(hour: 8, minute: 0),
      notifyDayBefore: json['notifyDayBefore'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'enabled': enabled,
        'time': '${time.hour.toString().padLeft(2, '0')}:'
            '${time.minute.toString().padLeft(2, '0')}',
        'notifyDayBefore': notifyDayBefore,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EkadashiReminderSettings &&
          other.enabled == enabled &&
          other.time == time &&
          other.notifyDayBefore == notifyDayBefore;

  @override
  int get hashCode => Object.hash(enabled, time, notifyDayBefore);
}

/// One reminder's user configuration.
@immutable
class Reminder {
  const Reminder({
    required this.kind,
    required this.enabled,
    required this.time,
  });

  Reminder.defaults(this.kind)
      : enabled = false,
        time = kind.defaultTime;

  final ReminderKind kind;
  final bool enabled;
  final TimeOfDay time;

  Reminder copyWith({bool? enabled, TimeOfDay? time}) => Reminder(
        kind: kind,
        enabled: enabled ?? this.enabled,
        time: time ?? this.time,
      );

  /// `07:00` — a stable, locale-independent form for storage. Display
  /// formatting uses [TimeOfDay.format] against the current locale instead.
  String get storageValue =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  factory Reminder.fromJson(Map<String, dynamic> json) {
    final ReminderKind kind = ReminderKind.fromName(json['kind'] as String? ?? '');
    final List<String> parts = (json['time'] as String? ?? '').split(':');

    return Reminder(
      kind: kind,
      enabled: json['enabled'] as bool? ?? false,
      time: parts.length == 2
          ? TimeOfDay(
              hour: int.tryParse(parts[0]) ?? kind.defaultHour,
              minute: int.tryParse(parts[1]) ?? kind.defaultMinute,
            )
          : kind.defaultTime,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'kind': kind.name,
        'enabled': enabled,
        'time': storageValue,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Reminder && other.kind == kind && other.enabled == enabled && other.time == time;

  @override
  int get hashCode => Object.hash(kind, enabled, time);
}

/// All reminders together, as one immutable value.
@immutable
class ReminderSettings {
  const ReminderSettings({required this.reminders});

  ReminderSettings.defaults()
      : reminders = <ReminderKind, Reminder>{
          for (final ReminderKind kind in ReminderKind.values)
            kind: Reminder.defaults(kind),
        };

  final Map<ReminderKind, Reminder> reminders;

  Reminder operator [](ReminderKind kind) =>
      reminders[kind] ?? Reminder.defaults(kind);

  bool get anyEnabled => reminders.values.any((Reminder r) => r.enabled);

  int get enabledCount => reminders.values.where((Reminder r) => r.enabled).length;

  ReminderSettings withReminder(Reminder reminder) => ReminderSettings(
        reminders: <ReminderKind, Reminder>{...reminders, reminder.kind: reminder},
      );

  factory ReminderSettings.fromJson(List<dynamic> json) {
    final Map<ReminderKind, Reminder> parsed = <ReminderKind, Reminder>{
      for (final ReminderKind kind in ReminderKind.values) kind: Reminder.defaults(kind),
    };

    for (final dynamic entry in json) {
      try {
        final Reminder reminder =
            Reminder.fromJson((entry as Map<dynamic, dynamic>).cast<String, dynamic>());
        parsed[reminder.kind] = reminder;
      } on Object {
        // A malformed entry falls back to that reminder's default rather than
        // taking the whole settings screen down.
        continue;
      }
    }

    return ReminderSettings(reminders: parsed);
  }

  List<Map<String, dynamic>> toJson() =>
      reminders.values.map((Reminder r) => r.toJson()).toList(growable: false);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReminderSettings &&
          other.reminders.length == reminders.length &&
          other.reminders.entries.every(
            (MapEntry<ReminderKind, Reminder> e) => reminders[e.key] == e.value,
          );

  @override
  int get hashCode => Object.hashAll(reminders.values);
}
