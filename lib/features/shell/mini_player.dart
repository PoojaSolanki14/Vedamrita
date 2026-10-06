import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../shared/providers/audio_providers.dart';
import '../player/player_screen.dart';

/// The persistent audio bar above the bottom navigation.
///
/// Collapses to nothing when no track is loaded, which is the common case in
/// Phase 1 — most seed shlokas have no recording yet. Reserving 64px on every
/// screen for a feature the content does not support would be a permanent tax.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AudioPlayerState state = ref.watch(audioPlayerProvider);

    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: state.hasTrack
          ? _PlayerBar(state: state)
          : const SizedBox(width: double.infinity),
    );
  }
}

class _PlayerBar extends ConsumerWidget {
  const _PlayerBar({required this.state});

  final AudioPlayerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AudioController controller = ref.read(audioControllerProvider);

    return Material(
      color: context.colors.surface,
      child: InkWell(
        // Tapping the bar opens the full player, matching every music app.
        onTap: () => PlayerSheet.show(context),
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: context.colors.outline)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              LinearProgressIndicator(
                value: state.progress,
                minHeight: 2,
                backgroundColor: context.colors.outline.withValues(alpha: 0.4),
                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.saffron),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: <Color>[AppColors.saffron, AppColors.gold],
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'ॐ',
                        style: TextStyle(fontSize: 18, color: Colors.white, height: 1.3),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            state.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall,
                          ),
                          Text(
                            _statusLine(state),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.labelSmall,
                          ),
                        ],
                      ),
                    ),
                    if (state.isLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                      )
                    else
                      IconButton(
                        onPressed: controller.togglePlayPause,
                        tooltip: state.isPlaying ? 'Pause' : 'Play',
                        icon: Icon(
                          state.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          size: 28,
                        ),
                      ),
                    if (state.hasNext)
                      IconButton(
                        onPressed: controller.next,
                        tooltip: 'Next',
                        icon: const Icon(Icons.skip_next_rounded, size: 24),
                      )
                    else
                      IconButton(
                        onPressed: controller.stop,
                        tooltip: 'Close player',
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _statusLine(AudioPlayerState state) {
    if (state.isLoading) return 'Loading…';
    if (state.sleepTimerActive) return 'Sleep timer on';
    if (state.hasQueue) return '${state.queueIndex + 1} of ${state.queueLength}';
    return state.isPlaying ? 'Now playing' : 'Paused';
  }
}
