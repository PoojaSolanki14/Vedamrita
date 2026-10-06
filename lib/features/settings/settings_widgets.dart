import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/providers/settings_providers.dart';

/// Building blocks for the settings screens.

class SettingsSectionTitle extends StatelessWidget {
  const SettingsSectionTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH + AppSpacing.xs,
          AppSpacing.xxl,
          AppSpacing.pageH,
          AppSpacing.sm,
        ),
        child: Text(
          title.toUpperCase(),
          style: context.text.labelSmall?.copyWith(
            letterSpacing: 1.1,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
}

/// A card grouping related tiles, with hairline dividers between them.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
        child: AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              for (int i = 0; i < children.length; i++) ...<Widget>[
                children[i],
                if (i < children.length - 1)
                  Divider(
                    height: 1,
                    indent: 56,
                    color: context.colors.outline.withValues(alpha: 0.6),
                  ),
              ],
            ],
          ),
        ),
      );
}

class SettingsTile extends StatelessWidget {
  const SettingsTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.destructive = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final Color foreground = destructive ? context.colors.error : context.colors.onSurface;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.lg - 2,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              icon,
              size: 21,
              color: destructive ? context.colors.error : context.colors.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    style: context.text.titleSmall?.copyWith(color: foreground),
                  ),
                  if (subtitle != null) ...<Widget>[
                    const SizedBox(height: 1),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null)
              trailing!
            else if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: context.colors.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}

class SettingsSwitchTile extends StatelessWidget {
  const SettingsSwitchTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SettingsTile(
        icon: icon,
        title: title,
        subtitle: subtitle,
        onTap: () => onChanged(!value),
        trailing: Switch(value: value, onChanged: onChanged),
      );
}

/// One option in a [SettingsOptionSheet].
class SettingsOption<T> {
  const SettingsOption({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// A bottom sheet for picking one value from a small set.
class SettingsOptionSheet<T> extends StatelessWidget {
  const SettingsOptionSheet({
    required this.title,
    required this.current,
    required this.options,
    required this.onSelected,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final T current;
  final List<SettingsOption<T>> options;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.sm,
          AppSpacing.pageH,
          AppSpacing.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: context.text.titleLarge),
            if (subtitle != null) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              Text(subtitle!, style: context.text.bodySmall),
            ],
            const SizedBox(height: AppSpacing.lg),
            for (final SettingsOption<T> option in options)
              InkWell(
                onTap: () {
                  onSelected(option.value);
                  Navigator.of(context).pop();
                },
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg - 2),
                  child: Row(
                    children: <Widget>[
                      if (option.icon != null) ...<Widget>[
                        Icon(
                          option.icon,
                          size: 20,
                          color: context.colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.lg),
                      ],
                      Expanded(
                        child: Text(option.label, style: context.text.bodyLarge),
                      ),
                      if (option.value == current)
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 21,
                          color: AppColors.saffron,
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The text-size sheet.
///
/// Shows a live Devanagari preview above the control. A number or a label
/// alone ("Large") cannot tell a reader whether the Sanskrit will actually be
/// comfortable — showing the real script at the real size can.
class FontSizeSheet extends ConsumerWidget {
  const FontSizeSheet({super.key});

  static const String _preview = 'ॐ भूर्भुवः स्वः\nतत्सवितुर्वरेण्यम्';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppFontScale current =
        ref.watch(settingsProvider.select((s) => s.fontScale));

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.sm,
          AppSpacing.pageH,
          AppSpacing.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Text size', style: context.text.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Applies to scripture and meanings. Buttons and labels stay the same size.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.xl),

            // Live preview
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.xl),
              decoration: BoxDecoration(
                color: context.colors.surfaceContainer,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: AppTypography.sanskrit(
                  scale: current.factor,
                  baseSize: 20,
                  color: context.colors.onSurface,
                ),
                child: const Text(_preview),
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                for (final AppFontScale scale in AppFontScale.values)
                  AppChip(
                    label: scale.label,
                    selected: scale == current,
                    onTap: () => ref.read(settingsProvider.notifier).setFontScale(scale),
                  ),
              ],
            ),

            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
