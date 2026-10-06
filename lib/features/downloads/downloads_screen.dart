import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/download_model.dart';
import '../../shared/providers/downloads_providers.dart';

/// Downloaded recitations and storage management.
///
/// Shows real, measured bytes rather than an estimate — someone deciding what
/// to delete needs to know what each item actually costs them.
class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  Future<void> _confirmDeleteAll(BuildContext context, WidgetRef ref) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Remove all downloads?'),
        content: const Text(
          'This frees up the storage used by downloaded recitations. The '
          'shlokas themselves stay available — only the audio is removed.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Remove all', style: TextStyle(color: context.colors.error)),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    await ref.read(downloadsControllerProvider).deleteAll();
    if (context.mounted) context.showSnack('All downloads removed');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<DownloadRecord>> downloads = ref.watch(downloadsProvider);
    final int bytes = ref.watch(downloadStorageBytesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Downloads'),
        actions: <Widget>[
          if (ref.watch(downloadCountProvider) > 0)
            IconButton(
              onPressed: () => _confirmDeleteAll(context, ref),
              tooltip: 'Remove all',
              icon: const Icon(Icons.delete_sweep_outlined, size: 22),
            ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: SafeArea(
        top: false,
        child: downloads.when(
          loading: () => const ContentListSkeleton(count: 4),
          error: (Object error, _) => const ErrorState(
            message: 'Your downloads could not be loaded.',
          ),
          data: (List<DownloadRecord> records) {
            if (records.isEmpty) {
              return const EmptyState(
                emoji: '⬇️',
                title: 'No downloads yet',
                message:
                    'Download a recitation from any shloka to listen without a '
                    'connection. Downloads play automatically when you are offline.',
              );
            }

            return ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageH,
                AppSpacing.lg,
                AppSpacing.pageH,
                AppSpacing.huge,
              ),
              children: <Widget>[
                _StorageSummary(bytes: bytes, count: records.length),
                const SizedBox(height: AppSpacing.xl),
                for (final DownloadRecord record in records) ...<Widget>[
                  _DownloadTile(record: record),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StorageSummary extends StatelessWidget {
  const _StorageSummary({required this.bytes, required this.count});

  final int bytes;
  final int count;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Row(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.info.withValues(alpha: context.isDark ? 0.18 : 0.12),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              alignment: Alignment.center,
              child: const Icon(Icons.sd_storage_outlined, size: 21, color: AppColors.info),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(formatBytes(bytes), style: context.text.titleLarge),
                  Text(
                    '$count ${count == 1 ? 'recitation' : 'recitations'} on this device',
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _DownloadTile extends ConsumerWidget {
  const _DownloadTile({required this.record});

  final DownloadRecord record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DownloadsController controller = ref.read(downloadsControllerProvider);

    return AppCard(
      onTap: record.isComplete ? () => context.openShloka(record.contentId) : null,
      padding: const EdgeInsets.all(AppSpacing.md + 2),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              DeityAvatar(categoryId: record.categoryId, emoji: '🎧', size: 44),
              const SizedBox(width: AppSpacing.md + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      record.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _statusLine(record),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: record.status == DownloadStatus.failed
                            ? AppColors.error
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              if (record.isActive)
                IconButton(
                  onPressed: () => controller.cancel(record.contentId),
                  tooltip: 'Cancel',
                  icon: const Icon(Icons.close_rounded, size: 20),
                )
              else
                IconButton(
                  onPressed: () async {
                    await controller.delete(record.contentId);
                    if (context.mounted) context.showSnack('Removed');
                  },
                  tooltip: 'Remove download',
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          if (record.isActive) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.xs),
              child: LinearProgressIndicator(
                value: record.sizeBytes > 0 ? record.progress : null,
                minHeight: 4,
                backgroundColor: context.colors.outline.withValues(alpha: 0.5),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _statusLine(DownloadRecord record) => switch (record.status) {
        DownloadStatus.complete => formatBytes(record.sizeBytes),
        DownloadStatus.downloading => record.sizeBytes > 0
            ? '${formatBytes(record.receivedBytes)} of ${formatBytes(record.sizeBytes)}'
            : 'Downloading…',
        DownloadStatus.pending => 'Waiting…',
        DownloadStatus.failed => record.error ?? 'Download failed',
      };
}
