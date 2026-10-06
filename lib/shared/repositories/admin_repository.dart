import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;

import '../../core/constants/firestore_paths.dart';
import '../../core/helpers/logger.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/firebase_service.dart';
import '../models/admin_models.dart';
import '../models/category_model.dart';
import '../models/content_model.dart';
import '../models/festival_model.dart';
import '../utils/result.dart';
import 'seed_data_source.dart';

/// Writes to the live library.
///
/// This is the only class in the app that writes to a public collection.
/// Everything else — favourites, history, progress — writes under
/// `users/{uid}`, where the worst case is one person's own data. A mistake here
/// reaches every reader, so the whole class is built around three rules:
///
/// **1. Writes are immediate and there is no draft state.** A save is live.
/// That is a real trade: a two-stage draft/publish flow would catch a bad edit
/// before anyone saw it. It was not built because the honest undo — restoring
/// the bundled text, which is in every binary already — is one tap and cannot
/// itself fail, and because a draft collection that the read path must merge is
/// a second source of truth for what a verse says. The panel says plainly that
/// saving is publishing rather than implying a safety net that is not there.
///
/// **2. Nothing here is a security boundary.** Every method assumes the caller
/// has already checked [AdminSession], and every method would still be rejected
/// by `firestore.rules` if that check were wrong or bypassed. The claim gates
/// the UI; the rules gate the data.
///
/// **3. Deletes are distinguished from reverts.** They are the same Firestore
/// operation and completely different acts: deleting an override restores the
/// bundled verse, deleting an added one destroys the only copy. The caller has
/// to say which it meant — see [PublishState.revertConsequence].
class AdminRepository {
  AdminRepository({
    required this._firebase,
    required this._connectivity,
    required this._seed,
  });

  final FirebaseService _firebase;
  final ConnectivityService _connectivity;
  final SeedDataSource _seed;

  FirebaseFirestore? get _db => _firebase.firestore;

  fb.User? get _user =>
      _firebase.isAvailable ? fb.FirebaseAuth.instance.currentUser : null;

  // =====================================================================
  // The gate
  // =====================================================================

  /// Reads the `admin` custom claim off the current ID token.
  ///
  /// [forceRefresh] re-fetches the token from the server. It matters more than
  /// it looks: custom claims are baked into the token at issue time, so an
  /// account granted admin a minute ago keeps reporting `noClaim` until its
  /// token rotates — up to an hour. That gap is the single most confusing thing
  /// about custom claims, so the screen exposes a forced refresh rather than
  /// leaving someone to guess whether the grant failed.
  Future<AdminSession> checkAccess({bool forceRefresh = false}) async {
    if (!_firebase.isAvailable) {
      return const AdminSession.denied(AdminGate.noFirebase);
    }

    final fb.User? user = _user;
    if (user == null) {
      return const AdminSession.denied(AdminGate.signedOut);
    }

    try {
      final fb.IdTokenResult token = await user.getIdTokenResult(forceRefresh);
      final bool isAdmin = token.claims?['admin'] == true;

      return AdminSession(
        gate: isAdmin ? AdminGate.granted : AdminGate.noClaim,
        email: user.email,
        checkedAt: DateTime.now(),
      );
    } on Object catch (error, stack) {
      // Offline is the common case, and it is not a denial — reporting it as
      // one would tell an admin their access had been revoked because they
      // walked into a lift.
      await _firebase.recordError(error, stack, reason: 'Admin claim check failed');
      return AdminSession(gate: AdminGate.unknown, email: user.email);
    }
  }

  // =====================================================================
  // Reading the live collections
  // =====================================================================

  /// Ids currently present in [collection] on the server.
  ///
  /// Read live rather than from the Hive cache, because the cache is refreshed
  /// on a 12-hour TTL and an admin who just saved something needs to see it
  /// now. The read is one shallow query per list open — small, and only for the
  /// handful of people who have the claim.
  Future<Result<Set<String>>> loadOverriddenIds(String collection) async {
    final FirebaseFirestore? db = _db;
    if (db == null) return const Result<Set<String>>.failure(_unavailable);
    if (_connectivity.isOffline) {
      return const Result<Set<String>>.failure(AppFailure.network());
    }

    try {
      final QuerySnapshot<Map<String, dynamic>> snapshot =
          await db.collection(collection).get();
      return Result<Set<String>>.success(
        snapshot.docs
            .map((QueryDocumentSnapshot<Map<String, dynamic>> d) => d.id)
            .toSet(),
      );
    } on Object catch (error, stack) {
      return _failure<Set<String>>(error, stack, 'Could not read $collection');
    }
  }

  /// Every festival override on the server, merged over nothing.
  ///
  /// Used by the festival editor so it edits what is actually live rather than
  /// the bundled version of a festival that has already been changed.
  Future<Result<List<FestivalModel>>> loadRemoteFestivals() async {
    final FirebaseFirestore? db = _db;
    if (db == null) return const Result<List<FestivalModel>>.failure(_unavailable);

    try {
      final QuerySnapshot<Map<String, dynamic>> snapshot =
          await db.collection(FirestorePaths.festivals).get();

      return Result<List<FestivalModel>>.success(
        <FestivalModel>[
          for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snapshot.docs)
            FestivalModel.fromJson(<String, dynamic>{...doc.data(), 'id': doc.id}),
        ],
      );
    } on Object catch (error, stack) {
      return _failure<List<FestivalModel>>(error, stack, 'Could not read festivals');
    }
  }

  // =====================================================================
  // Writes
  // =====================================================================

  /// Publishes a shloka.
  ///
  /// Writes the whole document rather than merging, so a field cleared in the
  /// editor is actually cleared on the server. A merge write would leave a
  /// removed `audioUrl` in place — the play button would keep working and the
  /// admin would have no way to tell why.
  Future<Result<void>> saveContent(
    ContentModel content, {
    required bool isNew,
  }) =>
      _write(
        collection: FirestorePaths.content,
        documentId: content.id,
        data: _stripId(content.toJson()),
        action: isNew ? AuditAction.created : AuditAction.updated,
        summary: content.title,
      );

  Future<Result<void>> saveCategory(
    CategoryModel category, {
    required bool isNew,
  }) =>
      _write(
        collection: FirestorePaths.categories,
        // `contentCount` is recomputed from the merged corpus on read, so
        // persisting it would only create a number that can disagree with what
        // the reader can actually open.
        documentId: category.id,
        data: _stripId(category.toJson())..remove('contentCount'),
        action: isNew ? AuditAction.created : AuditAction.updated,
        summary: category.title,
      );

  Future<Result<void>> saveFestival(
    FestivalModel festival, {
    required bool isNew,
  }) =>
      _write(
        collection: FirestorePaths.festivals,
        documentId: festival.id,
        data: _stripId(festival.toJson()),
        action: isNew ? AuditAction.created : AuditAction.updated,
        summary: '${festival.title} · ${festival.knownYears.length} '
            '${festival.knownYears.length == 1 ? 'year' : 'years'} dated',
      );

  /// Removes an override document.
  ///
  /// [wasBundled] decides only how this is recorded and described — the
  /// Firestore operation is identical either way. It is a required parameter
  /// rather than an inferred one because the caller is the only thing that
  /// knows whether it is undoing an edit or destroying the only copy, and a
  /// wrong guess here is a wrong confirmation dialog in front of a
  /// irreversible action.
  Future<Result<void>> removeOverride({
    required String collection,
    required String documentId,
    required bool wasBundled,
    String? summary,
  }) async {
    final FirebaseFirestore? db = _db;
    if (db == null) return const Result<void>.failure(_unavailable);

    try {
      await db.collection(collection).doc(documentId).delete();
      await _recordAudit(
        action: wasBundled ? AuditAction.reverted : AuditAction.deleted,
        collection: collection,
        documentId: documentId,
        summary: summary,
      );
      Log.i('Admin: removed $collection/$documentId');
      return const Result<void>.success(null);
    } on Object catch (error, stack) {
      return _failure<void>(error, stack, 'Could not remove $documentId');
    }
  }

  Future<Result<void>> _write({
    required String collection,
    required String documentId,
    required Map<String, dynamic> data,
    required AuditAction action,
    String? summary,
  }) async {
    final FirebaseFirestore? db = _db;
    if (db == null) return const Result<void>.failure(_unavailable);

    try {
      await db.collection(collection).doc(documentId).set(<String, dynamic>{
        ...data,
        'updatedAt': DateTime.now().toIso8601String(),
      });
      await _recordAudit(
        action: action,
        collection: collection,
        documentId: documentId,
        summary: summary,
      );
      Log.i('Admin: ${action.name} $collection/$documentId');
      return const Result<void>.success(null);
    } on Object catch (error, stack) {
      return _failure<void>(error, stack, 'Could not save $documentId');
    }
  }

  // =====================================================================
  // Seed import
  // =====================================================================

  /// Pushes the bundled library into Firestore, skipping anything already
  /// there.
  ///
  /// For standing up a fresh project: the bundled JSON matches the Firestore
  /// schema exactly, so this is a straight import rather than a conversion.
  ///
  /// **It never overwrites.** Every document that already exists is counted and
  /// left alone. The alternative — a bulk write that clobbers — is a single tap
  /// that could undo months of edits, and there is no plausible reading of
  /// "import the seed data" that should be allowed to do that. Re-running it
  /// after adding a category to the bundle imports exactly the new rows.
  Future<Result<ImportReport>> importSeed({
    void Function(int done, int total)? onProgress,
  }) async {
    final FirebaseFirestore? db = _db;
    if (db == null) return const Result<ImportReport>.failure(_unavailable);
    if (_connectivity.isOffline) {
      return const Result<ImportReport>.failure(AppFailure.network());
    }

    try {
      final List<CategoryModel> categories = await _seed.loadCategories();
      final List<ContentModel> content = await _seed.loadContent();
      final List<FestivalModel> festivals = await _seed.loadFestivals();

      final Set<String> existingCategories =
          await _existingIds(db, FirestorePaths.categories);
      final Set<String> existingContent =
          await _existingIds(db, FirestorePaths.content);
      final Set<String> existingFestivals =
          await _existingIds(db, FirestorePaths.festivals);

      final List<_PendingDoc> pending = <_PendingDoc>[
        for (final CategoryModel c in categories)
          if (!existingCategories.contains(c.id))
            _PendingDoc(
              FirestorePaths.categories,
              c.id,
              _stripId(c.toJson())..remove('contentCount'),
            ),
        for (final ContentModel c in content)
          if (!existingContent.contains(c.id))
            _PendingDoc(FirestorePaths.content, c.id, _stripId(c.toJson())),
        for (final FestivalModel f in festivals)
          if (!existingFestivals.contains(f.id))
            _PendingDoc(FirestorePaths.festivals, f.id, _stripId(f.toJson())),
      ];

      final int skipped = categories.length +
          content.length +
          festivals.length -
          pending.length;

      // Firestore caps a batch at 500 operations. 400 leaves headroom and keeps
      // each commit small enough that a failure mid-import loses one chunk
      // rather than the whole run — and because the import is skip-if-exists,
      // re-running after a partial failure picks up exactly where it stopped.
      const int batchSize = 400;
      int done = 0;

      for (int start = 0; start < pending.length; start += batchSize) {
        final int end = (start + batchSize).clamp(0, pending.length);
        final WriteBatch batch = db.batch();

        for (final _PendingDoc doc in pending.sublist(start, end)) {
          batch.set(db.collection(doc.collection).doc(doc.id), doc.data);
        }

        await batch.commit();
        done = end;
        onProgress?.call(done, pending.length);
      }

      final ImportReport report = ImportReport(
        categories: pending
            .where((_PendingDoc d) => d.collection == FirestorePaths.categories)
            .length,
        content: pending
            .where((_PendingDoc d) => d.collection == FirestorePaths.content)
            .length,
        festivals: pending
            .where((_PendingDoc d) => d.collection == FirestorePaths.festivals)
            .length,
        skipped: skipped,
      );

      if (report.written > 0) {
        await _recordAudit(
          action: AuditAction.imported,
          collection: 'seed',
          documentId: 'v${SeedDataSource.seedVersion}',
          summary: '${report.written} documents imported, $skipped left alone',
        );
      }

      Log.i('Admin: imported ${report.written} docs, skipped $skipped');
      return Result<ImportReport>.success(report);
    } on Object catch (error, stack) {
      return _failure<ImportReport>(error, stack, 'Import failed');
    }
  }

  Future<Set<String>> _existingIds(FirebaseFirestore db, String collection) async {
    final QuerySnapshot<Map<String, dynamic>> snapshot =
        await db.collection(collection).get();
    return snapshot.docs
        .map((QueryDocumentSnapshot<Map<String, dynamic>> d) => d.id)
        .toSet();
  }

  // =====================================================================
  // Audit
  // =====================================================================

  /// The most recent admin writes, newest first.
  Future<Result<List<AuditEntry>>> loadAudit({int limit = 100}) async {
    final FirebaseFirestore? db = _db;
    if (db == null) return const Result<List<AuditEntry>>.failure(_unavailable);

    try {
      final QuerySnapshot<Map<String, dynamic>> snapshot = await db
          .collection(FirestorePaths.adminAudit)
          .orderBy('at', descending: true)
          .limit(limit)
          .get();

      return Result<List<AuditEntry>>.success(
        <AuditEntry>[
          for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snapshot.docs)
            AuditEntry.fromJson(doc.id, doc.data()),
        ],
      );
    } on Object catch (error, stack) {
      return _failure<List<AuditEntry>>(error, stack, 'Could not read the audit log');
    }
  }

  /// Appends to the audit log.
  ///
  /// Deliberately **not** awaited into the caller's result: a write that
  /// succeeded must not be reported as failed because its log entry did not
  /// land. The edit is the thing the admin cares about; the log is bookkeeping,
  /// and a missing line in it is recoverable in a way a lost edit is not.
  Future<void> _recordAudit({
    required AuditAction action,
    required String collection,
    required String documentId,
    String? summary,
  }) async {
    final FirebaseFirestore? db = _db;
    if (db == null) return;

    try {
      final fb.User? user = _user;
      await db.collection(FirestorePaths.adminAudit).add(
            AuditEntry(
              id: '',
              action: action,
              collection: collection,
              documentId: documentId,
              at: DateTime.now(),
              actorUid: user?.uid,
              actorEmail: user?.email,
              summary: summary,
            ).toJson(),
          );
    } on Object catch (error) {
      Log.w('Admin: audit entry not recorded ($error)');
    }
  }

  // =====================================================================
  // Plumbing
  // =====================================================================

  static const AppFailure _unavailable = AppFailure(
    'This build has no Firebase project, so there is no live library to edit.',
    kind: FailureKind.permission,
  );

  /// Maps a Firestore exception to something worth reading.
  ///
  /// `permission-denied` gets its own message because it is the one failure
  /// with a specific, actionable cause: the claim in the token and the claim
  /// the rules expect have diverged, which almost always means the token is
  /// stale rather than that access was revoked.
  Future<Result<T>> _failure<T>(Object error, StackTrace stack, String context) async {
    await _firebase.recordError(error, stack, reason: 'Admin: $context');

    final String code = error is FirebaseException ? error.code : '';
    final AppFailure failure = switch (code) {
      'permission-denied' => const AppFailure(
          'The server rejected that write. Your admin claim may have been '
              'granted after this session started — refresh your access and try '
              'again.',
          kind: FailureKind.permission,
        ),
      'unavailable' => const AppFailure.network(
          'Could not reach Firestore. Your edit was not saved.',
        ),
      _ => AppFailure('$context. Your edit was not saved.', cause: error),
    };
    return Result<T>.failure(failure);
  }

  /// The document id lives in the path, not the body — `fromFirestore` puts it
  /// back on read. Storing it twice invites the two to disagree.
  static Map<String, dynamic> _stripId(Map<String, dynamic> json) =>
      Map<String, dynamic>.from(json)..remove('id');
}

class _PendingDoc {
  const _PendingDoc(this.collection, this.id, this.data);

  final String collection;
  final String id;
  final Map<String, dynamic> data;
}
