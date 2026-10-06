import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../helpers/logger.dart';

/// How the player advances at the end of a track.
enum AudioRepeatMode {
  off,
  one,
  all;

  AudioRepeatMode get next => switch (this) {
        AudioRepeatMode.off => AudioRepeatMode.one,
        AudioRepeatMode.one => AudioRepeatMode.all,
        AudioRepeatMode.all => AudioRepeatMode.off,
      };

  LoopMode get loopMode => switch (this) {
        AudioRepeatMode.off => LoopMode.off,
        AudioRepeatMode.one => LoopMode.one,
        AudioRepeatMode.all => LoopMode.all,
      };
}

/// One entry in the playback queue.
@immutable
class AudioTrack {
  const AudioTrack({
    required this.contentId,
    required this.title,
    required this.subtitle,
    required this.url,
    this.isLocal = false,
  });

  final String contentId;
  final String title;
  final String subtitle;

  /// Remote URL, or an absolute file path when [isLocal].
  final String url;

  /// True when this resolves to a downloaded file rather than the network.
  final bool isLocal;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is AudioTrack && other.contentId == contentId;

  @override
  int get hashCode => contentId.hashCode;
}

/// Everything the player UI renders, as one immutable value.
@immutable
class AudioPlayerState {
  const AudioPlayerState({
    this.contentId,
    this.title = '',
    this.subtitle = '',
    this.isPlaying = false,
    this.isLoading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.speed = 1.0,
    this.repeat = AudioRepeatMode.off,
    this.queueLength = 0,
    this.queueIndex = 0,
    this.sleepTimerEnds,
    this.error,
  });

  final String? contentId;
  final String title;
  final String subtitle;
  final bool isPlaying;
  final bool isLoading;
  final Duration position;
  final Duration duration;
  final double speed;
  final AudioRepeatMode repeat;

  final int queueLength;
  final int queueIndex;

  /// Wall-clock time the sleep timer will pause playback, or null when unset.
  final DateTime? sleepTimerEnds;

  final String? error;

  bool get hasTrack => contentId != null;
  bool get hasQueue => queueLength > 1;
  bool get hasNext => queueIndex < queueLength - 1;
  bool get hasPrevious => queueIndex > 0;
  bool get sleepTimerActive => sleepTimerEnds != null;

  /// Time left on the sleep timer, floored at zero.
  Duration get sleepTimerRemaining {
    final DateTime? ends = sleepTimerEnds;
    if (ends == null) return Duration.zero;
    final Duration left = ends.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  /// Playback fraction, clamped so a zero duration cannot produce NaN and
  /// crash the progress bar.
  double get progress {
    if (duration.inMilliseconds <= 0) return 0;
    return (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
  }

  AudioPlayerState copyWith({
    String? contentId,
    String? title,
    String? subtitle,
    bool? isPlaying,
    bool? isLoading,
    Duration? position,
    Duration? duration,
    double? speed,
    AudioRepeatMode? repeat,
    int? queueLength,
    int? queueIndex,
    DateTime? sleepTimerEnds,
    String? error,
    bool clearError = false,
    bool clearTrack = false,
    bool clearSleepTimer = false,
  }) =>
      AudioPlayerState(
        contentId: clearTrack ? null : (contentId ?? this.contentId),
        title: clearTrack ? '' : (title ?? this.title),
        subtitle: clearTrack ? '' : (subtitle ?? this.subtitle),
        isPlaying: isPlaying ?? this.isPlaying,
        isLoading: isLoading ?? this.isLoading,
        position: position ?? this.position,
        duration: duration ?? this.duration,
        speed: speed ?? this.speed,
        repeat: repeat ?? this.repeat,
        queueLength: clearTrack ? 0 : (queueLength ?? this.queueLength),
        queueIndex: clearTrack ? 0 : (queueIndex ?? this.queueIndex),
        sleepTimerEnds: clearSleepTimer ? null : (sleepTimerEnds ?? this.sleepTimerEnds),
        error: clearError ? null : (error ?? this.error),
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AudioPlayerState &&
          other.contentId == contentId &&
          other.isPlaying == isPlaying &&
          other.isLoading == isLoading &&
          other.position == position &&
          other.duration == duration &&
          other.speed == speed &&
          other.repeat == repeat &&
          other.queueLength == queueLength &&
          other.queueIndex == queueIndex &&
          other.sleepTimerEnds == sleepTimerEnds &&
          other.error == error;

  @override
  int get hashCode => Object.hash(
        contentId,
        isPlaying,
        isLoading,
        position,
        duration,
        speed,
        repeat,
        queueLength,
        queueIndex,
        sleepTimerEnds,
        error,
      );
}

/// The audio engine.
///
/// Phase 2 moves this onto `just_audio_background`, which means playback now
/// continues when the app is backgrounded or the screen locks, and the OS
/// renders transport controls on the lock screen and in the notification
/// shade. That requires two things of this class:
///
/// 1. **Every source carries a [MediaItem] tag.** That tag is what the OS
///    reads to draw the title and artist. A source without one plays, but
///    shows a blank notification.
/// 2. **The player is a queue, not a single track.** Even a single shloka is
///    loaded as a one-item source list via `setAudioSources`, so next/previous
///    and "play whole category" need no separate code path.
///
/// Audio remains entirely optional: most content has no recording, and every
/// entry point checks before offering to play.
class AudioService {
  AudioService._();

  static final AudioService instance = AudioService._();

  final AudioPlayer _player = AudioPlayer();
  final StreamController<AudioPlayerState> _stateController =
      StreamController<AudioPlayerState>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions = <StreamSubscription<dynamic>>[];

  List<AudioTrack> _queue = const <AudioTrack>[];
  Timer? _sleepTimer;

  AudioPlayerState _state = const AudioPlayerState();
  AudioPlayerState get state => _state;
  Stream<AudioPlayerState> get stateStream => _stateController.stream;

  List<AudioTrack> get queue => _queue;

  bool _initialised = false;

  /// Initialises the background audio binding.
  ///
  /// Must run before `runApp` — `just_audio_background` swaps in a platform
  /// implementation that later `AudioPlayer` construction depends on.
  static Future<void> initBackground() async {
    if (kIsWeb) return; // No background service on web.

    try {
      await JustAudioBackground.init(
        androidNotificationChannelId: 'com.vedamrita.vedamrita.audio',
        androidNotificationChannelName: 'Recitation playback',
        androidNotificationChannelDescription:
            'Controls for the currently playing recitation',
        // Keeps the notification present while paused, so the user can resume
        // without reopening the app.
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: true,
        androidNotificationIcon: 'mipmap/ic_launcher',
      );
    } on Object catch (error, stack) {
      // Background audio failing must not stop the app from starting — it
      // degrades to foreground-only playback.
      Log.e('Background audio init failed', error: error, stackTrace: stack);
    }
  }

  Future<void> init() async {
    if (_initialised) return;

    try {
      final AudioSession session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.speech());
    } on Object catch (error) {
      Log.w('Audio session config failed: $error');
    }

    _subscriptions.addAll(<StreamSubscription<dynamic>>[
      _player.playerStateStream.listen(_onPlayerState),
      _player.positionStream.listen((Duration position) {
        _emit(_state.copyWith(position: position));
      }),
      _player.durationStream.listen((Duration? duration) {
        if (duration != null) _emit(_state.copyWith(duration: duration));
      }),
      // Advancing through the queue must update the title, the notification
      // and the mini player together.
      _player.currentIndexStream.listen(_onIndexChanged),
    ]);

    _initialised = true;
  }

  void _onPlayerState(PlayerState playerState) {
    final bool completed = playerState.processingState == ProcessingState.completed;

    _emit(
      _state.copyWith(
        isPlaying: playerState.playing && !completed,
        isLoading: playerState.processingState == ProcessingState.loading ||
            playerState.processingState == ProcessingState.buffering,
      ),
    );

    // At the end of the last track with repeat off, rewind and pause so the
    // play button restarts rather than sitting inert at the end.
    if (completed && _state.repeat == AudioRepeatMode.off) {
      unawaited(_player.seek(Duration.zero, index: 0));
      unawaited(_player.pause());
    }
  }

  void _onIndexChanged(int? index) {
    if (index == null || index < 0 || index >= _queue.length) return;
    final AudioTrack track = _queue[index];

    _emit(
      _state.copyWith(
        contentId: track.contentId,
        title: track.title,
        subtitle: track.subtitle,
        queueIndex: index,
        position: Duration.zero,
        clearError: true,
      ),
    );
  }

  void _emit(AudioPlayerState next) {
    if (next == _state) return; // Never wake the UI for an identical state.
    _state = next;
    if (!_stateController.isClosed) _stateController.add(next);
  }

  // ---------------------------------------------------------------------
  // Sources
  // ---------------------------------------------------------------------

  /// Builds a tagged source. The [MediaItem] is what the OS lock-screen and
  /// notification read — without it the controls appear blank.
  AudioSource _sourceFor(AudioTrack track) {
    final MediaItem tag = MediaItem(
      id: track.contentId,
      title: track.title,
      artist: track.subtitle.isEmpty ? 'Vedamrita' : track.subtitle,
      album: 'Vedamrita',
    );

    return track.isLocal
        ? AudioSource.file(track.url, tag: tag)
        : AudioSource.uri(Uri.parse(track.url), tag: tag);
  }

  // ---------------------------------------------------------------------
  // Playback
  // ---------------------------------------------------------------------

  /// Plays a single track, replacing any existing queue.
  ///
  /// Re-tapping the currently loaded track toggles play/pause rather than
  /// reloading it from the network.
  Future<void> playTrack(AudioTrack track) async {
    if (_state.contentId == track.contentId && _player.audioSource != null) {
      return _player.playing ? pause() : resume();
    }
    await playQueue(<AudioTrack>[track]);
  }

  /// Loads [tracks] and starts at [startIndex].
  ///
  /// This is the single entry point for playback — "play this shloka" is just
  /// a queue of one.
  Future<void> playQueue(List<AudioTrack> tracks, {int startIndex = 0}) async {
    await init();

    if (tracks.isEmpty) return;
    final int index = startIndex.clamp(0, tracks.length - 1);

    _queue = List<AudioTrack>.unmodifiable(tracks);

    _emit(
      _state.copyWith(
        contentId: tracks[index].contentId,
        title: tracks[index].title,
        subtitle: tracks[index].subtitle,
        isLoading: true,
        position: Duration.zero,
        duration: Duration.zero,
        queueLength: tracks.length,
        queueIndex: index,
        clearError: true,
      ),
    );

    try {
      await _player.setAudioSources(
        tracks.map(_sourceFor).toList(growable: false),
        initialIndex: index,
        initialPosition: Duration.zero,
      );
      await _player.setSpeed(_state.speed);
      await _player.setLoopMode(_state.repeat.loopMode);
      await _player.play();
    } on Object catch (error, stack) {
      Log.e('Playback failed', error: error, stackTrace: stack);
      _emit(
        _state.copyWith(
          isLoading: false,
          isPlaying: false,
          error: 'This recitation could not be played. Please try again.',
        ),
      );
    }
  }

  Future<void> pause() => _player.pause();
  Future<void> resume() => _player.play();
  Future<void> togglePlayPause() => _player.playing ? pause() : resume();

  Future<void> seek(Duration position) => _player.seek(position);

  /// Seeks relative to the current position, clamped to the track bounds.
  Future<void> skip(Duration delta) {
    final Duration target = _state.position + delta;
    if (target < Duration.zero) return seek(Duration.zero);
    if (_state.duration > Duration.zero && target > _state.duration) {
      return seek(_state.duration);
    }
    return seek(target);
  }

  Future<void> next() async {
    if (!_player.hasNext) return;
    await _player.seekToNext();
  }

  /// Previous behaves like every music player: restarts the current track if
  /// more than three seconds in, otherwise moves back one.
  Future<void> previous() async {
    if (_state.position > const Duration(seconds: 3) || !_player.hasPrevious) {
      return seek(Duration.zero);
    }
    await _player.seekToPrevious();
  }

  Future<void> setSpeed(double speed) async {
    _emit(_state.copyWith(speed: speed));
    await _player.setSpeed(speed);
  }

  Future<void> cycleRepeat() async {
    final AudioRepeatMode mode = _state.repeat.next;
    _emit(_state.copyWith(repeat: mode));
    await _player.setLoopMode(mode.loopMode);
  }

  // ---------------------------------------------------------------------
  // Sleep timer
  // ---------------------------------------------------------------------

  /// Pauses playback after [duration].
  ///
  /// Pauses rather than stops, so someone who drifts off mid-recitation and
  /// comes back later resumes from where they were instead of the beginning.
  void startSleepTimer(Duration duration) {
    _sleepTimer?.cancel();

    _emit(_state.copyWith(sleepTimerEnds: DateTime.now().add(duration)));

    _sleepTimer = Timer(duration, () async {
      await pause();
      _sleepTimer = null;
      _emit(_state.copyWith(clearSleepTimer: true));
      Log.i('Sleep timer elapsed — paused');
    });
  }

  /// Pauses at the end of the current track.
  void sleepAfterCurrentTrack() {
    final Duration remaining = _state.duration - _state.position;
    if (remaining <= Duration.zero) return;
    // A second of slack so the timer lands after the track genuinely ends
    // rather than clipping its final syllable.
    startSleepTimer(remaining + const Duration(seconds: 1));
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _emit(_state.copyWith(clearSleepTimer: true));
  }

  // ---------------------------------------------------------------------
  // Teardown
  // ---------------------------------------------------------------------

  /// Unloads everything and dismisses the notification.
  Future<void> stop() async {
    cancelSleepTimer();
    _queue = const <AudioTrack>[];
    await _player.stop();
    _emit(const AudioPlayerState());
  }

  Future<void> dispose() async {
    _sleepTimer?.cancel();
    for (final StreamSubscription<dynamic> sub in _subscriptions) {
      await sub.cancel();
    }
    _subscriptions.clear();
    await _player.dispose();
    await _stateController.close();
  }
}

/// Sleep timer presets offered in the player sheet.
const List<Duration> kSleepTimerPresets = <Duration>[
  Duration(minutes: 5),
  Duration(minutes: 10),
  Duration(minutes: 15),
  Duration(minutes: 30),
  Duration(minutes: 45),
  Duration(minutes: 60),
];

/// Playback speeds. Deliberately short — recitation is not a podcast, and a
/// 2x Sanskrit chant is useful to nobody.
const List<double> kPlaybackSpeeds = <double>[0.75, 1.0, 1.25, 1.5];

/// True when [path] points at a readable local file.
bool localFileExists(String path) {
  if (kIsWeb) return false;
  try {
    return File(path).existsSync();
  } on Object {
    return false;
  }
}
