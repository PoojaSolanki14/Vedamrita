import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/models/video_model.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/learning_providers.dart';

/// Keeps a video.
///
/// The same heart the reader uses for a shloka, deliberately — one gesture for
/// "I want this again", wherever it is. It writes to a different box, because a
/// video has no content id and the bookmark rules require one; see
/// [VideoFavoritesRepository].
class SaveVideoButton extends ConsumerWidget {
  const SaveVideoButton({
    required this.video,
    required this.categoryId,
    this.contentId,
    this.size = 20,
    super.key,
  });

  final YoutubeVideo video;
  final String categoryId;
  final String? contentId;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool saved = ref.watch(isVideoSavedProvider(video.id));

    return IconButton(
      tooltip: saved ? 'Remove from saved' : 'Save this video',
      onPressed: () async {
        await HapticFeedback.lightImpact();
        final bool nowSaved = await ref
            .read(videoFavoritesRepositoryProvider)
            .toggle(video, categoryId: categoryId, contentId: contentId);

        if (!context.mounted) return;
        context.showSnack(
          nowSaved ? 'Saved' : 'Removed from saved',
          icon: nowSaved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        );
      },
      icon: Icon(
        saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        size: size,
        color: saved ? AppColors.favorite : context.colors.onSurfaceVariant,
      ),
    );
  }
}
