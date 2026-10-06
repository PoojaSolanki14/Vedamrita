import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/helpers/devanagari.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/content_model.dart';
import '../../shared/models/learning_model.dart';
import '../../shared/providers/learning_providers.dart';
import '../../shared/providers/settings_providers.dart';

/// The two learning sections the reader can add to a verse.
///
/// Both are **collapsed by default and absent when there is nothing to show.**
/// That is the rule the whole Phase 8 layer runs on: word glosses exist for a
/// dozen verses out of hundreds, so a section that always rendered would be a
/// dead control on almost every screen in the app. The reader asks first.
///
/// Collapsed-by-default is a separate decision from present-only-when-useful.
/// The reader screen exists to show a verse and its meaning; a grammatical
/// breakdown pushed above the fold would change what the screen is for. Someone
/// who wants it opens it, and it stays open for as long as they are on that
/// verse.

// ---------------------------------------------------------------------------
// Word by word
// ---------------------------------------------------------------------------

/// Per-word Sanskrit glosses, where they have been authored.
class WordByWordSection extends ConsumerStatefulWidget {
  const WordByWordSection({required this.contentId, super.key});

  final String contentId;

  @override
  ConsumerState<WordByWordSection> createState() => _WordByWordSectionState();
}

class _WordByWordSectionState extends ConsumerState<WordByWordSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<WordByWord?> gloss =
        ref.watch(wordByWordProvider(widget.contentId));

    final WordByWord? words = gloss.value;
    // The common case. Not an empty state, not a "coming soon" — nothing at all.
    if (words == null || words.isEmpty) return const SizedBox.shrink();

    final AppLanguage language =
        ref.watch(settingsProvider.select((s) => s.preferredLanguage));
    final double scale = ref.watch(fontScaleProvider);

    return _Expandable(
      accent: AppColors.gold,
      label: 'शब्दार्थ',
      englishLabel: 'Word by word',
      trailing: '${words.words.length} words',
      open: _open,
      onToggle: () => setState(() => _open = !_open),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final WordGloss word in words.words)
            _WordRow(word: word, language: language, scale: scale),
          if (words.note != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _Note(words.note!),
          ],
        ],
      ),
    );
  }
}

class _WordRow extends StatelessWidget {
  const _WordRow({required this.word, required this.language, required this.scale});

  final WordGloss word;
  final AppLanguage language;
  final double scale;

  @override
  Widget build(BuildContext context) {
    // The reader's chosen meaning language leads; the other is not shown here.
    // Two columns of translation per word turns a gloss into a table nobody
    // reads.
    final String meaning = word.forLanguage(language);
    final TextStyle meaningStyle = language == AppLanguage.gujarati
        ? AppTypography.gujarati(scale: scale, baseSize: 15, color: context.colors.onSurface)
        : AppTypography.hindi(scale: scale, baseSize: 15, color: context.colors.onSurface);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: AppSpacing.sm,
            children: <Widget>[
              Text(
                word.devanagari,
                style: AppTypography.sanskrit(
                  scale: scale,
                  baseSize: 17,
                  color: context.colors.onSurface,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  word.transliteration,
                  style: AppTypography.transliteration(
                    scale: 1,
                    baseSize: 13,
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(meaning, style: meaningStyle),
          if (word.english != null || word.grammar != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                <String>[
                  if (word.english != null) word.english!,
                  if (word.grammar != null) word.grammar!,
                ].join('  ·  '),
                style: context.text.labelSmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: context.colors.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              Icons.auto_stories_outlined,
              size: 15,
              color: context.colors.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(text, style: context.text.bodySmall)),
          ],
        ),
      );
}

// ---------------------------------------------------------------------------
// Pronunciation
// ---------------------------------------------------------------------------

/// The verse broken into written units, each with its romanisation.
///
/// Unlike the gloss above, this needs no authored data — it is derived from the
/// Devanagari — so it appears on every verse in the app, including any added
/// through the admin panel after this was written. The only precondition is
/// that there is Devanagari to break down.
class PronunciationSection extends ConsumerStatefulWidget {
  const PronunciationSection({required this.content, super.key});

  final ContentModel content;

  @override
  ConsumerState<PronunciationSection> createState() => _PronunciationSectionState();
}

class _PronunciationSectionState extends ConsumerState<PronunciationSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final String sanskrit = widget.content.translations.sanskrit;
    if (!hasDevanagari(sanskrit)) return const SizedBox.shrink();

    final VerseBreakdown breakdown = ref.watch(verseBreakdownProvider(sanskrit));
    if (breakdown.isEmpty) return const SizedBox.shrink();

    // A forty-verse Chalisa broken into every akshara is thousands of chips —
    // useful for a shloka, unusable for a stotra, and slow to lay out. Past the
    // cap the section offers the first lines and says so rather than silently
    // truncating.
    const int lineCap = 8;
    final bool truncated = breakdown.lines.length > lineCap;
    final List<BreakdownLine> lines =
        truncated ? breakdown.lines.take(lineCap).toList(growable: false) : breakdown.lines;

    return _Expandable(
      accent: AppColors.info,
      label: 'उच्चारण',
      englishLabel: 'How to say it',
      trailing: '${breakdown.unitCount} units',
      open: _open,
      onToggle: () => setState(() => _open = !_open),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final BreakdownLine line in lines) ...<Widget>[
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                for (final BreakdownUnit unit in line.units) _UnitChip(unit: unit),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          if (truncated)
            Text(
              'Showing the first $lineCap lines.',
              style: context.text.labelSmall,
            ),
          const SizedBox(height: AppSpacing.xs),
          // Naming the unit honestly. These are written clusters, and they do
          // not always divide where the spoken syllables do — see
          // `devanagari.dart`.
          Text(
            'Each box is one written unit — the chunk your eye takes in at once. '
            'These are not always the same as spoken syllables.',
            style: context.text.labelSmall,
          ),
          const SizedBox(height: AppSpacing.md),
          TextButton.icon(
            onPressed: () => context.push(AppRoutes.pronunciation),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.school_outlined, size: 16),
            label: const Text('Full pronunciation guide'),
          ),
        ],
      ),
    );
  }
}

class _UnitChip extends StatelessWidget {
  const _UnitChip({required this.unit});

  final BreakdownUnit unit;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: context.colors.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: context.colors.outline),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              unit.akshara,
              style: AppTypography.sanskrit(
                scale: 1,
                baseSize: 19,
                color: context.colors.onSurface,
              ),
            ),
            Text(
              unit.roman,
              style: AppTypography.transliteration(
                scale: 1,
                baseSize: 12,
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
}

// ---------------------------------------------------------------------------
// For children
// ---------------------------------------------------------------------------

/// A pointer from the reader to the child-facing version of the same verse.
///
/// Deliberately a one-line link rather than a copy of the simplified text: a
/// parent reading the full verse does not want the children's rendering
/// inlined underneath it, but does want to know it exists.
class KidsPointer extends ConsumerWidget {
  const KidsPointer({required this.contentId, super.key});

  final String contentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final KidsEntry? entry = ref.watch(kidsEntryProvider(contentId)).value;
    if (entry == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.pageH,
        vertical: AppSpacing.sm,
      ),
      child: AppCard(
        onTap: () => context.push(AppRoutes.kidsVerse(contentId)),
        color: AppColors.success.withValues(alpha: context.isDark ? 0.12 : 0.07),
        child: Row(
          children: <Widget>[
            Text(entry.emoji, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('There is a version for children',
                      style: context.text.titleSmall),
                  Text(
                    entry.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: context.colors.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared shell
// ---------------------------------------------------------------------------

/// A collapsible reader section, styled to match the fixed ones above it.
class _Expandable extends StatelessWidget {
  const _Expandable({
    required this.accent,
    required this.label,
    required this.englishLabel,
    required this.trailing,
    required this.open,
    required this.onToggle,
    required this.child,
  });

  final Color accent;
  final String label;
  final String englishLabel;
  final String trailing;
  final bool open;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageH,
        AppSpacing.lg,
        AppSpacing.pageH,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Row(
                children: <Widget>[
                  Container(width: 3, height: 22, color: accent),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(label, style: context.text.titleSmall),
                        Text(
                          '$englishLabel  ·  $trailing',
                          style: context.text.labelSmall,
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(
                      Icons.expand_more_rounded,
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Padding(
              padding: const EdgeInsets.only(
                left: AppSpacing.lg,
                top: AppSpacing.sm,
                bottom: AppSpacing.sm,
              ),
              child: child,
            ),
            crossFadeState:
                open ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
            sizeCurve: Curves.easeOut,
          ),
        ],
      ),
    );
  }
}
