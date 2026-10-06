import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/services/speech_service.dart';
import '../../shared/models/content_model.dart';
import '../../shared/providers/speech_providers.dart';

/// The speaker on a reader section.
///
/// Draws nothing at all when the device has no voice for the language. That is
/// the important behaviour rather than a detail: `gu-IN` is genuinely absent on
/// a lot of Android devices, and a speaker that does nothing when tapped reads
/// as a broken app rather than as a missing voice pack.
///
/// While speaking it becomes a stop button, because the second thing anyone
/// wants after starting speech is to stop it — and because the platform gives
/// no progress to show, so a spinner would be a lie about how much is left.
class SpeakButton extends ConsumerWidget {
  const SpeakButton({
    required this.text,
    required this.language,
    required this.target,
    this.size = 20,
    super.key,
  });

  final String text;
  final SourceLanguage language;
  final SpeechTarget target;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(canSpeakProvider(language))) return const SizedBox.shrink();
    if (text.trim().isEmpty) return const SizedBox.shrink();

    final SpeechState state = ref.watch(speechStateProvider(target));
    final SpeechService speech = ref.watch(speechServiceProvider);
    final bool active = state != SpeechState.idle;

    final Widget icon = Icon(
      switch (state) {
        SpeechState.idle => Icons.volume_up_rounded,
        SpeechState.speaking => Icons.pause_rounded,
        SpeechState.paused => Icons.play_arrow_rounded,
      },
      size: size,
      color: active ? context.colors.primary : context.colors.onSurfaceVariant,
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton(
          tooltip: switch (state) {
            SpeechState.speaking => 'Pause',
            SpeechState.paused => 'Continue',
            SpeechState.idle => 'Read aloud in ${language.englishLabel}'
                '${SpeechService.isApproximate(language) ? ' (Hindi voice)' : ''}',
          },
              onPressed: () {
            HapticFeedback.selectionClick();
            switch (state) {
              // A real pause: the engine keeps the word offset and carries on
              // from it, rather than restarting a forty-verse Chalisa.
              case SpeechState.speaking:
                speech.pause();
              case SpeechState.paused:
                speech.resume();
              case SpeechState.idle:
                speech.speak(text, language: language, target: target);
            }
          },
          icon: state == SpeechState.speaking
              // A slow pulse is the only honest progress indicator available:
              // the engine reports no position, so anything proportional would
              // be invented.
              ? icon
                  .animate(onPlay: (AnimationController c) => c.repeat(reverse: true))
                  .fadeIn(duration: 600.ms)
                  .then()
                  .fade(begin: 1, end: 0.45, duration: 600.ms)
              : icon,
        ),

        // Stop only appears once there is something to stop. Showing it
        // permanently would put a dead control beside every section in the app.
        if (active)
          IconButton(
            tooltip: 'Stop',
                  onPressed: () {
              HapticFeedback.selectionClick();
              speech.stop();
            },
            icon: Icon(
              Icons.stop_rounded,
              size: size,
              color: context.colors.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// The one-line caveat shown under a section spoken by a borrowed voice.
///
/// Only appears for Sanskrit and Awadhi, and only when speech is actually
/// available — there is no point explaining a substitution to someone who is
/// not being offered the button in the first place.
class SpeechCaveat extends ConsumerWidget {
  const SpeechCaveat({required this.language, super.key});

  final SourceLanguage language;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!SpeechService.isApproximate(language)) return const SizedBox.shrink();
    if (!ref.watch(canSpeakProvider(language))) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        // Stated plainly. No engine speaks Sanskrit, and someone hearing a
        // softened visarga should know why rather than assume the app is wrong.
        'Read aloud by the Hindi voice — no device speaks Sanskrit, so the '
        'pronunciation is close but not exact.',
        style: context.text.labelSmall,
      ),
    );
  }
}
