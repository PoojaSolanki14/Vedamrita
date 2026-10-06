import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/services/speech_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/video_model.dart';
import '../../shared/providers/learning_providers.dart';
import '../../shared/repositories/video_favorites_repository.dart';
import '../shell/app_shell.dart';
import '../shloka/video_player.dart';
import 'save_video_button.dart';

/// Videos the reader has kept.
///
/// Renders from the saved record rather than by looking each video up in
/// `videos.json`. That is deliberate: a video removed from the bundled list —
/// because the link rotted, or because it was reorganised — should stay
/// watchable for whoever chose to keep it, rather than disappearing from their
/// own list without explanation.
class SavedVideosScreen extends ConsumerStatefulWidget {
  const SavedVideosScreen({super.key});

  @override
  ConsumerState<SavedVideosScreen> createState() => _SavedVideosScreenState();
}

class _SavedVideosScreenState extends ConsumerState<SavedVideosScreen> {
  String? _openId;

  @override
  Widget build(BuildContext context) {
    final List<SavedVideo> saved = ref.watch(savedVideosProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Saved')),
      body: SafeArea(
        top: false,
        bottom: false,
        child: saved.isEmpty
            ? const EmptyState(
                emoji: '🤍',
                title: 'Nothing saved yet',
                message: 'Tap the heart on any video and it will wait for you '
                    'here. Saved videos stay on this device.',
              )
            : ListView.builder(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.only(
                  top: AppSpacing.lg,
                  bottom: shellScrollPadding(context).bottom,
                ),
                itemCount: saved.length,
                itemBuilder: (BuildContext context, int index) {
                  final SavedVideo entry = saved[index];
                  return _SavedRow(
                    entry: entry,
                    open: _openId == entry.video.id,
                    onOpen: () {
                      unawaited(SpeechService.instance.stop());
                      setState(
                        () => _openId =
                            _openId == entry.video.id ? null : entry.video.id,
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}

class _SavedRow extends StatelessWidget {
  const _SavedRow({
    required this.entry,
    required this.open,
    required this.onOpen,
  });

  final SavedVideo entry;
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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
              child: Row(
                children: <Widget>[
                  const Spacer(),
                  SaveVideoButton(
                    video: video,
                    categoryId: entry.categoryId,
                    contentId: entry.contentId,
                  ),
                ],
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
                  Text(
                    video.kind.label,
                    style: context.text.labelSmall
                        ?.copyWith(color: AppColors.saffronDeep),
                  ),
                ],
              ),
            ),
            SaveVideoButton(
              video: video,
              categoryId: entry.categoryId,
              contentId: entry.contentId,
            ),
          ],
        ),
      ),
    );
  }
}
