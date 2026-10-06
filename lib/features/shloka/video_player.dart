import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/video_model.dart';

/// The embedded player, its transport and its progress bar.
///
/// ## Three things the official embed will not do, and what is done instead
///
/// **Related videos cannot be switched off.** YouTube changed the meaning of
/// `rel=0` in 2018: it no longer means "show none", only "restrict them to the
/// same channel". No embedder is permitted to remove the end screen. So the
/// moment the video ends, [_EndOverlay] is painted over the player — the grid
/// is never seen, and the replay a reader actually wants is the only thing on
/// offer.
///
/// **The chrome cannot be restyled**, so it is switched off entirely
/// (`showControls: false`) and the app draws its own. That is also what makes
/// mute and volume reachable without hunting inside the video surface.
///
/// **Position is pushed, not ticked.** `videoStateStream` is the only truthful
/// source; driving the progress bar from a local ticker would drift away from
/// the real position on every buffer and every seek.
class VideoPlayerCard extends StatefulWidget {
  const VideoPlayerCard({required this.video, super.key});

  final YoutubeVideo video;

  @override
  State<VideoPlayerCard> createState() => _VideoPlayerCardState();
}

class _VideoPlayerCardState extends State<VideoPlayerCard> {
  late final YoutubePlayerController _controller;
  StreamSubscription<YoutubeVideoState>? _stateSub;

  bool _muted = false;
  bool _playing = true;
  bool _ended = false;
  double _volume = 100;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  /// True while the reader is dragging the bar, so incoming positions do not
  /// fight the thumb under their finger.
  bool _scrubbing = false;
  double _scrubValue = 0;

  /// Set when the uploader has disabled embedding — a refusal by the video
  /// rather than a fault here, and the one case where sending someone to
  /// YouTube is the right answer rather than a cop-out.
  bool _embeddingBlocked = false;

  @override
  void initState() {
    super.initState();
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.video.id,
      startSeconds: widget.video.startSeconds?.toDouble(),
      autoPlay: true,
      params: const YoutubePlayerParams(
        showControls: false,
        showFullscreenButton: true,
        // Does not remove related videos — nothing can. It keeps them to the
        // same channel, which is strictly better than nothing while the end
        // overlay does the real work.
        strictRelatedVideos: true,
        enableCaption: false,
      ),
    );

    _controller.listen((YoutubePlayerValue value) {
      if (!mounted) return;

      final bool playing = value.playerState == PlayerState.playing;
      if (playing != _playing) setState(() => _playing = playing);

      final bool ended = value.playerState == PlayerState.ended;
      if (ended != _ended) setState(() => _ended = ended);

      final Duration length = value.metaData.duration;
      if (length != Duration.zero && length != _duration) {
        setState(() => _duration = length);
      }

      if (value.error == YoutubeError.notEmbeddable ||
          value.error == YoutubeError.videoNotFound) {
        if (!_embeddingBlocked) setState(() => _embeddingBlocked = true);
      }
    });

    _stateSub = _controller.videoStateStream.listen((YoutubeVideoState state) {
      if (!mounted || _scrubbing) return;
      setState(() => _position = state.position);
    });
  }

  @override
  void dispose() {
    unawaited(_stateSub?.cancel());
    // Without this the WebView keeps playing audio after the reader is popped.
    unawaited(_controller.close());
    super.dispose();
  }

  Future<void> _togglePlay() async {
    unawaited(HapticFeedback.selectionClick());
    if (_playing) {
      await _controller.pauseVideo();
    } else {
      await _controller.playVideo();
    }
  }

  Future<void> _replay() async {
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _ended = false;
      _position = Duration.zero;
    });
    await _controller.seekTo(seconds: 0, allowSeekAhead: true);
    await _controller.playVideo();
  }

  Future<void> _toggleMute() async {
    unawaited(HapticFeedback.selectionClick());
    if (_muted) {
      await _controller.unMute();
    } else {
      await _controller.mute();
    }
    if (mounted) setState(() => _muted = !_muted);
  }

  /// Steps the player's own volume, which is separate from the device's.
  ///
  /// Stepping rather than a second slider: one slider in this card is already
  /// competing with the page scroll, and 20% steps reach either end in five
  /// taps.
  Future<void> _nudgeVolume(int delta) async {
    final double next = (_volume + delta).clamp(0, 100).toDouble();
    setState(() => _volume = next);
    await _controller.setVolume(next.round());

    // Raising the volume on a muted player should unmute it, or the button
    // appears to do nothing.
    if (_muted && delta > 0) {
      await _controller.unMute();
      if (mounted) setState(() => _muted = false);
    }
  }

  static String _clock(Duration d) {
    final int minutes = d.inMinutes;
    final String seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    if (_embeddingBlocked) return _Blocked(title: widget.video.title);

    final double max =
        _duration.inMilliseconds == 0 ? 1 : _duration.inMilliseconds.toDouble();
    final double value = _scrubbing
        ? _scrubValue
        : _position.inMilliseconds.toDouble().clamp(0, max);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // Full-bleed. Inside the page gutter the video was noticeably smaller
        // than the phone allows, for no benefit — once somebody has chosen to
        // watch, the surface is the point.
        Stack(
          children: <Widget>[
            YoutubePlayer(controller: _controller, aspectRatio: 16 / 9),
            if (_ended) Positioned.fill(child: _EndOverlay(onReplay: _replay)),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // Drawn by the app because the YouTube chrome is off — and
              // because a scrub bar is the one control a recitation genuinely
              // needs, to go back over a line.
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                ),
                child: Slider(
                  value: value,
                  max: max,
                  onChangeStart: (double v) => setState(() {
                    _scrubbing = true;
                    _scrubValue = v;
                  }),
                  onChanged: (double v) => setState(() => _scrubValue = v),
                  onChangeEnd: _seek,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      _clock(Duration(milliseconds: value.round())),
                      style: context.text.labelSmall,
                    ),
                    Text(
                      _duration == Duration.zero ? '—' : _clock(_duration),
                      style: context.text.labelSmall,
                    ),
                  ],
                ),
              ),
              Row(
                children: <Widget>[
                  IconButton(
                    tooltip: _ended ? 'Play again' : (_playing ? 'Pause' : 'Play'),
                    onPressed: _ended ? _replay : _togglePlay,
                    icon: Icon(
                      _ended
                          ? Icons.replay_rounded
                          : (_playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded),
                    ),
                  ),
                  IconButton(
                    tooltip: _muted ? 'Unmute' : 'Mute',
                    onPressed: _toggleMute,
                    icon: Icon(
                      _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Volume down',
                    onPressed: _volume <= 0 ? null : () => _nudgeVolume(-20),
                    icon: const Icon(Icons.remove_rounded, size: 20),
                  ),
                  Text('${_volume.round()}%', style: context.text.labelSmall),
                  IconButton(
                    tooltip: 'Volume up',
                    onPressed: _volume >= 100 ? null : () => _nudgeVolume(20),
                    icon: const Icon(Icons.add_rounded, size: 20),
                  ),
                ],
              ),
              Text(widget.video.title, style: context.text.titleSmall),
              if (widget.video.channel != null)
                Text(widget.video.channel!, style: context.text.bodySmall),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _seek(double v) async {
    await _controller.seekTo(seconds: v / 1000, allowSeekAhead: true);
    if (!mounted) return;

    final double max =
        _duration.inMilliseconds == 0 ? 1 : _duration.inMilliseconds.toDouble();
    setState(() {
      _scrubbing = false;
      _position = Duration(milliseconds: v.round());
      // Scrubbing back out of the end screen is a resume, not a replay.
      if (v < max - 500) _ended = false;
    });
  }
}

/// Covers the player the moment the video ends.
///
/// Its real job is hiding YouTube's related-video grid, which no embedder is
/// permitted to switch off. Painting over it is the only way to keep a
/// devotional reader from being handed a wall of unrelated thumbnails, and it
/// doubles as the replay control.
class _EndOverlay extends StatelessWidget {
  const _EndOverlay({required this.onReplay});

  final VoidCallback onReplay;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Colors.black.withValues(alpha: 0.93),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              IconButton(
                onPressed: onReplay,
                iconSize: 52,
                color: Colors.white,
                icon: const Icon(Icons.replay_circle_filled_rounded),
              ),
              const SizedBox(height: AppSpacing.xs),
              const Text(
                'Play again',
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
            ],
          ),
        ),
      );
}

/// Shown when the uploader has disabled embedding.
class _Blocked extends StatelessWidget {
  const _Blocked({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
        child: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 18,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Text(title, style: context.text.titleSmall)),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'The owner of this video has turned off playing it inside other '
                'apps. That is their setting rather than a fault here — it has '
                'to be watched on YouTube.',
                style: context.text.bodySmall,
              ),
            ],
          ),
        ),
      );
}
