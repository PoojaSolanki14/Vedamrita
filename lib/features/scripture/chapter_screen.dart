import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_router.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/content_model.dart';
import '../../shared/models/scripture_model.dart';
import '../../shared/providers/audio_providers.dart';
import '../../shared/providers/scripture_providers.dart';
import '../shell/app_shell.dart';
import 'scripture_widgets.dart';

/// One chapter's verses.
///
/// The list shows the Sanskrit itself rather than a title, because a verse's
/// title is a label someone put on it and the verse is the thing the reader
/// came for. Tapping opens the full reader.
class ChapterScreen extends ConsumerWidget {
  const ChapterScreen({required this.workId, required this.chapterNumber, super.key});

  final String workId;
  final int chapterNumber;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<ScriptureWork?> work = ref.watch(scriptureWorkProvider(workId));
    final AsyncValue<List<ContentModel>> verses = ref.watch(
      chapterVersesProvider((workId: workId, chapter: chapterNumber)),
    );

    final ScriptureWork? model = work.value;
    final ChapterSummary? chapter = model?.chapter(chapterNumber);

    final List<Color> gradient = model?.colors ?? const <Color>[];
    final Color accent = gradient.isEmpty
        ? Theme.of(context).colorScheme.primary
        : (context.isDark ? gradient.last : gradient.first);

    final Set<String> read = ref.watch(readVerseIdsProvider(workId));

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              chapter == null
                  ? '${model?.chapterNoun ?? 'Chapter'} $chapterNumber'
                  : '${model!.chapterNoun} ${chapter.number} · ${chapter.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleMedium,
            ),
            if (model != null)
              Text(
                model.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelSmall,
              ),
          ],
        ),
      ),
      body: verses.when(
        loading: () => const ContentListSkeleton(),
        error: (Object error, _) => ErrorState(
          message: 'This chapter could not be loaded.',
          onRetry: () => ref.invalidate(
            chapterVersesProvider((workId: workId, chapter: chapterNumber)),
          ),
        ),
        data: (List<ContentModel> list) {
          if (list.isEmpty) {
            return const EmptyState(
              emoji: '📜',
              title: 'Not available yet',
              message: 'This chapter is still being prepared. '
                  'It will arrive in an app update.',
            );
          }

          return ListView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.only(bottom: shellScrollPadding(context).bottom),
            children: <Widget>[
              if (chapter != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageH,
                    AppSpacing.lg,
                    AppSpacing.pageH,
                    AppSpacing.sm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        chapter.sanskritTitle,
                        style: AppTypography.sanskrit(
                          scale: 1,
                          baseSize: 19,
                          color: accent,
                        ),
                      ),
                      if (chapter.subtitle.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          chapter.subtitle,
                          style: context.text.labelMedium,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        chapter.summary,
                        style: context.text.bodyMedium?.copyWith(height: 1.7),
                      ),
                    ],
                  ),
                ),

              if (list.any((ContentModel v) => v.hasAudio))
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageH,
                    AppSpacing.lg,
                    AppSpacing.pageH,
                    0,
                  ),
                  child: FilledButton.icon(
                    onPressed: () async {
                      final int queued =
                          await ref.read(audioControllerProvider).playAll(list);
                      if (queued == 0 && context.mounted) {
                        context.showSnack('No recitations are available yet.');
                      }
                    },
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    icon: const Icon(Icons.play_arrow_rounded, size: 20),
                    label: const Text('Play this chapter'),
                  ),
                ),

              SectionHeader(
                title: '${list.length} verses',
                subtitle: read.isEmpty
                    ? null
                    : '${list.where((ContentModel v) => read.contains(v.id)).length} read',
              ),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
                child: Column(
                  children: <Widget>[
                    for (int i = 0; i < list.length; i++) ...<Widget>[
                      VerseTile(
                        verse: list[i],
                        isRead: read.contains(list[i].id),
                        accent: accent,
                        onTap: () => context.openShloka(list[i].id),
                      )
                          .animate(delay: Duration(milliseconds: 20 * (i < 10 ? i : 10)))
                          .fadeIn(duration: 280.ms),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                  ],
                ),
              ),

              if (model != null) _ChapterFooter(work: model, current: chapterNumber),
            ],
          );
        },
      ),
    );
  }
}

/// Next / previous chapter, at the bottom of the list where a reader who has
/// finished one actually is.
class _ChapterFooter extends StatelessWidget {
  const _ChapterFooter({required this.work, required this.current});

  final ScriptureWork work;
  final int current;

  @override
  Widget build(BuildContext context) {
    final ChapterSummary? previous = work.chapterBefore(current);
    final ChapterSummary? next = work.chapterAfter(current);

    if (previous == null && next == null) {
      // The end of what is here. For a partial text say so plainly, rather than
      // letting a reader conclude they have finished the Gita at chapter two.
      if (!work.isPartial) return const SizedBox.shrink();

      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.xl,
          AppSpacing.pageH,
          AppSpacing.xxl,
        ),
        child: Text(
          'That is the last of the ${work.chapterCount} '
          '${work.chapterNoun.toLowerCase()}s available so far. '
          '${work.fullChapterCount - work.chapterCount} more are being prepared.',
          textAlign: TextAlign.center,
          style: context.text.bodySmall?.copyWith(height: 1.6),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageH,
        AppSpacing.xl,
        AppSpacing.pageH,
        AppSpacing.xxl,
      ),
      child: Row(
        children: <Widget>[
          if (previous != null)
            Expanded(
              child: _ChapterStep(
                work: work,
                chapter: previous,
                label: 'Previous',
                icon: Icons.chevron_left_rounded,
                alignEnd: false,
              ),
            ),
          if (previous != null && next != null) const SizedBox(width: AppSpacing.md),
          if (next != null)
            Expanded(
              child: _ChapterStep(
                work: work,
                chapter: next,
                label: 'Next',
                icon: Icons.chevron_right_rounded,
                alignEnd: true,
              ),
            ),
        ],
      ),
    );
  }
}

class _ChapterStep extends StatelessWidget {
  const _ChapterStep({
    required this.work,
    required this.chapter,
    required this.label,
    required this.icon,
    required this.alignEnd,
  });

  final ScriptureWork work;
  final ChapterSummary chapter;
  final String label;
  final IconData icon;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final Widget text = Expanded(
      child: Column(
        crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(label.toUpperCase(), style: context.text.labelSmall),
          const SizedBox(height: 2),
          Text(
            '${work.chapterNoun} ${chapter.number}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.titleSmall,
          ),
          Text(
            chapter.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: alignEnd ? TextAlign.end : TextAlign.start,
            style: context.text.bodySmall,
          ),
        ],
      ),
    );

    return AppCard(
      // Replaces rather than pushes: walking the whole Gita forward should not
      // build an eighteen-deep back stack whose only exit is eighteen taps.
      onTap: () => context.pushReplacement(AppRoutes.chapter(work.id, chapter.number)),
      padding: const EdgeInsets.all(AppSpacing.md + 2),
      child: Row(
        children: <Widget>[
          if (!alignEnd) Icon(icon, size: 20, color: context.colors.onSurfaceVariant),
          text,
          if (alignEnd) Icon(icon, size: 20, color: context.colors.onSurfaceVariant),
        ],
      ),
    );
  }
}
