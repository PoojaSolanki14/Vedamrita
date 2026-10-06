import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/content_model.dart';
import '../../shared/models/scripture_model.dart';
import '../../shared/providers/favorites_providers.dart';

/// Presentation pieces shared by the works list, the work screen and search.

// ---------------------------------------------------------------------------
// Progress
// ---------------------------------------------------------------------------

/// A thin bar with a "63 of 700 verses" line under it.
///
/// The wording is deliberate. It says *verses read*, not "% complete", and
/// there is no congratulation at 100 and no reproach below it — the same
/// decision the statistics screen makes, for the same reason. Someone who has
/// read eleven verses of the Gita has read eleven verses of the Gita.
class WorkProgressBar extends StatelessWidget {
  const WorkProgressBar({
    required this.progress,
    this.showLabel = true,
    this.color,
    super.key,
  });

  final WorkProgress progress;
  final bool showLabel;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final Color tint = color ?? AppColors.saffron;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: LinearProgressIndicator(
            value: progress.fraction,
            minHeight: 5,
            backgroundColor: tint.withValues(alpha: context.isDark ? 0.18 : 0.14),
            valueColor: AlwaysStoppedAnimation<Color>(tint),
          ),
        ),
        if (showLabel) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            progress.hasStarted
                ? '${progress.versesRead} of ${progress.totalVerses} verses read'
                : '${progress.totalVerses} verses',
            style: context.text.labelSmall,
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Work card
// ---------------------------------------------------------------------------

/// One work in a list — the Gita, an Upanishad.
///
/// Shows the partial-text notice inline rather than only on the work screen. A
/// reader deciding what to open should know before they tap that four of
/// eighteen chapters are here.
class WorkCard extends StatelessWidget {
  const WorkCard({
    required this.work,
    required this.onTap,
    this.progress,
    super.key,
  });

  final ScriptureWork work;
  final VoidCallback onTap;
  final WorkProgress? progress;

  @override
  Widget build(BuildContext context) {
    final List<Color> gradient = work.colors;

    return PressableScale(
      onTap: onTap,
      borderRadius: AppRadius.card,
      child: Container(
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: AppRadius.card,
          border: Border.all(color: context.colors.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Gradient cap rather than a full gradient card: a work card
            // carries a paragraph of description, and white-on-gradient body
            // text at this length is tiring to read.
            Container(
              height: 76,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: gradient,
                ),
              ),
              child: Stack(
                children: <Widget>[
                  Positioned(
                    right: -6,
                    top: -8,
                    child: Opacity(
                      opacity: 0.20,
                      child: Text(work.emoji, style: const TextStyle(fontSize: 84)),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          work.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.display(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          work.sanskritTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.sanskrit(
                            scale: 1,
                            baseSize: 13,
                            color: Colors.white.withValues(alpha: 0.88),
                          ).copyWith(height: 1.3),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    work.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyMedium?.copyWith(height: 1.5),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: <Widget>[
                      CountBadge(
                        label: '${work.chapterCount} '
                            '${work.chapterNoun.toLowerCase()}'
                            '${work.chapterCount == 1 ? '' : 's'}',
                        color: gradient.last,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      CountBadge(label: '${work.verseCount} verses', color: gradient.last),
                      const Spacer(),
                      if (work.isPartial) const PartialTextChip(),
                    ],
                  ),
                  if (progress?.hasStarted ?? false) ...<Widget>[
                    const SizedBox(height: AppSpacing.lg),
                    WorkProgressBar(progress: progress!, color: gradient.last),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The "still being added" marker.
///
/// Present wherever a partial work is offered, and worded as a statement of
/// fact rather than an apology. The alternative — showing four chapters of the
/// Gita with no marking at all — would let a reader believe they had finished
/// something they had barely started.
class PartialTextChip extends StatelessWidget {
  const PartialTextChip({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm + 2, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.warning.withValues(alpha: context.isDark ? 0.20 : 0.14),
          borderRadius: AppRadius.chip,
        ),
        child: Text(
          'IN PROGRESS',
          style: AppTypography.ui(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: AppColors.warning,
            letterSpacing: 0.8,
          ),
        ),
      );
}

// ---------------------------------------------------------------------------
// Chapter row
// ---------------------------------------------------------------------------

/// One chapter in the work screen's list.
class ChapterTile extends StatelessWidget {
  const ChapterTile({
    required this.chapter,
    required this.chapterNoun,
    required this.onTap,
    required this.versesRead,
    required this.accent,
    super.key,
  });

  final ChapterSummary chapter;
  final String chapterNoun;
  final VoidCallback onTap;

  /// How many of this chapter's verses have been opened.
  final int versesRead;

  final Color accent;

  bool get _isFinished => versesRead >= chapter.verseCount && chapter.verseCount > 0;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: context.isDark ? 0.22 : 0.14),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            alignment: Alignment.center,
            child: _isFinished
                ? Icon(Icons.check_rounded, size: 22, color: accent)
                : Text(
                    '${chapter.number}',
                    style: context.text.titleMedium?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
          const SizedBox(width: AppSpacing.md + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  '$chapterNoun ${chapter.number} · ${chapter.title}',
                  style: context.text.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  chapter.sanskritTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.sanskrit(
                    scale: 1,
                    baseSize: 13,
                    color: context.colors.onSurfaceVariant,
                  ).copyWith(height: 1.4),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  chapter.summary,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(height: 1.55),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: <Widget>[
                    Text(
                      '${chapter.verseCount} verses',
                      style: context.text.labelSmall,
                    ),
                    if (versesRead > 0) ...<Widget>[
                      Text(' · ', style: context.text.labelSmall),
                      Text(
                        _isFinished ? 'read' : '$versesRead read',
                        style: context.text.labelSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: Icon(
              Icons.chevron_right_rounded,
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Verse row
// ---------------------------------------------------------------------------

/// One verse in a chapter listing.
///
/// Leads with the reference and the speaker, then the Sanskrit. That order is
/// the point of reading a text rather than a category: `2.47 · Krishna` tells
/// you where you are and who is talking, and in a dialogue both matter before
/// the words do.
class VerseTile extends ConsumerWidget {
  const VerseTile({
    required this.verse,
    required this.onTap,
    this.isRead = false,
    this.accent,
    super.key,
  });

  final ContentModel verse;
  final VoidCallback onTap;

  /// Whether this verse has been opened before. Rendered as a quiet tick, never
  /// as a strikethrough — a verse you have read is not a verse you are done
  /// with.
  final bool isRead;

  final Color? accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ScripturePosition? position = verse.position;
    final Color tint = accent ?? AppColors.saffron;
    final bool isFavorite = ref.watch(isFavoriteProvider(verse.id));

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (position != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm + 2, vertical: 2),
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: context.isDark ? 0.20 : 0.13),
                    borderRadius: AppRadius.chip,
                  ),
                  child: Text(
                    position.reference,
                    style: AppTypography.ui(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: tint,
                    ),
                  ),
                ),
              if (position?.speaker != null) ...<Widget>[
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    position!.speaker!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
              const Spacer(),
              if (isFavorite)
                const Padding(
                  padding: EdgeInsets.only(right: AppSpacing.sm),
                  child: Icon(Icons.favorite_rounded, size: 14, color: AppColors.favorite),
                ),
              if (isRead)
                Icon(
                  Icons.check_circle_rounded,
                  size: 15,
                  color: tint.withValues(alpha: 0.85),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            verse.translations.sanskrit,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.sanskrit(
              scale: 1,
              baseSize: 15,
              color: context.colors.onSurface,
            ).copyWith(height: 1.75),
          ),
          if (verse.subtitle.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              verse.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(height: 1.5),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Source note
// ---------------------------------------------------------------------------

/// Where the Sanskrit came from, and — for a partial work — how much is here.
///
/// Shown on the work screen rather than buried in About. An app reproducing
/// scripture should say what it is reproducing, in the place a reader is
/// deciding whether to trust it.
class SourceNote extends StatelessWidget {
  const SourceNote({required this.work, super.key});

  final ScriptureWork work;

  @override
  Widget build(BuildContext context) {
    if (work.source.isEmpty && !work.isPartial) return const SizedBox.shrink();

    final String noun = work.chapterNoun.toLowerCase();

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.menu_book_rounded,
                size: 15,
                color: context.colors.onSurfaceVariant,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'ABOUT THIS TEXT',
                style: context.text.labelSmall?.copyWith(letterSpacing: 0.9),
              ),
            ],
          ),
          if (work.source.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              work.source,
              style: context.text.bodySmall?.copyWith(height: 1.6),
            ),
          ],
          if (work.isPartial) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${work.chapterCount} of ${work.fullChapterCount} ${noun}s are here '
              '— ${work.verseCount} verses of ${work.fullVerseCount}. '
              'The rest are being prepared and arrive in app updates. '
              'Nothing already here changes when they do.',
              style: context.text.bodySmall?.copyWith(height: 1.6),
            ),
          ],
        ],
      ),
    );
  }
}
