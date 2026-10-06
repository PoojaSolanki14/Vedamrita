import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_router.dart';
import '../../core/services/speech_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/content_model.dart';
import '../../shared/models/video_model.dart';
import '../../shared/providers/learning_providers.dart';
import '../shell/app_shell.dart';
import '../shloka/video_player.dart';
import 'save_video_button.dart';

/// One deity's videos.
///
/// Reached from the Watch grid. Search and the kind filter live here rather
/// than one level up, because they are only useful once you have narrowed to a
/// deity — searching "dakla" across every category answers a question nobody
/// asked.
///
/// ## One player at a time
///
/// Tapping a card expands it and collapses whatever was open. Several WebViews
/// alive at once on a mid-range phone is slow, and several *playing* at once is
/// simply wrong — so the open card is tracked here rather than in each row.
class CategoryVideosScreen extends ConsumerStatefulWidget {
  const CategoryVideosScreen({required this.categoryId, super.key});

  final String categoryId;

  @override
  ConsumerState<CategoryVideosScreen> createState() =>
      _CategoryVideosScreenState();
}

class _CategoryVideosScreenState extends ConsumerState<CategoryVideosScreen> {
  String? _openKey;
  VideoKind? _kind;
  final TextEditingController _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// Matches title, channel, kind and the verse it belongs to, so "dakla",
  /// "mogal" and a singer's name all land somewhere sensible.
  bool _matches(VideoEntry e, String key) {
    if (key.isEmpty) return true;
    return <String>[
      e.video.title,
      e.video.channel ?? '',
      e.video.kind.label,
      e.content?.title ?? '',
    ].join(' ').toLowerCase().contains(key);
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<VideoGroup>> grouped =
        ref.watch(videosByCategoryProvider);

    return grouped.when(
      loading: () => const Scaffold(body: ContentListSkeleton()),
      error: (Object error, StackTrace stack) => Scaffold(
        appBar: AppBar(),
        body: const ErrorState(message: 'Videos could not be loaded.'),
      ),
      data: (List<VideoGroup> groups) {
        VideoGroup? group;
        for (final VideoGroup g in groups) {
          if (g.category.id == widget.categoryId) group = g;
        }

        if (group == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              emoji: '🎬',
              title: 'No videos',
              message: 'Nothing has been added for this category yet.',
            ),
          );
        }

        final String key = _query.text.trim().toLowerCase();
        final List<VideoEntry> shown = group.entries
            .where((VideoEntry e) => _kind == null || e.video.kind == _kind)
            .where((VideoEntry e) => _matches(e, key))
            .toList(growable: false);

        // Only the kinds this category actually has — a chip that filters to
        // nothing is a dead control.
        final List<VideoKind> kinds = VideoKind.values
            .where(
              (VideoKind k) =>
                  group!.entries.any((VideoEntry e) => e.video.kind == k),
            )
            .toList(growable: false);

        return Scaffold(
          appBar: AppBar(title: Text(group.category.title)),
          body: SafeArea(
            top: false,
            bottom: false,
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: <Widget>[
                // Offered only once there is enough to sift through. A search
                // field above three videos is furniture.
                if (group.entries.length > 5)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.pageH,
                        AppSpacing.md,
                        AppSpacing.pageH,
                        AppSpacing.xs,
                      ),
                      child: TextField(
                        controller: _query,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Search in ${group.category.title}',
                          prefixIcon: const Icon(Icons.search_rounded, size: 19),
                          suffixIcon: _query.text.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 18),
                                  onPressed: () => setState(_query.clear),
                                ),
                          filled: true,
                          fillColor: context.colors.surfaceContainer,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            borderSide: BorderSide(color: context.colors.outline),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            borderSide: BorderSide(color: context.colors.outline),
                          ),
                        ),
                      ),
                    ),
                  ),

                if (kinds.length > 1)
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 46,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.pageH,
                        ),
                        children: <Widget>[
                          AppChip(
                            label: 'All',
                            selected: _kind == null,
                            onTap: () => setState(() => _kind = null),
                          ),
                          for (final VideoKind kind in kinds) ...<Widget>[
                            const SizedBox(width: AppSpacing.sm),
                            AppChip(
                              label: kind.label,
                              selected: _kind == kind,
                              onTap: () => setState(
                                () => _kind = _kind == kind ? null : kind,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),

                if (shown.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      emoji: '🔎',
                      title: 'Nothing matches',
                      message: 'No video here matches what you have narrowed to.',
                      actionLabel: 'Show all',
                      onAction: () => setState(() {
                        _kind = null;
                        _query.clear();
                      }),
                    ),
                  )
                else
                  SliverList.builder(
                    itemCount: shown.length,
                    itemBuilder: (BuildContext context, int index) {
                      final VideoEntry entry = shown[index];
                      final String rowKey =
                          '${entry.content?.id ?? entry.categoryId}/${entry.video.id}';

                      return _VideoRow(
                        entry: entry,
                        open: _openKey == rowKey,
                        onOpen: () {
                          // Speech and video talking over each other is
                          // nobody's intent.
                          unawaited(SpeechService.instance.stop());
                          setState(
                            () => _openKey = _openKey == rowKey ? null : rowKey,
                          );
                        },
                      );
                    },
                  ),

                SliverPadding(padding: shellScrollPadding(context)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _VideoRow extends StatelessWidget {
  const _VideoRow({
    required this.entry,
    required this.open,
    required this.onOpen,
  });

  final VideoEntry entry;
  final bool open;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final YoutubeVideo video = entry.video;

    if (open) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            VideoPlayerCard(video: video),
            // Offered only when there is a verse to open. A bhajan attached to
            // a whole category has nothing specific to read.
            if (entry.content case final ContentModel verse)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
                child: TextButton.icon(
                  onPressed: () => context.openShloka(verse.id),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.menu_book_rounded, size: 16),
                  label: Text('Read ${verse.title}'),
                ),
              ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageH,
        0,
        AppSpacing.pageH,
        AppSpacing.md,
      ),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.sm + 2),
        onTap: onOpen,
        child: Row(
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: SizedBox(
                width: 116,
                height: 65,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Image.network(
                      video.thumbnailUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => ColoredBox(
                        color: context.colors.surfaceContainer,
                        child: Icon(
                          Icons.videocam_off_outlined,
                          size: 18,
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(color: Color(0x33000000)),
                    ),
                    const Center(
                      child: Icon(
                        Icons.play_circle_fill_rounded,
                        size: 32,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  // The verse this belongs to, when it belongs to one. A
                  // category bhajan says nothing rather than inventing a link.
                  if (entry.content case final ContentModel verse) ...<Widget>[
                    Text(
                      verse.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall
                          ?.copyWith(color: AppColors.saffronDeep),
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    <String>[
                      video.kind.label,
                      if (video.channel != null) video.channel!,
                      if (video.durationLabel != null) video.durationLabel!,
                    ].join('  ·  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelSmall,
                  ),
                ],
              ),
            ),
            SaveVideoButton(
              video: video,
              categoryId: entry.categoryId,
              contentId: entry.content?.id,
            ),
          ],
        ),
      ),
    );
  }
}
