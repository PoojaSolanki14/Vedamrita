import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/services/speech_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/video_model.dart';
import '../../shared/providers/learning_providers.dart';
import 'video_player.dart';

/// Videos attached to a shloka, played inside the app.
///
/// ## Why the official embed and not a direct stream
///
/// Playing a YouTube video without leaving the app can be done two ways. One is
/// to resolve the underlying media URL and hand it to a native video player,
/// which gives complete control over the surface and **violates YouTube's Terms
/// of Service** — a standard reason for an app to be removed from Play. The
/// other is the official IFrame player, which is what this uses.
///
/// Two consequences are visible to the reader and neither is a bug: **ads may
/// play**, and **a video whose uploader disabled embedding will not play**. The
/// second is detected and explained rather than left as a black rectangle.
///
/// ## Placement
///
/// Sits directly under the header, in the same slot as the audio bar, because
/// media for a verse belongs together and above the text. It was originally
/// below the Gujarati meaning, which on a forty-verse Chalisa put it a dozen
/// screens down — reachable only by someone who already knew to look.
///
/// Collapsed it is a single slim row, so the Sanskrit still begins near the top
/// of the screen. That is the reader's whole point, and a full-width thumbnail
/// in this position would have traded it away.
class VideoSection extends ConsumerWidget {
  const VideoSection({required this.contentId, super.key});

  final String contentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<YoutubeVideo> videos =
        ref.watch(videosForProvider(contentId)).value ?? const <YoutubeVideo>[];

    // The common case for most of the corpus: no videos, no section.
    if (videos.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
            child: Row(
              children: <Widget>[
                Container(
                  width: 3,
                  height: 22,
                  decoration: BoxDecoration(
                    color: AppColors.error,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('Watch', style: context.text.titleSmall),
                      Text(
                        videos.length == 1 ? '1 VIDEO' : '${videos.length} VIDEOS',
                        style:
                            context.text.labelSmall?.copyWith(letterSpacing: 0.9),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          for (final YoutubeVideo video in videos)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _VideoCard(video: video),
            ),
        ],
      ),
    );
  }
}

/// A collapsed video that expands into a player on tap.
///
/// Deliberately not auto-loading: a reader with three embedded players spins up
/// three WebViews before anybody has asked to watch anything, which is slow on
/// a mid-range phone and pulls data nobody requested. The thumbnail is one
/// image; the player arrives when it is wanted.
class _VideoCard extends ConsumerStatefulWidget {
  const _VideoCard({required this.video});

  final YoutubeVideo video;

  @override
  ConsumerState<_VideoCard> createState() => _VideoCardState();
}

class _VideoCardState extends ConsumerState<_VideoCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    // The player is full-bleed; only the collapsed row keeps the page gutter.
    if (_open) return VideoPlayerCard(video: widget.video);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.sm + 2),
        onTap: () {
          // Speech and video talking over each other is nobody's intent.
          unawaited(SpeechService.instance.stop());
          setState(() => _open = true);
        },
        child: Row(
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: SizedBox(
                width: 104,
                height: 58,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Image.network(
                      widget.video.thumbnailUrl,
                      fit: BoxFit.cover,
                      // Offline, or a thumbnail that has gone: a filled
                      // placeholder rather than a broken-image glyph.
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
                        size: 30,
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
                    widget.video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    <String>[
                      widget.video.kind.label,
                      if (widget.video.channel != null) widget.video.channel!,
                      if (widget.video.durationLabel != null)
                        widget.video.durationLabel!,
                    ].join('  ·  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
