import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/speech_service.dart';
import '../models/content_model.dart';

final Provider<SpeechService> speechServiceProvider =
    Provider<SpeechService>((Ref ref) => SpeechService.instance);

/// Resolves once the engine has reported which locales it has.
///
/// Everything that decides whether to *draw* a speaker button hangs off this
/// rather than off the service directly. Querying the service synchronously
/// would answer "no voices" for the whole first frame and never rebuild, so
/// every button would be permanently absent on a device that has them.
final FutureProvider<void> speechReadyProvider = FutureProvider<void>(
  (Ref ref) => ref.watch(speechServiceProvider).init(),
);

/// What is speaking right now, or null.
///
/// One stream for the whole app rather than per-button state: only one thing
/// can speak at a time, and a row of buttons each holding its own notion of
/// "am I playing" is how two of them end up showing a stop icon.
final StreamProvider<SpeechStatus> speakingProvider = StreamProvider<SpeechStatus>(
  (Ref ref) => ref.watch(speechServiceProvider).onSpeakingChanged,
);

/// What a given block is doing: idle, speaking, or paused.
final speechStateProvider = Provider.family<SpeechState, SpeechTarget>(
  (Ref ref, SpeechTarget target) =>
      (ref.watch(speakingProvider).value ?? const SpeechStatus.idle())
          .stateOf(target),
  isAutoDispose: true,
);

/// Whether the device can speak this language at all.
///
/// A false means the speaker button is not drawn. Gujarati packs genuinely are
/// missing on many devices, and a button that cannot work is worse than no
/// button — it looks like the app is broken rather than like the device is
/// missing a voice.
final canSpeakProvider = Provider.family<bool, SourceLanguage>(
  (Ref ref, SourceLanguage language) {
    // Rebuilds when init resolves; false until then, so nothing flashes.
    final bool ready = ref.watch(speechReadyProvider).hasValue;
    if (!ready) return false;
    return ref.watch(speechServiceProvider).isLanguageAvailable(language);
  },
  isAutoDispose: true,
);
