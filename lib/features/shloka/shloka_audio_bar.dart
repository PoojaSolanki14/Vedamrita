import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/helpers/formatters.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/content_model.dart';
import '../../shared/models/download_model.dart';
import '../../shared/providers/audio_providers.dart';
import '../../shared/providers/downloads_providers.dart';
import '../player/player_screen.dart';

/// The in-reader audio row.
///
/// Rendered only when [ContentModel.hasAudio]. Before this shloka is the loaded
/// track it is a single "Listen" button plus a download control; once playing
/// it expands to transport controls. That keeps the reader uncluttered for the
/// majority of users who come to read rather than listen.
class ShlokaAudioBar extends ConsumerWidget {
  const ShlokaAudioBar({required this.content, super.key});

  final ContentModel content;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AudioPlayerState state = ref.watch(audioPlayerProvider);
    final AudioController controller = ref.read(audioControllerProvider);
    final bool isActive = state.contentId == content.id;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.pageH,
        vertical: AppSpacing.xs,
      ),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: isActive
                      ? _NowPlayingLabel(state: state)
                      : _ListenButton(
                          onTap: () async {
                            final bool started = await controller.play(content);
                            if (!started && context.mounted) {
                              context.showSnack(
                                'No recitation is available for this shloka yet.',
                              );
                            }
                          },
                        ),
                ),
                _DownloadButton(content: content),
              ],
            ),
            if (isActive) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              _Transport(state: state, controller: controller),
            ],
          ],
        ),
      ),
    );
  }
}

class _ListenButton extends StatelessWidget {
  const _ListenButton({required this.onTap});

  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) => PressableScale(
        onTap: onTap,
        child: Row(
          children: <Widget>[
            Container(
              width: 42,
              height: 42,
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: <Color>[AppColors.saffron, AppColors.gold]),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 25),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text('Listen to the recitation', style: context.text.titleSmall),
                  Text('Tap to play', style: context.text.labelSmall),
                ],
              ),
            ),
          ],
        ),
      );
}

class _NowPlayingLabel extends StatelessWidget {
  const _NowPlayingLabel({required this.state});

  final AudioPlayerState state;

  @override
  Widget build(BuildContext context) => Row(
        children: <Widget>[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.saffron.withValues(alpha: context.isDark ? 0.2 : 0.13),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.graphic_eq_rounded, color: AppColors.saffronDeep, size: 21),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  state.isLoading
                      ? 'Loading…'
                      : (state.isPlaying ? 'Now playing' : 'Paused'),
                  style: context.text.titleSmall,
                ),
                Text(
                  '${Formatters.duration(state.position)} / '
                  '${Formatters.duration(state.duration)}',
                  style: context.text.labelSmall,
                ),
              ],
            ),
          ),
        ],
      );
}

class _Transport extends StatelessWidget {
  const _Transport({required this.state, required this.controller});

  final AudioPlayerState state;
  final AudioController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            trackHeight: 3,
          ),
          child: Slider(
            value: state.progress,
            onChanged: state.duration > Duration.zero
                ? (double value) => controller.seek(
                      Duration(
                        milliseconds: (state.duration.inMilliseconds * value).round(),
                      ),
                    )
                : null,
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: <Widget>[
            IconButton(
              onPressed: controller.skipBackward,
              tooltip: 'Back 10 seconds',
              icon: const Icon(Icons.replay_10_rounded, size: 24),
            ),
            GestureDetector(
              onTap: controller.togglePlayPause,
              child: Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: <Color>[AppColors.saffron, AppColors.gold]),
                  shape: BoxShape.circle,
                ),
                child: state.isLoading
                    ? const Padding(
                        padding: EdgeInsets.all(15),
                        child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                      )
                    : Icon(
                        state.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
              ),
            ),
            IconButton(
              onPressed: controller.skipForward,
              tooltip: 'Forward 10 seconds',
              icon: const Icon(Icons.forward_10_rounded, size: 24),
            ),
            IconButton(
              onPressed: () => PlayerSheet.show(context),
              tooltip: 'Open player',
              icon: const Icon(Icons.expand_less_rounded, size: 26),
            ),
          ],
        ),
        if (state.error != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            state.error!,
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(color: AppColors.error),
          ),
        ],
      ],
    );
  }
}

/// Download / delete control for a single recitation.
class _DownloadButton extends ConsumerWidget {
  const _DownloadButton({required this.content});

  final ContentModel content;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DownloadRecord? record = ref.watch(downloadRecordProvider(content.id));
    final DownloadsController controller = ref.read(downloadsControllerProvider);

    // In flight — show progress and let the user cancel.
    if (record != null && record.isActive) {
      return IconButton(
        onPressed: () => controller.cancel(content.id),
        tooltip: 'Cancel download',
        icon: SizedBox(
          width: 22,
          height: 22,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              CircularProgressIndicator(
                // An unknown total renders as indeterminate rather than a
                // wrong number.
                value: record.sizeBytes > 0 ? record.progress : null,
                strokeWidth: 2.2,
              ),
              const Icon(Icons.close_rounded, size: 11),
            ],
          ),
        ),
      );
    }

    if (record != null && record.isComplete) {
      return IconButton(
        onPressed: () async {
          await controller.delete(content.id);
          if (context.mounted) context.showSnack('Download removed');
        },
        tooltip: 'Downloaded — tap to remove',
        icon: const Icon(
          Icons.download_done_rounded,
          size: 21,
          color: AppColors.success,
        ),
      );
    }

    return IconButton(
      onPressed: () async {
        final bool ok = await controller.download(content);
        if (!context.mounted) return;
        context.showSnack(
          ok ? 'Saved for offline listening' : 'Could not download this recitation.',
          icon: ok ? Icons.download_done_rounded : Icons.error_outline_rounded,
        );
      },
      tooltip: 'Download for offline',
      icon: Icon(
        Icons.download_outlined,
        size: 21,
        color: context.colors.onSurfaceVariant,
      ),
    );
  }
}
