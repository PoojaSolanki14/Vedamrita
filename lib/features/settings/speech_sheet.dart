import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/services/speech_service.dart';
import '../../core/theme/app_dimens.dart';
import '../../shared/models/app_settings.dart';
import '../../shared/models/content_model.dart';
import '../../shared/providers/settings_providers.dart';
import '../../shared/providers/speech_providers.dart';

/// Read-aloud settings: pace, and which voice.
///
/// ## Why there is a voice picker at all
///
/// The app tries to select a female voice, because that is what was asked for.
/// It cannot reliably *know* which voices are female: Android's `getVoices`
/// returns a name and a locale and no gender field, so the choice is made from
/// Google's own voice-pack naming convention and works only on devices using
/// Google's engine.
///
/// Rather than pretend that heuristic is reliable, this screen lets someone
/// hear each voice and pick. A sample button beside every option is the only
/// honest interface for a property the platform will not report.
class SpeechSheet extends ConsumerWidget {
  const SpeechSheet({super.key});

  /// Spoken when previewing. Short, and the same line every time so two voices
  /// can be compared without the text being a variable.
  static const String _sample = 'ॐ सर्वे भवन्तु सुखिनः';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings settings = ref.watch(settingsProvider);
    final SettingsNotifier notifier = ref.read(settingsProvider.notifier);
    final SpeechService speech = ref.watch(speechServiceProvider);

    final bool hindi = ref.watch(canSpeakProvider(SourceLanguage.hindi));
    final bool gujarati = ref.watch(canSpeakProvider(SourceLanguage.gujarati));

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (BuildContext context, ScrollController controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageH,
            AppSpacing.lg,
            AppSpacing.pageH,
            AppSpacing.xxl,
          ),
          children: <Widget>[
            Text('Read aloud', style: context.text.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Uses the speech engine already on your phone, so it works '
              'offline and on every verse.',
              style: context.text.bodySmall,
            ),

            if (!hindi && !gujarati) ...<Widget>[
              const SizedBox(height: AppSpacing.xl),
              const _Missing(
                title: 'No voices installed',
                body: 'Your device has no speech engine set up, so the speaker '
                    'buttons are hidden. Install Google Text-to-Speech and add '
                    'a Hindi voice under Settings → Accessibility → '
                    'Text-to-speech output.',
              ),
            ],

            const SizedBox(height: AppSpacing.xxl),
            Text('Pace', style: context.text.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Slower than talking speed by default — scripture read at '
              'conversational pace is hard to follow along with.',
              style: context.text.bodySmall,
            ),
            Slider(
              value: settings.speechRate,
              min: 0.2,
              max: 0.9,
              divisions: 14,
              label: _paceLabel(settings.speechRate),
              onChanged: notifier.setSpeechRate,
              onChangeEnd: (double v) => speech.speak(
                _sample,
                language: SourceLanguage.hindi,
                target: const SpeechTarget(
                  contentId: '_preview',
                  section: SpeechSection.original,
                ),
              ),
            ),
            Center(
              child: Text(_paceLabel(settings.speechRate), style: context.text.labelSmall),
            ),

            if (hindi) ...<Widget>[
              const SizedBox(height: AppSpacing.xxl),
              Text('Voice for Sanskrit and Hindi', style: context.text.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Sanskrit has no voice of its own on any device, so it is read '
                'by the Hindi one.',
                style: context.text.bodySmall,
              ),
              _VoiceList(
                language: SourceLanguage.hindi,
                selected: settings.speechVoice,
                onSelected: notifier.setSpeechVoice,
              ),
            ],

            if (gujarati) ...<Widget>[
              const SizedBox(height: AppSpacing.xxl),
              Text('Voice for Gujarati', style: context.text.titleMedium),
              _VoiceList(
                language: SourceLanguage.gujarati,
                selected: settings.speechVoice,
                onSelected: notifier.setSpeechVoice,
              ),
            ] else if (hindi) ...<Widget>[
              const SizedBox(height: AppSpacing.xl),
              const _Missing(
                title: 'No Gujarati voice',
                body: 'Gujarati meanings have no speaker button on this device. '
                    'Add the Gujarati voice under Settings → Accessibility → '
                    'Text-to-speech output → Install voice data.',
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _paceLabel(double rate) {
    if (rate <= 0.3) return 'Very slow';
    if (rate <= 0.42) return 'Slow — good for following along';
    if (rate <= 0.55) return 'Natural';
    if (rate <= 0.7) return 'Brisk';
    return 'Fast';
  }
}

/// The voices the engine has for one language, each with a preview.
class _VoiceList extends ConsumerWidget {
  const _VoiceList({
    required this.language,
    required this.selected,
    required this.onSelected,
  });

  final SourceLanguage language;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SpeechService speech = ref.watch(speechServiceProvider);

    return FutureBuilder<List<SpeechVoice>>(
      future: speech.voicesFor(language),
      builder: (BuildContext context, AsyncSnapshot<List<SpeechVoice>> snapshot) {
        final List<SpeechVoice> voices = snapshot.data ?? const <SpeechVoice>[];
        if (voices.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: Text(
              snapshot.connectionState == ConnectionState.waiting
                  ? 'Looking for voices…'
                  : 'This engine does not let the app list its voices. The '
                      'system default will be used.',
              style: context.text.bodySmall,
            ),
          );
        }

        // Likely-female first, since that is the stated preference — but every
        // voice is listed, because the guess is only a guess.
        final List<SpeechVoice> ordered = <SpeechVoice>[
          ...voices.where((SpeechVoice v) => v.looksFemale),
          ...voices.where((SpeechVoice v) => !v.looksFemale),
        ];

        return RadioGroup<String?>(
          groupValue: selected,
          onChanged: onSelected,
          child: Column(
          children: <Widget>[
            const RadioListTile<String?>(
              value: null,
              contentPadding: EdgeInsets.zero,
              title: Text('Choose for me'),
              subtitle: Text('Prefers a female voice where one can be identified'),
            ),
            for (final SpeechVoice voice in ordered)
              RadioListTile<String?>(
                value: voice.name,
                contentPadding: EdgeInsets.zero,
                title: Text(voice.name, style: context.text.bodyMedium),
                subtitle: voice.looksFemale
                    ? const Text('Likely female')
                    : null,
                secondary: IconButton(
                  tooltip: 'Hear it',
                  icon: const Icon(Icons.play_circle_outline_rounded),
                  onPressed: () async {
                    await speech.setPreferredVoice(voice.name);
                    await speech.speak(
                      language == SourceLanguage.gujarati
                          ? 'સર્વે સુખી થાઓ'
                          : SpeechSheet._sample,
                      language: language,
                      target: const SpeechTarget(
                        contentId: '_preview',
                        section: SpeechSection.original,
                      ),
                    );
                  },
                ),
              ),
          ],
          ),
        );
      },
    );
  }
}

class _Missing extends StatelessWidget {
  const _Missing({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: context.colors.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: context.colors.outline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.record_voice_over_outlined,
                  size: 17,
                  color: context.colors.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(title, style: context.text.titleSmall),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(body, style: context.text.bodySmall),
          ],
        ),
      );
}
