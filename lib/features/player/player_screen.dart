import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/helpers/formatters.dart';
import '../../core/router/app_router.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/providers/audio_providers.dart';

/// The expanded player, opened from the mini player.
///
/// Presented as a full-height sheet rather than a route so it dismisses with a
/// downward drag — the gesture people already expect from every music app —
/// and so the screen underneath stays mounted and scrolled where they left it.
class PlayerSheet extends ConsumerWidget {
  const PlayerSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const PlayerSheet(),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AudioPlayerState state = ref.watch(audioPlayerProvider);
    final AudioController controller = ref.read(audioControllerProvider);

    // Nothing loaded — close rather than render an empty player.
    if (!state.hasTrack) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Navigator.of(context).maybePop();
      });
      return const SizedBox.shrink();
    }

    final List<Color> gradient = AppColors.gradientFor('gayatri');

    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (BuildContext context, ScrollController scrollController) => DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: AppRadius.sheet,
        ),
        child: ClipRRect(
          borderRadius: AppRadius.sheet,
          child: SingleChildScrollView(
            controller: scrollController,
            physics: const ClampingScrollPhysics(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xxl,
                AppSpacing.md,
                AppSpacing.xxl,
                AppSpacing.xxxl,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  // Drag handle
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.colors.outline,
                      borderRadius: AppRadius.chip,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxl),

                  _Artwork(gradient: gradient, isPlaying: state.isPlaying),
                  const SizedBox(height: AppSpacing.xxxl),

                  Text(
                    state.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.display(
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      color: context.colors.onSurface,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    state.subtitle,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall,
                  ),

                  if (state.hasQueue) ...<Widget>[
                    const SizedBox(height: AppSpacing.md),
                    CountBadge(
                      label: '${state.queueIndex + 1} of ${state.queueLength}',
                    ),
                  ],

                  const SizedBox(height: AppSpacing.xxl),
                  _Scrubber(state: state, controller: controller),
                  const SizedBox(height: AppSpacing.lg),
                  _Transport(state: state, controller: controller),
                  const SizedBox(height: AppSpacing.xxl),
                  _SecondaryRow(state: state, controller: controller),

                  if (state.error != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      state.error!,
                      textAlign: TextAlign.center,
                      style: context.text.bodySmall?.copyWith(color: AppColors.error),
                    ),
                  ],

                  const SizedBox(height: AppSpacing.xl),
                  TextButton.icon(
                    onPressed: () {
                      final String? id = state.contentId;
                      Navigator.of(context).pop();
                      if (id != null) context.openShloka(id);
                    },
                    icon: const Icon(Icons.menu_book_rounded, size: 18),
                    label: const Text('Read along'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The pulsing ॐ disc that stands in for cover art.
///
/// Recitations have no artwork, and a grey placeholder box would make the
/// player look broken. A slowly breathing gradient disc reads as intentional.
class _Artwork extends StatelessWidget {
  const _Artwork({required this.gradient, required this.isPlaying});

  final List<Color> gradient;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    final double size = (context.screenWidth * 0.52).clamp(160.0, 240.0);

    return AnimatedScale(
      scale: isPlaying ? 1.0 : 0.94,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOut,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
          ),
          shape: BoxShape.circle,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: gradient.last.withValues(alpha: isPlaying ? 0.42 : 0.22),
              blurRadius: isPlaying ? 48 : 24,
              spreadRadius: isPlaying ? 4 : 0,
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          'ॐ',
          style: TextStyle(
            fontSize: size * 0.42,
            color: Colors.white,
            height: 1.25,
          ),
        ),
      ),
    );
  }
}

class _Scrubber extends StatefulWidget {
  const _Scrubber({required this.state, required this.controller});

  final AudioPlayerState state;
  final AudioController controller;

  @override
  State<_Scrubber> createState() => _ScrubberState();
}

class _ScrubberState extends State<_Scrubber> {
  /// Position being dragged to, or null when not dragging.
  ///
  /// Without this the thumb fights the position stream: the user drags right,
  /// the next stream tick snaps it back to the real position, and scrubbing
  /// feels broken.
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final AudioPlayerState state = widget.state;
    final bool seekable = state.duration > Duration.zero;
    final double value = _dragValue ?? state.progress;

    return Column(
      children: <Widget>[
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            trackHeight: 4,
          ),
          child: Slider(
            value: value.clamp(0.0, 1.0),
            onChanged: seekable ? (double v) => setState(() => _dragValue = v) : null,
            onChangeEnd: seekable
                ? (double v) {
                    widget.controller.seek(
                      Duration(milliseconds: (state.duration.inMilliseconds * v).round()),
                    );
                    setState(() => _dragValue = null);
                  }
                : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                Formatters.duration(
                  _dragValue == null
                      ? state.position
                      : Duration(
                          milliseconds:
                              (state.duration.inMilliseconds * _dragValue!).round(),
                        ),
                ),
                style: context.text.labelSmall,
              ),
              Text(Formatters.duration(state.duration), style: context.text.labelSmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _Transport extends StatelessWidget {
  const _Transport({required this.state, required this.controller});

  final AudioPlayerState state;
  final AudioController controller;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: <Widget>[
        IconButton(
          onPressed: state.hasQueue ? controller.previous : null,
          tooltip: 'Previous',
          icon: const Icon(Icons.skip_previous_rounded, size: 32),
        ),
        IconButton(
          onPressed: controller.skipBackward,
          tooltip: 'Back 10 seconds',
          icon: const Icon(Icons.replay_10_rounded, size: 28),
        ),
        GestureDetector(
          onTap: controller.togglePlayPause,
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: <Color>[AppColors.saffron, AppColors.gold],
              ),
              shape: BoxShape.circle,
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: AppColors.saffron.withValues(alpha: 0.36),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: state.isLoading
                ? const Padding(
                    padding: EdgeInsets.all(22),
                    child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white),
                  )
                : Icon(
                    state.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 40,
                  ),
          ),
        ),
        IconButton(
          onPressed: controller.skipForward,
          tooltip: 'Forward 10 seconds',
          icon: const Icon(Icons.forward_10_rounded, size: 28),
        ),
        IconButton(
          onPressed: state.hasNext ? controller.next : null,
          tooltip: 'Next',
          icon: const Icon(Icons.skip_next_rounded, size: 32),
        ),
      ],
    );
  }
}

/// Speed, repeat and sleep timer.
class _SecondaryRow extends ConsumerWidget {
  const _SecondaryRow({required this.state, required this.controller});

  final AudioPlayerState state;
  final AudioController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Color muted = context.colors.onSurfaceVariant;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: <Widget>[
        // Speed
        TextButton(
          onPressed: () {
            final int index = kPlaybackSpeeds.indexOf(state.speed);
            controller.setSpeed(
              kPlaybackSpeeds[(index + 1) % kPlaybackSpeeds.length],
            );
          },
          child: Text(
            '${state.speed == state.speed.roundToDouble() ? state.speed.toStringAsFixed(0) : state.speed}×',
            style: context.text.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: state.speed == 1.0 ? muted : AppColors.saffronDeep,
            ),
          ),
        ),

        // Repeat
        IconButton(
          onPressed: controller.cycleRepeat,
          tooltip: switch (state.repeat) {
            AudioRepeatMode.off => 'Repeat off',
            AudioRepeatMode.one => 'Repeat this verse',
            AudioRepeatMode.all => 'Repeat all',
          },
          icon: Icon(
            state.repeat == AudioRepeatMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            size: 23,
            color: state.repeat == AudioRepeatMode.off ? muted.withValues(alpha: 0.55) : AppColors.saffronDeep,
          ),
        ),

        // Sleep timer
        _SleepTimerButton(state: state, controller: controller),
      ],
    );
  }
}

class _SleepTimerButton extends StatefulWidget {
  const _SleepTimerButton({required this.state, required this.controller});

  final AudioPlayerState state;
  final AudioController controller;

  @override
  State<_SleepTimerButton> createState() => _SleepTimerButtonState();
}

class _SleepTimerButtonState extends State<_SleepTimerButton> {
  Timer? _ticker;

  @override
  void didUpdateWidget(covariant _SleepTimerButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTicker();
  }

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  /// The countdown label has to update once a second while a timer runs, but
  /// the player state only changes on playback events. A local ticker drives
  /// the label without pushing a state change through the whole player.
  void _syncTicker() {
    final bool active = widget.state.sleepTimerActive;
    if (active && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!active && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _openSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext context) => _SleepTimerSheet(
        state: widget.state,
        controller: widget.controller,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool active = widget.state.sleepTimerActive;

    return TextButton.icon(
      onPressed: _openSheet,
      icon: Icon(
        Icons.bedtime_outlined,
        size: 20,
        color: active
            ? AppColors.saffronDeep
            : context.colors.onSurfaceVariant.withValues(alpha: 0.75),
      ),
      label: Text(
        active ? Formatters.duration(widget.state.sleepTimerRemaining) : 'Sleep',
        style: context.text.labelMedium?.copyWith(
          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
          color: active ? AppColors.saffronDeep : context.colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _SleepTimerSheet extends StatelessWidget {
  const _SleepTimerSheet({required this.state, required this.controller});

  final AudioPlayerState state;
  final AudioController controller;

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
            Text('Sleep timer', style: context.text.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Playback pauses when the timer ends, so you can pick up where '
              'you left off.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.xl),

            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                for (final Duration preset in kSleepTimerPresets)
                  AppChip(
                    label: '${preset.inMinutes} min',
                    selected: false,
                    onTap: () {
                      controller.startSleepTimer(preset);
                      Navigator.of(context).pop();
                    },
                  ),
                AppChip(
                  label: 'End of verse',
                  selected: false,
                  icon: Icons.music_note_rounded,
                  onTap: () {
                    controller.sleepAfterCurrentTrack();
                    Navigator.of(context).pop();
                  },
                ),
              ],
            ),

            if (state.sleepTimerActive) ...<Widget>[
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    controller.cancelSleepTimer();
                    Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: Text(
                    'Cancel timer '
                    '(${Formatters.duration(state.sleepTimerRemaining)} left)',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
