import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/learning_model.dart';
import '../../shared/providers/learning_providers.dart';

/// How to say it.
///
/// ## Why this guide describes sounds instead of playing them
///
/// The obvious way to teach pronunciation is a recording per letter. There are
/// no recordings — the audio stack has been built and wired since Phase 2 and
/// no `audioUrl` is populated yet — so a guide that depends on audio would ship
/// as fifty silent buttons.
///
/// Describing the sound instead turns out not to be a compromise. "The tongue
/// curls back and its underside touches the ridge behind the teeth" is a thing
/// a reader can *do*, and doing it is what fixes ट versus त. A recording lets
/// someone hear the difference; an instruction lets them make it. When
/// recordings land, they go beside this rather than replacing it.
class PronunciationScreen extends ConsumerWidget {
  const PronunciationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<PronunciationGuide> guide =
        ref.watch(pronunciationGuideProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('How to say it')),
      body: guide.when(
        loading: () => const ContentListSkeleton(),
        error: (Object error, StackTrace stack) =>
            const ErrorState(message: 'The pronunciation guide could not be loaded.'),
        data: (PronunciationGuide guide) {
          if (guide.isEmpty) {
            return const EmptyState(
              emoji: '🔤',
              title: 'Nothing to show',
              message: 'The pronunciation guide is missing from this build.',
            );
          }

          return ListView(
            padding: const EdgeInsets.only(bottom: AppSpacing.huge),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageH,
                  AppSpacing.lg,
                  AppSpacing.pageH,
                  0,
                ),
                child: Text(
                  'Sanskrit is written the way it is spoken — one letter, one '
                  'sound, always. Once you know the sounds you can read any '
                  'verse aloud, including ones you have never seen.',
                  style: context.text.bodyMedium,
                ),
              ),

              const _Heading('Vowels', 'Length changes the word, not the mood'),
              _LetterGrid(letters: guide.vowels),

              for (final ArticulationGroup group in guide.groups) ...<Widget>[
                _Heading(
                  '${group.englishName}  ·  ${group.sanskritName}',
                  group.description,
                ),
                if (group.tip != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pageH,
                      0,
                      AppSpacing.pageH,
                      AppSpacing.md,
                    ),
                    child: _Tip(group.tip!),
                  ),
                _LetterGrid(letters: group.letters),
              ],

              const _Heading('Rules worth knowing', 'The handful that change meaning'),
              for (final PronunciationRule rule in guide.rules)
                _RuleCard(rule: rule),
            ],
          );
        },
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.subtitle);

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.xxl,
          AppSpacing.pageH,
          AppSpacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: context.text.titleLarge),
            const SizedBox(height: 2),
            Text(subtitle, style: context.text.bodySmall),
          ],
        ),
      );
}

class _Tip extends StatelessWidget {
  const _Tip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.md + 2),
        decoration: BoxDecoration(
          color: AppColors.info.withValues(alpha: context.isDark ? 0.14 : 0.08),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Icon(Icons.lightbulb_outline_rounded, size: 16, color: AppColors.info),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(text, style: context.text.bodySmall)),
          ],
        ),
      );
}

/// The letters of one row, each with its sound and — where there is a specific
/// one — the mistake it attracts.
class _LetterGrid extends StatelessWidget {
  const _LetterGrid({required this.letters});

  final List<PronunciationLetter> letters;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
        child: Column(
          children: <Widget>[
            for (final PronunciationLetter letter in letters)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md + 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SizedBox(
                        width: 52,
                        child: Text(
                          letter.letter,
                          textAlign: TextAlign.center,
                          style: AppTypography.sanskrit(
                            scale: 1,
                            baseSize: 26,
                            color: context.colors.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              letter.transliteration,
                              style: AppTypography.transliteration(
                                scale: 1,
                                baseSize: 16,
                                color: context.colors.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(letter.sounds, style: context.text.bodySmall),
                            if (letter.mistake != null) ...<Widget>[
                              const SizedBox(height: AppSpacing.sm),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  const Icon(
                                    Icons.error_outline_rounded,
                                    size: 14,
                                    color: AppColors.warning,
                                  ),
                                  const SizedBox(width: AppSpacing.xs + 2),
                                  Expanded(
                                    child: Text(
                                      letter.mistake!,
                                      style: context.text.labelSmall?.copyWith(
                                        color: AppColors.warning,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({required this.rule});

  final PronunciationRule rule;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          0,
          AppSpacing.pageH,
          AppSpacing.sm,
        ),
        child: AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(rule.title, style: context.text.titleSmall),
              const SizedBox(height: AppSpacing.xs),
              Text(rule.body, style: context.text.bodyMedium),
              if (rule.example != null) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: context.colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        rule.example!,
                        style: AppTypography.sanskrit(
                          scale: 1,
                          baseSize: 18,
                          color: context.colors.onSurface,
                        ),
                      ),
                      if (rule.exampleTransliteration != null) ...<Widget>[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          rule.exampleTransliteration!,
                          style: AppTypography.transliteration(
                            scale: 1,
                            baseSize: 14,
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      );
}
