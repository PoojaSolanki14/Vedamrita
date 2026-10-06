import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/admin_models.dart';

/// Form and status building blocks for the admin panel.
///
/// The panel deliberately looks like the rest of the app rather than like a
/// dashboard bolted onto it. Partly because it is the same app, but mostly
/// because an editor that renders scripture in the same typeface the reader
/// sees is an editor where a badly wrapped line is visible while it is still
/// being typed.

// ---------------------------------------------------------------------------
// Publish state
// ---------------------------------------------------------------------------

/// Bundled / Edited / Added, as a badge.
///
/// Colour carries the same information as the text rather than replacing it —
/// three shades of pill with no words would make "safe to revert" and
/// "destroys the only copy" a colour-recall problem.
class PublishBadge extends StatelessWidget {
  const PublishBadge(this.state, {super.key});

  final PublishState state;

  @override
  Widget build(BuildContext context) {
    final Color tint = switch (state) {
      PublishState.bundled => context.colors.onSurfaceVariant,
      PublishState.edited => AppColors.saffron,
      PublishState.added => AppColors.success,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: context.isDark ? 0.18 : 0.12),
        borderRadius: AppRadius.chip,
      ),
      child: Text(
        state.label,
        style: context.text.labelSmall?.copyWith(
          color: context.isDark
              ? tint
              : Color.alphaBlend(tint.withValues(alpha: 0.85), Colors.black),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Validation
// ---------------------------------------------------------------------------

/// The issue list shown above the save button.
///
/// Errors and warnings are visually distinct and never interleaved: a warning
/// sitting between two blockers reads as a third blocker, and an editor that
/// cannot tell you which problems are stopping the save is an editor you argue
/// with.
class ValidationSummary extends StatelessWidget {
  const ValidationSummary(this.issues, {super.key});

  final List<ValidationIssue> issues;

  @override
  Widget build(BuildContext context) {
    if (issues.isEmpty) return const SizedBox.shrink();

    final List<ValidationIssue> errors = issues.errors;
    final List<ValidationIssue> warnings = issues.warnings;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (errors.isNotEmpty)
          _IssueBlock(
            issues: errors,
            tint: context.colors.error,
            icon: Icons.error_outline_rounded,
            title: errors.length == 1
                ? 'One thing to fix before this can be saved'
                : '${errors.length} things to fix before this can be saved',
          ),
        if (errors.isNotEmpty && warnings.isNotEmpty)
          const SizedBox(height: AppSpacing.md),
        if (warnings.isNotEmpty)
          _IssueBlock(
            issues: warnings,
            tint: AppColors.warning,
            icon: Icons.info_outline_rounded,
            title: 'Worth knowing — these will not stop the save',
          ),
      ],
    );
  }
}

class _IssueBlock extends StatelessWidget {
  const _IssueBlock({
    required this.issues,
    required this.tint,
    required this.icon,
    required this.title,
  });

  final List<ValidationIssue> issues;
  final Color tint;
  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: context.isDark ? 0.14 : 0.09),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: tint.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, size: 17, color: tint),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    title,
                    style: context.text.labelMedium?.copyWith(
                      color: tint,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final ValidationIssue issue in issues)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text('· ${issue.message}', style: context.text.bodySmall),
              ),
          ],
        ),
      );
}

// ---------------------------------------------------------------------------
// Fields
// ---------------------------------------------------------------------------

/// A labelled text field with an optional inline error and hint.
class AdminField extends StatelessWidget {
  const AdminField({
    required this.label,
    required this.controller,
    this.hint,
    this.helper,
    this.error,
    this.maxLines = 1,
    this.keyboardType,
    this.textStyle,
    this.enabled = true,
    this.onChanged,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;

  /// Why the field exists, in one line. Present on the fields where getting it
  /// wrong is invisible until it reaches a reader.
  final String? helper;

  final String? error;
  final int maxLines;
  final TextInputType? keyboardType;
  final TextStyle? textStyle;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label.toUpperCase(),
          style: context.text.labelSmall?.copyWith(
            letterSpacing: 1.0,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        TextField(
          controller: controller,
          maxLines: maxLines,
          // Clamped rather than a flat 3: a two-line field would assert with a
          // minimum taller than its maximum, which is how the tag and content-id
          // fields would have crashed the moment either editor opened.
          minLines: maxLines > 1 ? (maxLines < 3 ? maxLines : 3) : 1,
          keyboardType: keyboardType,
          enabled: enabled,
          style: textStyle ?? context.text.bodyLarge,
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: hint,
            errorText: error,
            filled: true,
            fillColor: context.colors.surfaceContainer,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide(color: context.colors.outline),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide(color: context.colors.outline),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
          ),
        ),
        if (helper != null && error == null) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(helper!, style: context.text.labelSmall),
        ],
      ],
    );
  }
}

/// A comma-separated list edited as one field.
///
/// Chips with individual delete buttons would be prettier. They would also make
/// pasting a tag list — the way these are actually authored — impossible.
class AdminListField extends StatelessWidget {
  const AdminListField({
    required this.label,
    required this.controller,
    this.helper,
    this.error,
    this.onChanged,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final String? helper;
  final String? error;
  final ValueChanged<String>? onChanged;

  /// Splits on commas and newlines, dropping empties. Pasting a JSON array's
  /// worth of ids therefore works without reformatting it first.
  static List<String> parse(String raw) => raw
      .split(RegExp(r'[,\n]'))
      .map((String s) => s.trim())
      .where((String s) => s.isNotEmpty)
      .toList(growable: false);

  static String format(List<String> values) => values.join(', ');

  @override
  Widget build(BuildContext context) => AdminField(
        label: label,
        controller: controller,
        helper: helper ?? 'Separate with commas.',
        error: error,
        maxLines: 2,
        onChanged: onChanged,
      );
}

/// A labelled switch row.
class AdminToggle extends StatelessWidget {
  const AdminToggle({
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(label, style: context.text.titleSmall),
                    if (subtitle != null)
                      Text(subtitle!, style: context.text.bodySmall),
                  ],
                ),
              ),
              Switch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      );
}

/// A section heading inside an editor form.
class AdminSection extends StatelessWidget {
  const AdminSection(this.title, {this.subtitle, super.key});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xxl, bottom: AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: context.text.titleMedium),
            if (subtitle != null) ...<Widget>[
              const SizedBox(height: 2),
              Text(subtitle!, style: context.text.bodySmall),
            ],
          ],
        ),
      );
}

// ---------------------------------------------------------------------------
// Notices
// ---------------------------------------------------------------------------

/// A tinted informational strip.
class AdminNotice extends StatelessWidget {
  const AdminNotice({
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.tint,
    this.action,
    super.key,
  });

  final String message;
  final IconData icon;
  final Color? tint;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final Color colour = tint ?? context.colors.onSurfaceVariant;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: context.isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colour.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 18, color: colour),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(message, style: context.text.bodySmall)),
          if (action != null) ...<Widget>[
            const SizedBox(width: AppSpacing.sm),
            action!,
          ],
        ],
      ),
    );
  }
}

/// A copyable monospace id.
class AdminIdChip extends StatelessWidget {
  const AdminIdChip(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context) => PressableScale(
        onTap: () {
          Clipboard.setData(ClipboardData(text: id));
          context.showSnack('Copied "$id"', icon: Icons.copy_rounded);
        },
        borderRadius: AppRadius.chip,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
          decoration: BoxDecoration(
            color: context.colors.surfaceContainer,
            borderRadius: AppRadius.chip,
            border: Border.all(color: context.colors.outline),
          ),
          child: Text(
            id,
            style: context.text.labelSmall?.copyWith(
              fontFamily: 'monospace',
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
      );
}

// ---------------------------------------------------------------------------
// Destructive confirmation
// ---------------------------------------------------------------------------

/// Confirms a revert or a delete, spelling out which one it is.
///
/// The two share a code path and a button, and are not remotely the same act.
/// [PublishState.revertConsequence] is rendered verbatim so the difference is
/// on screen at the one moment it matters, rather than something the admin has
/// to remember about the row they tapped.
Future<bool> confirmRevert(
  BuildContext context, {
  required String title,
  required PublishState state,
}) async {
  final bool destructive = state == PublishState.added;

  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: Text(destructive ? 'Delete "$title"?' : 'Revert "$title"?'),
      content: Text(state.revertConsequence),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: context.colors.error)
              : null,
          child: Text(destructive ? 'Delete' : 'Revert'),
        ),
      ],
    ),
  );

  return confirmed ?? false;
}
