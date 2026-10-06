import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/helpers/formatters.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/admin_models.dart';
import '../../shared/providers/admin_providers.dart';
import '../../shared/utils/result.dart';
import 'admin_widgets.dart';

/// The change log.
///
/// Records who, what and when — not the before-and-after. Storing full document
/// snapshots would make this the largest collection in the project and turn a
/// content-management feature into a bad version-control system. What this is
/// for is the question actually asked when something looks wrong on a reader's
/// screen: *who touched this, and when*.
class AdminAuditScreen extends ConsumerWidget {
  const AdminAuditScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<Result<List<AuditEntry>>> log = ref.watch(adminAuditProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Change log')),
      body: log.when(
        loading: () => const ContentListSkeleton(),
        error: (Object error, StackTrace stack) =>
            const ErrorState(message: 'The change log could not be read.'),
        data: (Result<List<AuditEntry>> result) => result.when(
          failure: (AppFailure failure) => Padding(
            padding: const EdgeInsets.all(AppSpacing.pageH),
            child: AdminNotice(
              icon: Icons.info_outline_rounded,
              message: '${failure.message}\n\n'
                  'Reading the log needs the admin claim, the same as writing '
                  'does. If saving works and this does not, the rules in '
                  'firestore.rules are behind the deployed ones.',
            ),
          ),
          success: (List<AuditEntry> entries) => entries.isEmpty
              ? const EmptyState(
                  emoji: '📋',
                  title: 'Nothing yet',
                  message:
                      'Every edit, revert and import made through this panel is '
                      'recorded here.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageH,
                    AppSpacing.lg,
                    AppSpacing.pageH,
                    AppSpacing.huge,
                  ),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (BuildContext context, int index) =>
                      _AuditRow(entry: entries[index]),
                ),
        ),
      ),
    );
  }
}

class _AuditRow extends StatelessWidget {
  const _AuditRow({required this.entry});

  final AuditEntry entry;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color tint) = switch (entry.action) {
      AuditAction.created => (Icons.add_circle_outline_rounded, AppColors.success),
      AuditAction.updated => (Icons.edit_outlined, AppColors.saffron),
      AuditAction.reverted => (Icons.undo_rounded, AppColors.info),
      AuditAction.deleted => (Icons.delete_outline_rounded, AppColors.error),
      AuditAction.imported => (Icons.cloud_upload_outlined, AppColors.info),
    };

    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 20, color: tint),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  entry.summary?.isNotEmpty ?? false
                      ? entry.summary!
                      : entry.documentId,
                  style: context.text.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  '${entry.action.label} · ${entry.collection}',
                  style: context.text.bodySmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        entry.actor,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelSmall,
                      ),
                    ),
                    Text(
                      Formatters.relativeDate(entry.at),
                      style: context.text.labelSmall,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
