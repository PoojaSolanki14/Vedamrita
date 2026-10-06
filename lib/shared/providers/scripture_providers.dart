import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/content_model.dart';
import '../models/scripture_model.dart';
import '../repositories/scripture_repository.dart';
import 'core_providers.dart';

/// Read-side providers for the complete-texts library.
///
/// The split here mirrors the repository's: index providers are keep-alive
/// because they are small and browsed constantly, while anything holding verse
/// bodies auto-disposes so leaving a chapter releases it. Without that, reading
/// straight through a long work would accumulate every chapter in the provider
/// container even though the repository's own LRU cache is bounded at six.

// ---------------------------------------------------------------------------
// Index
// ---------------------------------------------------------------------------

/// Every work, ordered. Loaded once and kept — this is one small JSON file, and
/// it backs the works list, the search section and every progress readout.
final FutureProvider<List<ScriptureWork>> scriptureWorksProvider =
    FutureProvider<List<ScriptureWork>>(
  (Ref ref) => ref.watch(scriptureRepositoryProvider).getWorks(),
);

final scriptureWorkProvider = FutureProvider.family<ScriptureWork?, String>(
  (Ref ref, String workId) => ref.watch(scriptureRepositoryProvider).getWork(workId),
);

// ---------------------------------------------------------------------------
// Chapter bodies
// ---------------------------------------------------------------------------

/// Identifies one chapter. A record rather than two family arguments because
/// Riverpod families take a single key — and records compare by value, so the
/// same chapter asked for twice hits the same provider instead of leaking a new
/// one per rebuild.
typedef ChapterRef = ({String workId, int chapter});

/// The verses of one chapter, in authored order.
///
/// Auto-disposing: a chapter body is the largest single object the app holds,
/// and the reader has usually moved on by the time the user comes back.
final chapterVersesProvider = FutureProvider.family<List<ContentModel>, ChapterRef>(
  (Ref ref, ChapterRef location) =>
      ref.watch(scriptureRepositoryProvider).getChapter(location.workId, location.chapter),
  isAutoDispose: true,
);

// ---------------------------------------------------------------------------
// Progress
// ---------------------------------------------------------------------------

/// Bumped whenever a verse is marked read, so every progress readout on screen
/// refreshes at once.
///
/// Progress lives in Hive rather than in provider state, so there is nothing to
/// listen to — this counter is the change signal. It is deliberately not a
/// stream off the box: Hive would fire for writes this app does not care about,
/// and the write path is small enough to notify explicitly.
class ScriptureProgressTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final NotifierProvider<ScriptureProgressTick, int> scriptureProgressTickProvider =
    NotifierProvider<ScriptureProgressTick, int>(ScriptureProgressTick.new);

/// How far the reader has got through one work.
final workProgressProvider = FutureProvider.family<WorkProgress, String>(
  (Ref ref, String workId) {
    ref.watch(scriptureProgressTickProvider);
    return ref.watch(scriptureRepositoryProvider).progressFor(workId);
  },
);

/// Which verses of a work have been opened, for the tick marks on a verse list.
///
/// Synchronous: this reads one already-open Hive box, and making the list wait
/// on a future would flash unticked rows on every rebuild.
final readVerseIdsProvider = Provider.family<Set<String>, String>(
  (Ref ref, String workId) {
    ref.watch(scriptureProgressTickProvider);
    return ref.watch(scriptureRepositoryProvider).readVerseIds(workId);
  },
);

// ---------------------------------------------------------------------------
// Search
// ---------------------------------------------------------------------------

/// Works and chapters matching [query], for the global search screen.
///
/// Index-only, so it costs no verse parsing. Searching *inside* a work is
/// deliberately not a provider: it parses the whole text, so it belongs to the
/// screen that asks for it explicitly rather than to anything that could be
/// watched by accident. See [ScriptureRepository.searchWithin].
final scriptureIndexSearchProvider = FutureProvider.family<
    ({List<ScriptureWork> works, List<ChapterSummary> chapters}), String>(
  (Ref ref, String query) =>
      ref.watch(scriptureRepositoryProvider).searchIndex(query),
  isAutoDispose: true,
);

// ---------------------------------------------------------------------------
// Write side
// ---------------------------------------------------------------------------

/// The one way progress is written.
class ScriptureController {
  const ScriptureController(this._ref);

  final Ref _ref;

  /// Marks [content] read if it is a verse. Safe to call with any content —
  /// the reader does exactly that, without checking first.
  Future<void> recordRead(ContentModel content) async {
    final ScripturePosition? position = content.position;
    if (position == null) return;

    await _ref.read(scriptureRepositoryProvider).recordVerseRead(content);
    _ref.read(scriptureProgressTickProvider.notifier).bump();
  }

  Future<void> clearProgress() async {
    await _ref.read(scriptureRepositoryProvider).clearProgress();
    _ref.read(scriptureProgressTickProvider.notifier).bump();
  }
}

final Provider<ScriptureController> scriptureControllerProvider =
    Provider<ScriptureController>(ScriptureController.new);

// ---------------------------------------------------------------------------
// Reader support
// ---------------------------------------------------------------------------

/// The verse before and after [verseId] within its work, crossing chapter
/// boundaries.
///
/// Returns a pair of nulls for anything that is not a scripture verse, which is
/// what lets the reader ask unconditionally.
final verseNeighboursProvider =
    FutureProvider.family<({ContentModel? previous, ContentModel? next}), String>(
  (Ref ref, String verseId) async {
    final ScriptureRepository repository = ref.watch(scriptureRepositoryProvider);
    return (
      previous: await repository.adjacentVerse(verseId, offset: -1),
      next: await repository.adjacentVerse(verseId, offset: 1),
    );
  },
  isAutoDispose: true,
);
