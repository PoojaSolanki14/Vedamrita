import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/audio_service.dart';
import '../../core/services/firebase_service.dart';
import '../models/content_model.dart';
import 'core_providers.dart';
import 'downloads_providers.dart';

/// Live player state, seeded with the service's current value so the mini
/// player renders correctly the instant it is mounted.
final StreamProvider<AudioPlayerState> audioStateProvider =
    StreamProvider<AudioPlayerState>((Ref ref) {
  final AudioService service = ref.watch(audioServiceProvider);
  return service.stateStream;
});

final Provider<AudioPlayerState> audioPlayerProvider = Provider<AudioPlayerState>((Ref ref) {
  final AudioService service = ref.watch(audioServiceProvider);
  return ref.watch(audioStateProvider).maybeWhen(
        data: (AudioPlayerState state) => state,
        orElse: () => service.state,
      );
});

/// Whether a specific shloka is the one currently playing — lets each row show
/// its own state without every row watching the whole player.
final isPlayingContentProvider = Provider.family<bool, String>(
  (Ref ref, String contentId) {
    final AudioPlayerState state = ref.watch(audioPlayerProvider);
    return state.contentId == contentId && state.isPlaying;
  },
);

/// True when the given shloka is loaded, playing or paused.
final isActiveContentProvider = Provider.family<bool, String>(
  (Ref ref, String contentId) =>
      ref.watch(audioPlayerProvider).contentId == contentId,
);

class AudioController {
  const AudioController(this._ref);

  final Ref _ref;

  AudioService get _service => _ref.read(audioServiceProvider);

  /// Resolves a playable track for [content], preferring a downloaded file.
  ///
  /// Playing the local copy when one exists is the entire point of downloads:
  /// it works with no signal and costs no data. Returns null when the shloka
  /// has no recording at all — the common case in Phase 1 content.
  Future<AudioTrack?> _trackFor(ContentModel content) async {
    final String? localPath =
        await _ref.read(downloadsRepositoryProvider).localPathFor(content.id);

    if (localPath != null) {
      return AudioTrack(
        contentId: content.id,
        title: content.title,
        subtitle: content.subtitle,
        url: localPath,
        isLocal: true,
      );
    }

    final String? url = content.audioUrl;
    if (url == null || url.isEmpty) return null;

    return AudioTrack(
      contentId: content.id,
      title: content.title,
      subtitle: content.subtitle,
      url: url,
    );
  }

  /// Plays one shloka. Returns false when it has no recording.
  Future<bool> play(ContentModel content) async {
    final AudioTrack? track = await _trackFor(content);
    if (track == null) return false;

    await _service.playTrack(track);
    await _logPlay(content.id, queued: 1);
    return true;
  }

  /// Plays an entire category as a queue, starting at [startAt].
  ///
  /// Items without audio are skipped rather than inserted as silent gaps.
  /// Returns the number of tracks actually queued, so the caller can tell
  /// "nothing had audio" from "playing".
  Future<int> playAll(List<ContentModel> items, {ContentModel? startAt}) async {
    final List<AudioTrack> tracks = <AudioTrack>[];

    for (final ContentModel item in items) {
      final AudioTrack? track = await _trackFor(item);
      if (track != null) tracks.add(track);
    }

    if (tracks.isEmpty) return 0;

    int startIndex = 0;
    if (startAt != null) {
      final int found =
          tracks.indexWhere((AudioTrack t) => t.contentId == startAt.id);
      if (found != -1) startIndex = found;
    }

    await _service.playQueue(tracks, startIndex: startIndex);
    await _logPlay(tracks[startIndex].contentId, queued: tracks.length);
    return tracks.length;
  }

  Future<void> _logPlay(String contentId, {required int queued}) =>
      _ref.read(firebaseServiceProvider).logEvent(
        AnalyticsEvents.playAudio,
        parameters: <String, Object>{'content_id': contentId, 'queue_size': queued},
      );

  Future<void> togglePlayPause() => _service.togglePlayPause();
  Future<void> pause() => _service.pause();
  Future<void> stop() => _service.stop();
  Future<void> seek(Duration position) => _service.seek(position);
  Future<void> skipForward() => _service.skip(const Duration(seconds: 10));
  Future<void> skipBackward() => _service.skip(const Duration(seconds: -10));
  Future<void> next() => _service.next();
  Future<void> previous() => _service.previous();
  Future<void> setSpeed(double speed) => _service.setSpeed(speed);
  Future<void> cycleRepeat() => _service.cycleRepeat();

  void startSleepTimer(Duration duration) => _service.startSleepTimer(duration);
  void sleepAfterCurrentTrack() => _service.sleepAfterCurrentTrack();
  void cancelSleepTimer() => _service.cancelSleepTimer();
}

final Provider<AudioController> audioControllerProvider =
    Provider<AudioController>(AudioController.new);
