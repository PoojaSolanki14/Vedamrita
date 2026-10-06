import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/services/speech_service.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/providers/speech_providers.dart';

/// Text that lights up the word currently being read aloud.
///
/// ## Why this needs no matching logic
///
/// The engine reports the position as a character range into *the string it was
/// given*, and that is the same string this widget is showing. So following
/// along is three substrings, not a search — no tokenising, no fuzzy matching
/// against a normalised copy, nothing that could drift out of step on a verse
/// with unusual punctuation.
///
/// ## When it does nothing
///
/// Word position comes from Android's `onRangeStart`, which needs API 26 and an
/// engine that implements it. Plenty do not. On those, the range stays null and
/// this renders as ordinary selectable text — the speech still works, it simply
/// is not followed. That is the right failure: a highlight that guessed where
/// the voice had reached would be worse than none, because someone reading
/// along would be pulled to the wrong line.
///
/// Selection is preserved. The reader has always let someone copy a single line
/// out of a verse, and losing that to gain a highlight would be a bad trade.
class SpokenText extends ConsumerWidget {
  const SpokenText({
    required this.text,
    required this.target,
    required this.style,
    super.key,
  });

  final String text;
  final SpeechTarget target;
  final TextStyle style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SpeechStatus status =
        ref.watch(speakingProvider).value ?? const SpeechStatus.idle();
    final (int, int)? range = status.rangeFor(target);

    if (range == null) {
      return SelectableText(text, style: style);
    }

    // The engine's offsets are into the string it was handed. Clamping rather
    // than trusting them: a mismatch would throw inside a build, and a verse
    // rendering at all matters more than a highlight being exact.
    final int start = range.$1.clamp(0, text.length);
    final int end = range.$2.clamp(start, text.length);

    return SelectableText.rich(
      TextSpan(
        style: style,
        children: <TextSpan>[
          TextSpan(text: text.substring(0, start)),
          TextSpan(
            text: text.substring(start, end),
            style: TextStyle(
              // A tinted ground rather than a colour change: recolouring
              // Devanagari at reading size makes the matras harder to see, and
              // the point is to help someone follow, not to restyle the verse.
              backgroundColor:
                  AppColors.saffron.withValues(alpha: context.isDark ? 0.34 : 0.30),
              color: context.colors.onSurface,
            ),
          ),
          TextSpan(text: text.substring(end)),
        ],
      ),
    );
  }
}
