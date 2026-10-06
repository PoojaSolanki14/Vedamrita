import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/scripture_providers.dart';
import '../../shared/repositories/scripture_repository.dart';
import '../shell/app_shell.dart';
import 'scripture_widgets.dart';

/// One work: its chapters, the reader's place in it, and a way to search it.
class WorkScreen extends ConsumerWidget {
  const WorkScreen({required this.workId, super.key});

  final String workId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<ScriptureWork?> work = ref.watch(scriptureWorkProvider(workId));

    return work.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (Object error, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorState(
          message: 'This text could not be opened.',
          onRetry: () => ref.invalidate(scriptureWorkProvider(workId)),
        ),
      ),
      data: (ScriptureWork? value) {
        if (value == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              emoji: '📜',
              title: 'Not found',
              message: 'This text is no longer available.',
            ),
          );
        }
        return _WorkBody(work: value);
      },
    );
  }
}

class _WorkBody extends ConsumerWidget {
  const _WorkBody({required this.work});

  final ScriptureWork work;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<Color> gradient = work.colors;
    final WorkProgress? progress = ref.watch(workProgressProvider(work.id)).value;
    final Set<String> read = ref.watch(readVerseIdsProvider(work.id));
    final Color accent = context.isDark ? gradient.last : gradient.first;

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: <Widget>[
          SliverAppBar(
            pinned: true,
            expandedHeight: 200,
            backgroundColor: gradient.first,
            foregroundColor: Colors.white,
            iconTheme: const IconThemeData(color: Colors.white),
            systemOverlayStyle: SystemUiOverlayStyle.light,
            actions: <Widget>[
              IconButton(
                onPressed: () => showSearch<void>(
                  context: context,
                  delegate: _WorkSearchDelegate(
                    work: work,
                    repository: ref.read(scriptureRepositoryProvider),
                  ),
                ),
                tooltip: 'Search within this text',
                icon: const Icon(Icons.search_rounded),
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
            flexibleSpace: FlexibleSpaceBar(
              titlePadding: const EdgeInsets.only(
                left: AppSpacing.pageH,
                bottom: AppSpacing.lg,
                right: AppSpacing.huge,
              ),
              title: Text(
                work.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.display(
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              background: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: gradient,
                      ),
                    ),
                  ),
                  Positioned(
                    right: AppSpacing.lg,
                    top: 68,
                    child: Text(
                      work.sanskritTitle,
                      style: AppTypography.sanskrit(
                        scale: 1,
                        baseSize: 22,
                        color: Colors.white.withValues(alpha: 0.34),
                      ),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: <Color>[Colors.transparent, Color(0x4D000000)],
                        stops: <double>[0.45, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageH,
                AppSpacing.xl,
                AppSpacing.pageH,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    work.subtitle,
                    style: AppTypography.ui(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    work.description,
                    style: context.text.bodyMedium?.copyWith(height: 1.7),
                  ),

                  if (progress != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.xl),
                    WorkProgressBar(progress: progress, color: accent),
                  ],

                  if (progress?.hasStarted ?? false) ...<Widget>[
                    const SizedBox(height: AppSpacing.lg),
                    _ResumeButton(work: work, progress: progress!),
                  ],

                  const SizedBox(height: AppSpacing.xl),
                  SourceNote(work: work),
                ],
              ),
            ),
          ),

          SectionHeader(
            title: '${work.chapterNoun}s',
            subtitle: work.isPartial
                ? '${work.chapterCount} of ${work.fullChapterCount} available'
                : '${work.chapterCount} in all',
          ).toSliver(),

          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
            sliver: SliverList.separated(
              itemCount: work.chapters.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
              itemBuilder: (BuildContext context, int index) {
                final ChapterSummary chapter = work.chapters[index];

                // Counted from the read-ids set rather than stored per chapter:
                // the ids are structural, so this needs no extra bookkeeping and
                // cannot drift out of sync with the progress total.
                final int versesRead = read
                    .where((String id) => id.startsWith('${work.id}_${chapter.number}_'))
                    .length;

                return ChapterTile(
                  chapter: chapter,
                  chapterNoun: work.chapterNoun,
                  versesRead: versesRead,
                  accent: accent,
                  onTap: () => context.push(AppRoutes.chapter(work.id, chapter.number)),
                )
                    .animate(delay: Duration(milliseconds: 30 * (index < 8 ? index : 8)))
                    .fadeIn(duration: 300.ms)
                    .slideY(begin: 0.06, end: 0);
              },
            ),
          ),

          SliverPadding(padding: shellScrollPadding(context)),
        ],
      ),
    );
  }
}

/// "Resume at 2.12" — the single most useful control on this screen for anyone
/// part-way through a long text.
class _ResumeButton extends StatelessWidget {
  const _ResumeButton({required this.work, required this.progress});

  final ScriptureWork work;
  final WorkProgress progress;

  @override
  Widget build(BuildContext context) {
    final String? verseId = progress.lastVerseId;
    if (verseId == null) return const SizedBox.shrink();

    // Derived from the id rather than stored, so it stays right even if the
    // stored chapter number is from an older schema.
    final String reference = verseId.startsWith('${work.id}_')
        ? verseId.substring(work.id.length + 1).replaceFirst('_', '.')
        : '';

    return FilledButton.icon(
      onPressed: () => context.openShloka(verseId),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
      icon: const Icon(Icons.play_arrow_rounded, size: 20),
      label: Text(
        reference.isEmpty ? 'Resume reading' : 'Resume at ${work.chapterNoun} $reference',
      ),
    );
  }
}

/// Full-text search inside one work.
///
/// A [SearchDelegate] rather than an inline field because this search has a
/// genuinely different cost from the global one — it parses the whole work —
/// and giving it its own screen makes that a deliberate act rather than
/// something that fires on every keystroke in the app bar.
///
/// Takes the repository rather than a [WidgetRef]: a delegate outlives the
/// build that created it, and a ref held past its element's lifetime is a
/// use-after-dispose waiting for the user to rotate the screen.
class _WorkSearchDelegate extends SearchDelegate<void> {
  _WorkSearchDelegate({required this.work, required this.repository})
      : super(searchFieldLabel: 'Search ${work.title}');

  final ScriptureWork work;
  final ScriptureRepository repository;

  @override
  List<Widget> buildActions(BuildContext context) => <Widget>[
        if (query.isNotEmpty)
          IconButton(
            onPressed: () => query = '',
            tooltip: 'Clear',
            icon: const Icon(Icons.close_rounded),
          ),
      ];

  @override
  Widget buildLeading(BuildContext context) => IconButton(
        onPressed: () => close(context, null),
        tooltip: 'Back',
        icon: const Icon(Icons.arrow_back_rounded),
      );

  @override
  Widget buildSuggestions(BuildContext context) => Padding(
        padding: const EdgeInsets.all(AppSpacing.pageH),
        child: Text(
          'Search the Sanskrit, the titles and the verse references of '
          '${work.title} — try a word, or a reference like 2.47.',
          style: context.text.bodyMedium?.copyWith(height: 1.65),
        ),
      );

  @override
  Widget buildResults(BuildContext context) {
    // Runs on submit, not per keystroke. The repository caches the chapters it
    // parses, so a second search of the same work is nearly free.
    return FutureBuilder<List<ContentModel>>(
      future: repository.searchWithin(work.id, query),
      builder: (BuildContext context, AsyncSnapshot<List<ContentModel>> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const ErrorState(message: 'That search could not be completed.');
        }

        final List<ContentModel> verses = snapshot.data ?? const <ContentModel>[];
        if (verses.isEmpty) {
          return EmptyState(
            emoji: '🔍',
            title: 'No verses found',
            message: 'Nothing in ${work.title} matches "$query".',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(AppSpacing.pageH),
          physics: const BouncingScrollPhysics(),
          itemCount: verses.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
          itemBuilder: (BuildContext context, int index) {
            final ContentModel verse = verses[index];
            return VerseTile(
              verse: verse,
              onTap: () {
                close(context, null);
                context.openShloka(verse.id);
              },
            );
          },
        );
      },
    );
  }
}

/// Lets a [SectionHeader] be used inside a [CustomScrollView].
extension on Widget {
  Widget toSliver() => SliverToBoxAdapter(child: this);
}
