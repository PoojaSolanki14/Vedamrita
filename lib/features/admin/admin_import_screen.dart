import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/admin_models.dart';
import '../../shared/providers/admin_providers.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/repositories/seed_data_source.dart';
import 'admin_widgets.dart';

/// Pushes the bundled library into Firestore.
///
/// For standing a project up. The bundled JSON matches the Firestore schema
/// exactly, so this is a copy rather than a conversion.
///
/// The screen's job is to make one property unmistakable: **it does not
/// overwrite.** A bulk import that clobbered would be a single tap capable of
/// undoing months of edits, and there is no reading of "import the bundled
/// data" under which that should be possible. Documents that already exist are
/// counted and left alone, which also makes the button safe to press twice and
/// safe to press again after a partial failure.
class AdminImportScreen extends ConsumerWidget {
  const AdminImportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AdminImportState state = ref.watch(adminImportProvider);
    final bool offline = ref.watch(isOfflineProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Import bundled data')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.lg,
          AppSpacing.pageH,
          AppSpacing.huge,
        ),
        children: <Widget>[
          const AdminNotice(
            icon: Icons.shield_outlined,
            tint: AppColors.success,
            message:
                'Nothing is overwritten. Every document that already exists in '
                'Firestore is skipped and counted, so running this on a project '
                'you have already edited adds only what is missing.',
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Copies the categories, shlokas and festivals that ship inside the '
            'app into the matching Firestore collections. Scripture works are '
            'not included — they are loaded a chapter at a time from the asset '
            'bundle and have no Firestore layer.',
            style: context.text.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Seed version ${SeedDataSource.seedVersion}.',
            style: context.text.labelSmall,
          ),

          const SizedBox(height: AppSpacing.xxl),

          if (state.isRunning) ...<Widget>[
            LinearProgressIndicator(value: state.progress),
            const SizedBox(height: AppSpacing.md),
            Text(
              state.total == 0
                  ? 'Working out what is missing…'
                  : 'Written ${state.done} of ${state.total}',
              textAlign: TextAlign.center,
              style: context.text.bodySmall,
            ),
          ] else if (state.report != null)
            _Report(report: state.report!)
          else if (state.failure != null)
            AdminNotice(
              icon: Icons.error_outline_rounded,
              tint: context.colors.error,
              message: state.failure!.message,
            ),

          const SizedBox(height: AppSpacing.xl),

          if (!state.isRunning)
            FilledButton.icon(
              onPressed: offline
                  ? null
                  : () => ref.read(adminImportProvider.notifier).run(),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              icon: const Icon(Icons.cloud_upload_rounded),
              label: Text(state.report != null ? 'Run again' : 'Start import'),
            ),

          if (offline) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            const AdminNotice(
              icon: Icons.cloud_off_rounded,
              message: 'You are offline. An import needs a connection.',
            ),
          ],
        ],
      ),
    );
  }
}

class _Report extends StatelessWidget {
  const _Report({required this.report});

  final ImportReport report;

  @override
  Widget build(BuildContext context) {
    if (report.written == 0) {
      return AdminNotice(
        icon: Icons.check_circle_outline_rounded,
        tint: AppColors.success,
        message: report.skipped == 0
            ? 'Nothing to import.'
            : 'Everything was already there — all ${report.skipped} documents '
                'exist in Firestore and were left untouched.',
      );
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.check_circle_rounded,
                color: AppColors.success,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                '${report.written} documents imported',
                style: context.text.titleSmall,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _Line(label: 'Categories', value: report.categories),
          _Line(label: 'Shlokas', value: report.content),
          _Line(label: 'Festivals', value: report.festivals),
          if (report.skipped > 0) ...<Widget>[
            const Divider(height: AppSpacing.xxl),
            Text(
              '${report.skipped} already existed and were left alone.',
              style: context.text.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Row(
          children: <Widget>[
            Expanded(child: Text(label, style: context.text.bodyMedium)),
            Text('$value', style: context.text.titleSmall),
          ],
        ),
      );
}
