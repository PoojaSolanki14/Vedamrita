import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/reminder_settings.dart';
import '../../shared/providers/notification_providers.dart';
import 'settings_widgets.dart';

/// Daily reminder configuration.
///
/// Reminders are opt-in and off by default. An app that starts notifying you
/// on install has decided your attention is its property; this one asks first,
/// and asks at the moment you reach for the switch rather than on launch.
class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    ReminderKind kind, {
    required bool enabled,
  }) async {
    final bool ok = await ref
        .read(remindersProvider.notifier)
        .setEnabled(kind, enabled: enabled);

    if (!context.mounted) return;

    if (!ok) {
      // The switch stays off because the request was denied — say so, and say
      // where to fix it, rather than letting it flip back with no explanation.
      context.showSnack(
        'Notifications are turned off for Vedamrita. Enable them in your '
        'device settings to use reminders.',
        icon: Icons.notifications_off_outlined,
        duration: const Duration(seconds: 4),
      );
    }
  }

  Future<void> _toggleEkadashi(
    BuildContext context,
    WidgetRef ref, {
    required bool enabled,
  }) async {
    final bool ok = await ref
        .read(ekadashiRemindersProvider.notifier)
        .setEnabled(enabled: enabled);

    if (!context.mounted) return;

    if (!ok) {
      context.showSnack(
        'Notifications are turned off for Vedamrita. Enable them in your '
        'device settings to use reminders.',
        icon: Icons.notifications_off_outlined,
        duration: const Duration(seconds: 4),
      );
      return;
    }

    if (enabled) {
      // Turning this on triggers a panchang search, which takes a moment and
      // needs the network. Saying so beats a switch that flips and appears to
      // do nothing at all for several seconds.
      context.showSnack(
        'Finding the next Agiyaras dates...',
        icon: Icons.brightness_2_outlined,
      );
    }
  }

  Future<void> _pickEkadashiTime(BuildContext context, WidgetRef ref) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: ref.read(ekadashiRemindersProvider).time,
    );
    if (picked == null || !context.mounted) return;
    await ref.read(ekadashiRemindersProvider.notifier).setTime(picked);
  }

  Future<void> _toggleFestivals(
    BuildContext context,
    WidgetRef ref, {
    required bool enabled,
  }) async {
    final bool ok = await ref
        .read(festivalRemindersProvider.notifier)
        .setEnabled(enabled: enabled);

    if (!context.mounted || ok) return;

    context.showSnack(
      'Notifications are turned off for Vedamrita. Enable them in your '
      'device settings to use reminders.',
      icon: Icons.notifications_off_outlined,
      duration: const Duration(seconds: 4),
    );
  }

  Future<void> _pickFestivalTime(BuildContext context, WidgetRef ref) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: ref.read(festivalRemindersProvider).time,
      helpText: 'When on the day?',
    );

    if (picked == null || !context.mounted) return;
    await ref.read(festivalRemindersProvider.notifier).setTime(picked);
  }

  Future<void> _pickTime(
    BuildContext context,
    WidgetRef ref,
    Reminder reminder,
  ) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: reminder.time,
      helpText: 'When should we remind you?',
    );

    if (picked == null || !context.mounted) return;
    await ref.read(remindersProvider.notifier).setTime(reminder.kind, picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ReminderSettings settings = ref.watch(remindersProvider);
    final bool available = ref.watch(notificationsAvailableProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: SafeArea(
        top: false,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.only(bottom: AppSpacing.huge),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageH,
                AppSpacing.lg,
                AppSpacing.pageH,
                AppSpacing.sm,
              ),
              child: Text(
                available
                    ? 'Set a quiet daily nudge. Reminders are off until you turn '
                        'them on, and you can change the time whenever you like.'
                    : 'Reminders are not available on this platform.',
                style: context.text.bodyMedium?.copyWith(height: 1.6),
              ),
            ),

            if (available) ...<Widget>[
              for (final ReminderKind kind in ReminderKind.values)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageH,
                    AppSpacing.sm,
                    AppSpacing.pageH,
                    AppSpacing.sm,
                  ),
                  child: _ReminderCard(
                    reminder: settings[kind],
                    onToggle: (bool value) =>
                        _toggle(context, ref, kind, enabled: value),
                    onPickTime: () => _pickTime(context, ref, settings[kind]),
                  ),
                ),

              const SettingsSectionTitle('Festivals'),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageH,
                  0,
                  AppSpacing.pageH,
                  AppSpacing.sm,
                ),
                child: _FestivalReminderCard(
                  settings: ref.watch(festivalRemindersProvider),
                  onToggle: (bool value) => _toggleFestivals(context, ref, enabled: value),
                  onPickTime: () => _pickFestivalTime(context, ref),
                  onPickDaysBefore: (int days) =>
                      ref.read(festivalRemindersProvider.notifier).setDaysBefore(days),
                ),
              ),

              const SettingsSectionTitle('Agiyaras'),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageH,
                  0,
                  AppSpacing.pageH,
                  AppSpacing.sm,
                ),
                child: _EkadashiReminderCard(
                  settings: ref.watch(ekadashiRemindersProvider),
                  onToggle: (bool value) => _toggleEkadashi(context, ref, enabled: value),
                  onPickTime: () => _pickEkadashiTime(context, ref),
                  onToggleDayBefore: (bool value) => ref
                      .read(ekadashiRemindersProvider.notifier)
                      .setNotifyDayBefore(value: value),
                ),
              ),

              const SettingsSectionTitle('Troubleshooting'),
              SettingsGroup(
                children: <Widget>[
                  SettingsTile(
                    icon: Icons.notifications_active_outlined,
                    title: 'Send a test notification',
                    subtitle: 'Check reminders work on this device',
                    onTap: () async {
                      await ref.read(notificationServiceProvider).showTestNotification();
                      if (context.mounted) {
                        context.showSnack('Test notification sent');
                      }
                    },
                  ),
                ],
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageH,
                  AppSpacing.lg,
                  AppSpacing.pageH,
                  0,
                ),
                child: Text(
                  'Some phones — Xiaomi, Oppo, Vivo, OnePlus and Samsung in '
                  'particular — stop background alarms to save battery. If a '
                  'reminder does not arrive, allow Vedamrita to run in the '
                  'background in your device settings.',
                  style: context.text.bodySmall?.copyWith(height: 1.55),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Festival reminders: one switch, a time, and how far ahead.
///
/// Deliberately a single control for the whole calendar rather than a switch
/// per festival. Seventeen toggles would be a configuration screen; what people
/// want is "tell me when a festival is coming", and the ones they do not keep
/// cost them one notification a year.
class _FestivalReminderCard extends StatelessWidget {
  const _FestivalReminderCard({
    required this.settings,
    required this.onToggle,
    required this.onPickTime,
    required this.onPickDaysBefore,
  });

  final FestivalReminderSettings settings;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPickTime;
  final ValueChanged<int> onPickDaysBefore;

  @override
  Widget build(BuildContext context) {
    final bool on = settings.enabled;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: (on ? AppColors.saffron : context.colors.onSurfaceVariant)
                      .withValues(alpha: context.isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.xs + 2),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.celebration_outlined,
                  size: 19,
                  color: on ? AppColors.saffronDeep : context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.md + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text('Festival mornings', style: context.text.titleSmall),
                    const SizedBox(height: 1),
                    Text(
                      'A note when a festival in the calendar comes round',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              Switch(value: on, onChanged: onToggle),
            ],
          ),

          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: on ? CrossFadeState.showFirst : CrossFadeState.showSecond,
            firstChild: Column(
              children: <Widget>[
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: <Widget>[
                    Expanded(child: Text('At', style: context.text.bodySmall)),
                    PressableScale(
                      onTap: onPickTime,
                      borderRadius: AppRadius.chip,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.sm + 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.saffron
                              .withValues(alpha: context.isDark ? 0.20 : 0.13),
                          borderRadius: AppRadius.chip,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Icon(
                              Icons.schedule_rounded,
                              size: 15,
                              color: AppColors.saffronDeep,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Text(
                              settings.time.format(context),
                              style: context.text.labelMedium?.copyWith(
                                color: AppColors.saffronDeep,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    children: <Widget>[
                      for (final int days in FestivalReminderSettings.daysBeforeOptions)
                        AppChip(
                          label: FestivalReminderSettings(daysBefore: days)
                              .daysBeforeLabel,
                          selected: settings.daysBefore == days,
                          onTap: () => onPickDaysBefore(days),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            secondChild: const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// Ekadashi reminders: one switch, a time, and an optional evening-before note.
///
/// ## Why there is no "which Ekadashi" control
///
/// There are twenty-four a year and each has its own name — Nirjala,
/// Devshayani, Vaikuntha — so a list of them would be a configuration screen.
/// Anyone who keeps the fast keeps all of them; anyone who keeps only the
/// famous ones is already served by the festival switch, which carries those.
class _EkadashiReminderCard extends StatelessWidget {
  const _EkadashiReminderCard({
    required this.settings,
    required this.onToggle,
    required this.onPickTime,
    required this.onToggleDayBefore,
  });

  final EkadashiReminderSettings settings;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPickTime;
  final ValueChanged<bool> onToggleDayBefore;

  @override
  Widget build(BuildContext context) {
    final bool on = settings.enabled;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: (on ? AppColors.gold : context.colors.onSurfaceVariant)
                      .withValues(alpha: context.isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.xs + 2),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.brightness_2_outlined,
                  size: 19,
                  color: on ? AppColors.gold : context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.md + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text('Agiyaras (Ekadashi)', style: context.text.titleSmall),
                    const SizedBox(height: 1),
                    Text(
                      'The eleventh tithi, twice each lunar month',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              Switch(value: on, onChanged: onToggle),
            ],
          ),

          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: on ? CrossFadeState.showFirst : CrossFadeState.showSecond,
            firstChild: Column(
              children: <Widget>[
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: <Widget>[
                    Expanded(child: Text('At', style: context.text.bodySmall)),
                    PressableScale(
                      onTap: onPickTime,
                      borderRadius: AppRadius.chip,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.sm + 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.gold
                              .withValues(alpha: context.isDark ? 0.20 : 0.14),
                          borderRadius: AppRadius.chip,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Icon(
                              Icons.schedule_rounded,
                              size: 15,
                              color: AppColors.gold,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Text(
                              settings.time.format(context),
                              style: context.text.labelMedium?.copyWith(
                                color: AppColors.gold,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            'Also remind me on Dashami',
                            style: context.text.bodySmall?.copyWith(
                              color: context.colors.onSurface,
                            ),
                          ),
                          Text(
                            'At 7pm the evening before, when the last meal is taken',
                            style: context.text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: settings.notifyDayBefore,
                      onChanged: onToggleDayBefore,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      Icons.info_outline_rounded,
                      size: 14,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Dates come from the panchang for the location the '
                        'calendar is using, and are found a few months at a '
                        'time. Vaishnava and Smarta traditions occasionally keep '
                        'Ekadashi a day apart, so check against the panchang '
                        'your family keeps.',
                        style: context.text.bodySmall?.copyWith(height: 1.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            secondChild: const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({
    required this.reminder,
    required this.onToggle,
    required this.onPickTime,
  });

  final Reminder reminder;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPickTime;

  @override
  Widget build(BuildContext context) {
    final bool on = reminder.enabled;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: (on ? AppColors.saffron : context.colors.onSurfaceVariant)
                      .withValues(alpha: context.isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.xs + 2),
                ),
                alignment: Alignment.center,
                child: Icon(
                  reminder.kind.icon,
                  size: 19,
                  color: on ? AppColors.saffronDeep : context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.md + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(reminder.kind.label, style: context.text.titleSmall),
                    const SizedBox(height: 1),
                    Text(
                      reminder.kind.description,
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              Switch(value: on, onChanged: onToggle),
            ],
          ),

          // The time row only appears once the reminder is on — offering to
          // set a time for something that will never fire is noise.
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: on ? CrossFadeState.showFirst : CrossFadeState.showSecond,
            firstChild: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.lg),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Every day at',
                      style: context.text.bodySmall,
                    ),
                  ),
                  PressableScale(
                    onTap: onPickTime,
                    borderRadius: AppRadius.chip,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.sm + 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.saffron
                            .withValues(alpha: context.isDark ? 0.20 : 0.13),
                        borderRadius: AppRadius.chip,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(
                            Icons.schedule_rounded,
                            size: 15,
                            color: AppColors.saffronDeep,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            // Formatted against the device locale, so a user on
                            // a 24-hour clock sees 19:30 rather than 7:30 PM.
                            reminder.time.format(context),
                            style: context.text.labelMedium?.copyWith(
                              color: AppColors.saffronDeep,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            secondChild: const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
