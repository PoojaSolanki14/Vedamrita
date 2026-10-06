import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/helpers/devanagari.dart';
import '../models/category_model.dart';
import '../models/content_model.dart';
import '../models/learning_model.dart';
import '../models/video_model.dart';
import '../repositories/video_favorites_repository.dart';
import 'core_providers.dart';

/// Providers for the Phase 8 learning layer.
///
/// The shape shared by all of them: **ask whether the data exists before
/// offering the feature.** Word glosses cover a dozen verses out of hundreds,
/// and the kids selection points at twelve. Every provider here is built so a
/// caller can answer "is there anything to show" cheaply, because the answer is
/// usually no and the UI has to be silent when it is.

// ---------------------------------------------------------------------------
// Word by word
// ---------------------------------------------------------------------------

final FutureProvider<Map<String, WordByWord>> wordByWordIndexProvider =
    FutureProvider<Map<String, WordByWord>>(
  (Ref ref) => ref.watch(seedDataSourceProvider).loadWordByWord(),
);

/// The gloss for one verse, or null.
///
/// Null is the normal answer and is not an error state — the reader simply
/// omits the section.
final wordByWordProvider = FutureProvider.family<WordByWord?, String>(
  (Ref ref, String contentId) async {
    final Map<String, WordByWord> index =
        await ref.watch(wordByWordIndexProvider.future);
    return index[contentId];
  },
  isAutoDispose: true,
);

/// Whether a verse has a gloss, resolved synchronously.
///
/// Drives whether the reader renders the section at all. Returns false while
/// the index is still loading, so the section fades in once rather than
/// appearing and vanishing.
final hasWordByWordProvider = Provider.family<bool, String>(
  (Ref ref, String contentId) =>
      ref.watch(wordByWordIndexProvider).value?.containsKey(contentId) ?? false,
  isAutoDispose: true,
);

/// How many verses have a gloss. Shown on the learning hub so the coverage is
/// stated rather than discovered one verse at a time.
final Provider<int> wordByWordCountProvider = Provider<int>(
  (Ref ref) => ref.watch(wordByWordIndexProvider).value?.length ?? 0,
);

// ---------------------------------------------------------------------------
// Pronunciation
// ---------------------------------------------------------------------------

final FutureProvider<PronunciationGuide> pronunciationGuideProvider =
    FutureProvider<PronunciationGuide>(
  (Ref ref) => ref.watch(seedDataSourceProvider).loadPronunciation(),
);

/// A verse broken into its written units, line by line.
///
/// Computed from the Devanagari rather than authored, which is why it works on
/// every verse in the corpus — including ones added through the admin panel
/// long after this code was written.
class VerseBreakdown {
  const VerseBreakdown({required this.lines});

  const VerseBreakdown.empty() : lines = const <BreakdownLine>[];

  final List<BreakdownLine> lines;

  bool get isEmpty => lines.isEmpty;

  /// Total written units. Deliberately *not* called a syllable count — see
  /// `devanagari.dart` for why the two genuinely differ.
  int get unitCount =>
      lines.fold(0, (int sum, BreakdownLine line) => sum + line.units.length);
}

class BreakdownLine {
  const BreakdownLine({required this.source, required this.units});

  final String source;
  final List<BreakdownUnit> units;
}

class BreakdownUnit {
  const BreakdownUnit({required this.akshara, required this.roman});

  final String akshara;
  final String roman;
}

/// Breaks a verse's Sanskrit into aksharas with their romanisation.
final verseBreakdownProvider = Provider.family<VerseBreakdown, String>(
  (Ref ref, String sanskrit) {
    if (!hasDevanagari(sanskrit)) return const VerseBreakdown.empty();

    return VerseBreakdown(
      lines: <BreakdownLine>[
        for (final String line in splitLines(sanskrit))
          if (hasDevanagari(line))
            BreakdownLine(
              source: line,
              units: <BreakdownUnit>[
                for (final String akshara in splitAksharas(line))
                  BreakdownUnit(akshara: akshara, roman: toIast(akshara)),
              ],
            ),
      ],
    );
  },
  isAutoDispose: true,
);

// ---------------------------------------------------------------------------
// Kids
// ---------------------------------------------------------------------------

final FutureProvider<List<KidsEntry>> kidsEntriesProvider =
    FutureProvider<List<KidsEntry>>(
  (Ref ref) => ref.watch(seedDataSourceProvider).loadKids(),
);

/// A kids entry paired with the real content it stands in front of.
class KidsCard {
  const KidsCard({required this.entry, required this.content});

  final KidsEntry entry;
  final ContentModel content;
}

/// The children's selection, with entries whose content no longer resolves
/// dropped.
///
/// The drop matters: a kids entry points at a content id by hand, and an id
/// that has been renamed or removed would otherwise render a card that opens
/// onto a "not found" screen — in the one section of the app where a dead end
/// is least forgivable.
final FutureProvider<List<KidsCard>> kidsCardsProvider =
    FutureProvider<List<KidsCard>>((Ref ref) async {
  final List<KidsEntry> entries = await ref.watch(kidsEntriesProvider.future);
  if (entries.isEmpty) return const <KidsCard>[];

  final List<ContentModel> resolved = await ref
      .watch(contentRepositoryProvider)
      .getContentByIds(entries.map((KidsEntry e) => e.contentId).toList(growable: false));

  final Map<String, ContentModel> byId = <String, ContentModel>{
    for (final ContentModel c in resolved) c.id: c,
  };

  return <KidsCard>[
    for (final KidsEntry entry in entries)
      if (byId[entry.contentId] case final ContentModel content)
        KidsCard(entry: entry, content: content),
  ];
});

/// The kids entry for one content id, if there is one.
///
/// Lets the reader offer "there is a simpler version of this" without the kids
/// section having to be open.
final kidsEntryProvider = FutureProvider.family<KidsEntry?, String>(
  (Ref ref, String contentId) async {
    for (final KidsEntry entry in await ref.watch(kidsEntriesProvider.future)) {
      if (entry.contentId == contentId) return entry;
    }
    return null;
  },
  isAutoDispose: true,
);

final Provider<int> kidsCountProvider = Provider<int>(
  (Ref ref) => ref.watch(kidsEntriesProvider).value?.length ?? 0,
);

// ---------------------------------------------------------------------------
// Videos
// ---------------------------------------------------------------------------

final FutureProvider<List<VideoAttachment>> videoIndexProvider =
    FutureProvider<List<VideoAttachment>>(
  (Ref ref) => ref.watch(seedDataSourceProvider).loadVideos(),
);

/// The videos for one shloka, or an empty list.
///
/// Empty is the normal answer for most of the corpus, and is not an error — the
/// reader simply omits the section, the same way it omits a missing gloss.
final videosForProvider = FutureProvider.family<List<YoutubeVideo>, String>(
  (Ref ref, String contentId) async {
    final List<VideoAttachment> all = await ref.watch(videoIndexProvider.future);
    return <YoutubeVideo>[
      for (final VideoAttachment a in all)
        if (a.contentId == contentId) ...a.videos,
    ];
  },
  isAutoDispose: true,
);

/// The videos attached to a whole category rather than to one verse.
///
/// Shown on the category screen. A Gujarati bhajan about Krishna belongs here
/// and to no particular shloka — see [VideoAttachment].
final videosForCategoryProvider = FutureProvider.family<List<YoutubeVideo>, String>(
  (Ref ref, String categoryId) async {
    final List<VideoAttachment> all = await ref.watch(videoIndexProvider.future);
    return <YoutubeVideo>[
      for (final VideoAttachment a in all)
        if (a.categoryId == categoryId) ...a.videos,
    ];
  },
  isAutoDispose: true,
);

/// Whether a shloka has any video, resolved synchronously.
final hasVideosProvider = Provider.family<bool, String>(
  (Ref ref, String contentId) =>
      ref.watch(videoIndexProvider).value?.any(
            (VideoAttachment a) => a.contentId == contentId,
          ) ??
      false,
  isAutoDispose: true,
);

/// One video with whatever it is attached to.
///
/// [content] is null for a category attachment — a bhajan about the Devi has no
/// verse to name, and inventing one would be a link the listener finds
/// arbitrary.
class VideoEntry {
  const VideoEntry({
    required this.video,
    required this.categoryId,
    this.content,
  });

  final YoutubeVideo video;
  final String categoryId;
  final ContentModel? content;
}

/// Every video in the app, resolved and flattened.
final FutureProvider<List<VideoEntry>> allVideosProvider =
    FutureProvider<List<VideoEntry>>((Ref ref) async {
  final List<VideoAttachment> all = await ref.watch(videoIndexProvider.future);
  if (all.isEmpty) return const <VideoEntry>[];

  final List<String> contentIds = <String>[
    for (final VideoAttachment a in all)
      if (a.contentId != null) a.contentId!,
  ];

  final List<ContentModel> resolved = contentIds.isEmpty
      ? const <ContentModel>[]
      : await ref.watch(contentRepositoryProvider).getContentByIds(contentIds);

  final Map<String, ContentModel> byId = <String, ContentModel>{
    for (final ContentModel c in resolved) c.id: c,
  };

  final List<VideoEntry> entries = <VideoEntry>[];
  for (final VideoAttachment attachment in all) {
    if (attachment.categoryId case final String categoryId) {
      for (final YoutubeVideo video in attachment.videos) {
        entries.add(VideoEntry(video: video, categoryId: categoryId));
      }
      continue;
    }

    // A shloka attachment whose verse no longer resolves is dropped — a card
    // that opens onto nothing is worse than one card fewer.
    final ContentModel? content = byId[attachment.contentId];
    if (content == null) continue;

    for (final YoutubeVideo video in attachment.videos) {
      entries.add(
        VideoEntry(
          video: video,
          categoryId: content.categoryId,
          content: content,
        ),
      );
    }
  }

  return List<VideoEntry>.unmodifiable(entries);
});

/// The kinds actually present, so the filter never offers an empty one.
final FutureProvider<List<VideoKind>> videoKindsProvider =
    FutureProvider<List<VideoKind>>((Ref ref) async {
  final List<VideoEntry> all = await ref.watch(allVideosProvider.future);
  final Set<VideoKind> present = all.map((VideoEntry e) => e.video.kind).toSet();
  return VideoKind.values.where(present.contains).toList(growable: false);
});

/// Videos grouped under the category they belong to.
///
/// Ordered by the category's own `order`, so the Watch tab reads in the same
/// sequence as the Library grid — someone who knows Hanuman sits third there
/// finds it third here.
class VideoGroup {
  const VideoGroup({required this.category, required this.entries});

  final CategoryModel category;
  final List<VideoEntry> entries;
}

final FutureProvider<List<VideoGroup>> videosByCategoryProvider =
    FutureProvider<List<VideoGroup>>((Ref ref) async {
  final List<VideoEntry> all = await ref.watch(allVideosProvider.future);
  if (all.isEmpty) return const <VideoGroup>[];

  final List<CategoryModel> categories =
      await ref.watch(contentRepositoryProvider).getCategories();

  final Map<String, List<VideoEntry>> byCategory = <String, List<VideoEntry>>{};
  for (final VideoEntry entry in all) {
    byCategory.putIfAbsent(entry.categoryId, () => <VideoEntry>[]).add(entry);
  }

  // Driven by the category list rather than by the map's keys, which is what
  // gives the sections the Library's order instead of insertion order — and
  // silently drops a video whose category no longer exists.
  return <VideoGroup>[
    for (final CategoryModel category in categories)
      if (byCategory[category.id] case final List<VideoEntry> entries)
        VideoGroup(category: category, entries: entries),
  ];
});

// ---------------------------------------------------------------------------
// Saved videos
// ---------------------------------------------------------------------------

/// Rebuilds the saved list and every heart whenever the box changes.
final StreamProvider<void> videoFavoritesChangedProvider = StreamProvider<void>(
  (Ref ref) => ref.watch(videoFavoritesRepositoryProvider).watch(),
);

final Provider<List<SavedVideo>> savedVideosProvider = Provider<List<SavedVideo>>(
  (Ref ref) {
    ref.watch(videoFavoritesChangedProvider);
    return ref.watch(videoFavoritesRepositoryProvider).getAll();
  },
);

final isVideoSavedProvider = Provider.family<bool, String>(
  (Ref ref, String videoId) {
    ref.watch(videoFavoritesChangedProvider);
    return ref.watch(videoFavoritesRepositoryProvider).isSaved(videoId);
  },
  isAutoDispose: true,
);

final Provider<int> savedVideoCountProvider = Provider<int>((Ref ref) {
  ref.watch(videoFavoritesChangedProvider);
  return ref.watch(videoFavoritesRepositoryProvider).count;
});
