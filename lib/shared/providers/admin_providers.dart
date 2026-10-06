import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/firestore_paths.dart';
import '../models/admin_models.dart';
import '../models/category_model.dart';
import '../models/content_model.dart';
import '../models/festival_model.dart';
import '../repositories/admin_repository.dart';
import '../repositories/content_repository.dart';
import '../utils/result.dart';
import 'auth_providers.dart';
import 'core_providers.dart';

/// Providers for the admin panel.
///
/// The list providers here are auto-dispose, which is the opposite of the rest
/// of the provider graph and deliberate: they hold a live view of a *public*
/// collection, refetched from the server rather than served from cache, and
/// almost every user of the app will never open the screen that reads them.
/// Keeping them alive for the session would mean a permanent second copy of the
/// content index in memory to support a screen nobody visited.
///
/// [adminSessionProvider] is the exception in practice — [isAdminProvider] is
/// keep-alive and Settings watches it, so the claim stays resolved for the
/// session. That is correct: it is one small value, and re-reading the token
/// every time Settings scrolls into view would be the wasteful option.

// ---------------------------------------------------------------------------
// The gate
// ---------------------------------------------------------------------------

/// The current user's admin claim.
///
/// Re-checked whenever the auth session changes, so signing out of an admin
/// account puts the panel away in the same frame the account goes.
///
/// This decides what is *shown*. It decides nothing about what is permitted —
/// `firestore.rules` checks the same claim server-side on every write, and is
/// the only reason any of this is safe.
final FutureProvider<AdminSession> adminSessionProvider = FutureProvider<AdminSession>(
  (Ref ref) {
    // Depend on the session so a sign-out invalidates the claim rather than
    // leaving a stale `granted` behind a screen that no longer has a token.
    ref.watch(currentUserProvider);
    return ref.watch(adminRepositoryProvider).checkAccess();
  },
  isAutoDispose: true,
);

/// Whether to show the admin entry point at all.
///
/// Resolves to false while the claim is still being checked, so Settings does
/// not flash a tile at every user for the length of one token read.
final Provider<bool> isAdminProvider = Provider<bool>(
  (Ref ref) => ref.watch(adminSessionProvider).maybeWhen(
        data: (AdminSession session) => session.isAdmin,
        orElse: () => false,
      ),
);

/// Forces a token refresh and re-reads the claim.
///
/// This exists as an explicit action for one reason: a claim granted after the
/// current token was issued is invisible until that token rotates, which can be
/// up to an hour. Without a way to force it, *having just been granted admin*
/// looks identical to *having been refused it*.
///
/// The `int` argument is a nonce — a new value is a new provider instance, and
/// therefore a genuinely new check rather than a cached one.
final adminRefreshProvider = FutureProvider.family<AdminSession, int>(
  (Ref ref, int nonce) =>
      ref.watch(adminRepositoryProvider).checkAccess(forceRefresh: true),
  isAutoDispose: true,
);

// ---------------------------------------------------------------------------
// Change propagation
// ---------------------------------------------------------------------------

/// Bumped after every successful write, to re-read the live id sets.
///
/// The content providers do not need to watch this: the repository's own change
/// stream already invalidates them, and [ContentRepository.refreshAfterAdminWrite]
/// fires it. What this exists for is the id sets below, which are read straight
/// from Firestore and have nothing to hang off.
class AdminRevision extends Notifier<int> {
  @override
  int build() => 0;

  /// Signals that the live library changed, and pulls the change back down so
  /// the editor's own device reflects it immediately. An admin who cannot see
  /// their own edit has no way to tell a successful save from a silent failure.
  Future<void> bump() async {
    await ref.read(contentRepositoryProvider).refreshAfterAdminWrite();
    state = state + 1;
  }
}

final NotifierProvider<AdminRevision, int> adminRevisionProvider =
    NotifierProvider<AdminRevision, int>(AdminRevision.new);

/// Ids present in a live Firestore collection.
///
/// A failure resolves to an empty set rather than to an error, because the list
/// screens stay useful without it: every row falls back to reading "Bundled",
/// which is the truth for all but a handful of records and is a far better
/// failure than an error page over a browsable corpus. The screens say so
/// rather than presenting the labels as authoritative — see
/// [adminOverridesResolvedProvider].
final adminOverriddenIdsProvider = FutureProvider.family<Set<String>, String>(
  (Ref ref, String collection) async {
    ref.watch(adminRevisionProvider);

    final Result<Set<String>> result =
        await ref.watch(adminRepositoryProvider).loadOverriddenIds(collection);
    return result.valueOrNull ?? const <String>{};
  },
  isAutoDispose: true,
);

/// True when the override labels on a list are known to be complete.
///
/// Drives a one-line caveat rather than an error state — the difference between
/// "these labels may be stale" and "this screen failed" matters when the
/// underlying list is perfectly readable either way.
final adminOverridesResolvedProvider = FutureProvider.family<bool, String>(
  (Ref ref, String collection) async {
    ref.watch(adminRevisionProvider);

    final Result<Set<String>> result =
        await ref.watch(adminRepositoryProvider).loadOverriddenIds(collection);
    return result.isSuccess;
  },
  isAutoDispose: true,
);

// ---------------------------------------------------------------------------
// What ships in the binary
// ---------------------------------------------------------------------------

/// Ids that ship in the app binary.
///
/// Read straight from the seed source rather than from the merged corpus. The
/// merged view already has the overrides folded into it, so asking it what is
/// bundled would answer "everything" — collapsing [PublishState.added] into
/// [PublishState.edited] and losing exactly the distinction that decides
/// whether deleting a record is reversible.
final FutureProvider<Set<String>> adminBundledContentIdsProvider =
    FutureProvider<Set<String>>(
  (Ref ref) async {
    final List<ContentModel> seeded =
        await ref.watch(seedDataSourceProvider).loadContent();
    return seeded.map((ContentModel c) => c.id).toSet();
  },
  isAutoDispose: true,
);

final FutureProvider<Set<String>> adminBundledCategoryIdsProvider =
    FutureProvider<Set<String>>(
  (Ref ref) async {
    final List<CategoryModel> seeded =
        await ref.watch(seedDataSourceProvider).loadCategories();
    return seeded.map((CategoryModel c) => c.id).toSet();
  },
  isAutoDispose: true,
);

final FutureProvider<Set<String>> adminBundledFestivalIdsProvider =
    FutureProvider<Set<String>>(
  (Ref ref) async {
    final List<FestivalModel> seeded =
        await ref.watch(seedDataSourceProvider).loadFestivals();
    return seeded.map((FestivalModel f) => f.id).toSet();
  },
  isAutoDispose: true,
);

// ---------------------------------------------------------------------------
// Content
// ---------------------------------------------------------------------------

/// How an admin list is being narrowed.
class AdminFilter {
  const AdminFilter({this.query = '', this.categoryId, this.overriddenOnly = false});

  final String query;
  final String? categoryId;

  /// Show only records that differ from what shipped in the binary. This is the
  /// "what have I actually changed" view, and it is the one an admin returning
  /// after a week opens first.
  final bool overriddenOnly;

  bool get isActive => query.trim().isNotEmpty || categoryId != null || overriddenOnly;

  int get activeCount =>
      (query.trim().isNotEmpty ? 1 : 0) +
      (categoryId != null ? 1 : 0) +
      (overriddenOnly ? 1 : 0);

  AdminFilter copyWith({
    String? query,
    String? categoryId,
    bool clearCategory = false,
    bool? overriddenOnly,
  }) =>
      AdminFilter(
        query: query ?? this.query,
        categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
        overriddenOnly: overriddenOnly ?? this.overriddenOnly,
      );
}

class AdminFilterNotifier extends Notifier<AdminFilter> {
  @override
  AdminFilter build() => const AdminFilter();

  void setQuery(String value) => state = state.copyWith(query: value);

  void setCategory(String? id) => state =
      id == null ? state.copyWith(clearCategory: true) : state.copyWith(categoryId: id);

  void toggleOverriddenOnly() =>
      state = state.copyWith(overriddenOnly: !state.overriddenOnly);

  void clear() => state = const AdminFilter();
}

final NotifierProvider<AdminFilterNotifier, AdminFilter> adminFilterProvider =
    NotifierProvider<AdminFilterNotifier, AdminFilter>(
  AdminFilterNotifier.new,
  isAutoDispose: true,
);

/// The content list, filtered and labelled with where each row comes from.
final FutureProvider<List<AdminRecord<ContentModel>>> adminContentProvider =
    FutureProvider<List<AdminRecord<ContentModel>>>(
  (Ref ref) async {
    final AdminFilter filter = ref.watch(adminFilterProvider);
    final ContentRepository repository = ref.watch(contentRepositoryProvider);

    final Set<String> overridden =
        await ref.watch(adminOverriddenIdsProvider(FirestorePaths.content).future);
    final Set<String> bundled = await ref.watch(adminBundledContentIdsProvider.future);

    // Search through the repository so the panel matches on exactly what the
    // app's own search matches on — an admin looking for a verse the way a
    // reader would should find the same thing the reader does.
    final List<ContentModel> items = filter.query.trim().isEmpty
        ? await repository.getAllContent()
        : await repository.search(filter.query, limit: 200);

    return <AdminRecord<ContentModel>>[
      for (final ContentModel item in items)
        if (filter.categoryId == null || item.categoryId == filter.categoryId)
          if (!filter.overriddenOnly || overridden.contains(item.id))
            AdminRecord<ContentModel>(
              id: item.id,
              value: item,
              state: publishStateFor(
                id: item.id,
                bundledIds: bundled,
                overriddenIds: overridden,
              ),
            ),
    ];
  },
  isAutoDispose: true,
);

// ---------------------------------------------------------------------------
// Categories
// ---------------------------------------------------------------------------

final FutureProvider<List<AdminRecord<CategoryModel>>> adminCategoriesProvider =
    FutureProvider<List<AdminRecord<CategoryModel>>>(
  (Ref ref) async {
    ref.watch(adminRevisionProvider);

    final List<CategoryModel> categories =
        await ref.watch(contentRepositoryProvider).getCategories();
    final Set<String> overridden =
        await ref.watch(adminOverriddenIdsProvider(FirestorePaths.categories).future);
    final Set<String> bundled =
        await ref.watch(adminBundledCategoryIdsProvider.future);

    return <AdminRecord<CategoryModel>>[
      for (final CategoryModel category in categories)
        AdminRecord<CategoryModel>(
          id: category.id,
          value: category,
          state: publishStateFor(
            id: category.id,
            bundledIds: bundled,
            overriddenIds: overridden,
          ),
        ),
    ];
  },
  isAutoDispose: true,
);

/// How many items each category holds, used to warn about a category that would
/// open onto an empty screen.
final FutureProvider<Map<String, int>> adminContentCountsProvider =
    FutureProvider<Map<String, int>>(
  (Ref ref) async {
    final List<ContentModel> all =
        await ref.watch(contentRepositoryProvider).getAllContent();

    final Map<String, int> counts = <String, int>{};
    for (final ContentModel item in all) {
      counts[item.categoryId] = (counts[item.categoryId] ?? 0) + 1;
    }
    return counts;
  },
  isAutoDispose: true,
);

// ---------------------------------------------------------------------------
// Festivals
// ---------------------------------------------------------------------------

final FutureProvider<List<AdminRecord<FestivalModel>>> adminFestivalsProvider =
    FutureProvider<List<AdminRecord<FestivalModel>>>(
  (Ref ref) async {
    ref.watch(adminRevisionProvider);

    final List<FestivalModel> festivals =
        await ref.watch(contentRepositoryProvider).getFestivals();
    final Set<String> overridden =
        await ref.watch(adminOverriddenIdsProvider(FirestorePaths.festivals).future);
    final Set<String> bundled =
        await ref.watch(adminBundledFestivalIdsProvider.future);

    return <AdminRecord<FestivalModel>>[
      for (final FestivalModel festival in festivals)
        AdminRecord<FestivalModel>(
          id: festival.id,
          value: festival,
          state: publishStateFor(
            id: festival.id,
            bundledIds: bundled,
            overriddenIds: overridden,
          ),
        ),
    ];
  },
  isAutoDispose: true,
);

/// The years the festival calendar covers *as a whole*.
///
/// Computed as the years covered by a majority of festivals, rather than by the
/// union or the intersection. The union would call every unextended festival
/// wrong the moment one of them gained a new year; the intersection would stop
/// acknowledging the new year at all until the last festival caught up. What an
/// editor needs to know is what the rest of the calendar looks like, and that
/// is the majority.
final FutureProvider<Set<int>> adminCalendarYearsProvider = FutureProvider<Set<int>>(
  (Ref ref) async {
    final List<FestivalModel> festivals =
        await ref.watch(contentRepositoryProvider).getFestivals();
    if (festivals.isEmpty) return const <int>{};

    final Map<int, int> yearCounts = <int, int>{};
    for (final FestivalModel festival in festivals) {
      for (final int year in festival.knownYears) {
        yearCounts[year] = (yearCounts[year] ?? 0) + 1;
      }
    }

    final int majority = (festivals.length / 2).ceil();
    return yearCounts.entries
        .where((MapEntry<int, int> e) => e.value >= majority)
        .map((MapEntry<int, int> e) => e.key)
        .toSet();
  },
  isAutoDispose: true,
);

/// Every content id that exists, for validating a festival's reading list.
final FutureProvider<Set<String>> adminAllContentIdsProvider =
    FutureProvider<Set<String>>(
  (Ref ref) async {
    final List<ContentModel> all =
        await ref.watch(contentRepositoryProvider).getAllContent();
    return all.map((ContentModel c) => c.id).toSet();
  },
  isAutoDispose: true,
);

// ---------------------------------------------------------------------------
// Audit
// ---------------------------------------------------------------------------

/// The audit log, with its failure preserved rather than flattened.
///
/// A [Result] instead of a throwing provider because a missing audit log and a
/// broken one need different words on screen, and an `AsyncError` here would
/// render as "something went wrong" over what is usually just an unindexed
/// collection on a project nobody has written to yet.
final FutureProvider<Result<List<AuditEntry>>> adminAuditProvider =
    FutureProvider<Result<List<AuditEntry>>>(
  (Ref ref) {
    ref.watch(adminRevisionProvider);
    return ref.watch(adminRepositoryProvider).loadAudit();
  },
  isAutoDispose: true,
);

// ---------------------------------------------------------------------------
// Save
// ---------------------------------------------------------------------------

/// What a save is doing right now.
class AdminSaveState {
  const AdminSaveState({this.isSaving = false, this.failure, this.savedAt});

  final bool isSaving;
  final AppFailure? failure;
  final DateTime? savedAt;

  String? get errorMessage => failure?.message;
}

/// Runs the writes and reports honestly on them.
///
/// Note what is deliberately absent: an optimistic local update. A save that
/// failed server-side while the editor showed it as applied is the worst
/// available outcome here — the admin closes the screen believing a correction
/// went out to every reader, and it did not. So the UI waits for the round trip
/// and says which way it went.
class AdminSaveController extends Notifier<AdminSaveState> {
  @override
  AdminSaveState build() => const AdminSaveState();

  AdminRepository get _repository => ref.read(adminRepositoryProvider);

  Future<bool> saveContent(ContentModel content, {required bool isNew}) =>
      _run(() => _repository.saveContent(content, isNew: isNew));

  Future<bool> saveCategory(CategoryModel category, {required bool isNew}) =>
      _run(() => _repository.saveCategory(category, isNew: isNew));

  Future<bool> saveFestival(FestivalModel festival, {required bool isNew}) =>
      _run(() => _repository.saveFestival(festival, isNew: isNew));

  Future<bool> removeOverride({
    required String collection,
    required String documentId,
    required PublishState state,
    String? summary,
  }) =>
      _run(
        () => _repository.removeOverride(
          collection: collection,
          documentId: documentId,
          wasBundled: state == PublishState.edited,
          summary: summary,
        ),
      );

  Future<bool> _run(Future<Result<void>> Function() action) async {
    state = const AdminSaveState(isSaving: true);
    final Result<void> result = await action();

    if (result.isFailure) {
      state = AdminSaveState(failure: result.failureOrNull);
      return false;
    }

    // Pull the change back down before reporting success, so returning to the
    // list shows the new value rather than the pre-edit one.
    await ref.read(adminRevisionProvider.notifier).bump();
    state = AdminSaveState(savedAt: DateTime.now());
    return true;
  }

  void clearError() => state = const AdminSaveState();
}

final NotifierProvider<AdminSaveController, AdminSaveState> adminSaveProvider =
    NotifierProvider<AdminSaveController, AdminSaveState>(
  AdminSaveController.new,
  isAutoDispose: true,
);

// ---------------------------------------------------------------------------
// Import
// ---------------------------------------------------------------------------

/// Progress through a seed import.
class AdminImportState {
  const AdminImportState({
    this.isRunning = false,
    this.done = 0,
    this.total = 0,
    this.report,
    this.failure,
  });

  final bool isRunning;
  final int done;
  final int total;
  final ImportReport? report;
  final AppFailure? failure;

  /// Null until the first batch reports, so the bar starts indeterminate rather
  /// than sitting at a confident 0%.
  double? get progress => total == 0 ? null : done / total;
}

class AdminImportController extends Notifier<AdminImportState> {
  @override
  AdminImportState build() => const AdminImportState();

  Future<void> run() async {
    if (state.isRunning) return;
    state = const AdminImportState(isRunning: true);

    final Result<ImportReport> result =
        await ref.read(adminRepositoryProvider).importSeed(
      onProgress: (int done, int total) {
        state = AdminImportState(isRunning: true, done: done, total: total);
      },
    );

    if (result.isFailure) {
      state = AdminImportState(failure: result.failureOrNull);
      return;
    }

    final ImportReport report = result.valueOrNull ?? const ImportReport.empty();
    if (report.written > 0) {
      await ref.read(adminRevisionProvider.notifier).bump();
    }
    state = AdminImportState(report: report);
  }

  void reset() => state = const AdminImportState();
}

final NotifierProvider<AdminImportController, AdminImportState> adminImportProvider =
    NotifierProvider<AdminImportController, AdminImportState>(
  AdminImportController.new,
  isAutoDispose: true,
);
