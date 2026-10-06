
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/audio_service.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/firebase_service.dart';
import '../../core/services/local_storage_service.dart';
import '../../core/services/sync_service.dart';
import '../repositories/account_repository.dart';
import '../repositories/admin_repository.dart';
import '../repositories/auth_repository.dart';
import '../repositories/content_repository.dart';
import '../repositories/favorites_repository.dart';
import '../repositories/history_repository.dart';
import '../repositories/scripture_repository.dart';
import '../repositories/seed_data_source.dart';
import '../repositories/settings_repository.dart';
import '../repositories/syncable.dart';
import '../repositories/video_favorites_repository.dart';

/// Dependency-injection roots.
///
/// Every service and repository enters the app through exactly one provider
/// here. Nothing constructs a repository inline, which is what makes the whole
/// graph overridable in tests:
///
/// ```dart
/// ProviderContainer.test(overrides: [
///   contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
/// ]);
/// ```
///
/// Note on Riverpod 3: providers are keep-alive by default (`isAutoDispose`
/// opts into disposal), so these singletons live for the app's lifetime
/// without an explicit `keepAlive` call.

// ---------------------------------------------------------------------------
// Services — initialised in bootstrap, exposed here as plain values.
// ---------------------------------------------------------------------------

final Provider<LocalStorageService> localStorageProvider =
    Provider<LocalStorageService>((Ref ref) => LocalStorageService.instance);

final Provider<FirebaseService> firebaseServiceProvider =
    Provider<FirebaseService>((Ref ref) => FirebaseService.instance);

final Provider<ConnectivityService> connectivityServiceProvider =
    Provider<ConnectivityService>((Ref ref) => ConnectivityService.instance);

final Provider<AudioService> audioServiceProvider =
    Provider<AudioService>((Ref ref) => AudioService.instance);

final Provider<SeedDataSource> seedDataSourceProvider =
    Provider<SeedDataSource>((Ref ref) => SeedDataSource());

// ---------------------------------------------------------------------------
// Repositories
// ---------------------------------------------------------------------------

final Provider<ScriptureRepository> scriptureRepositoryProvider =
    Provider<ScriptureRepository>(
  (Ref ref) => ScriptureRepository(
    storage: ref.watch(localStorageProvider),
    firebase: ref.watch(firebaseServiceProvider),
    connectivity: ref.watch(connectivityServiceProvider),
  ),
);

final Provider<ContentRepository> contentRepositoryProvider =
    Provider<ContentRepository>((Ref ref) {
  final ContentRepository repository = ContentRepository(
    seed: ref.watch(seedDataSourceProvider),
    scripture: ref.watch(scriptureRepositoryProvider),
    storage: ref.watch(localStorageProvider),
    firebase: ref.watch(firebaseServiceProvider),
    connectivity: ref.watch(connectivityServiceProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

final Provider<AuthRepository> authRepositoryProvider = Provider<AuthRepository>(
  (Ref ref) => AuthRepository(
    firebase: ref.watch(firebaseServiceProvider),
    storage: ref.watch(localStorageProvider),
  ),
);

final Provider<FavoritesRepository> favoritesRepositoryProvider =
    Provider<FavoritesRepository>(
  (Ref ref) => FavoritesRepository(
    storage: ref.watch(localStorageProvider),
    firebase: ref.watch(firebaseServiceProvider),
    connectivity: ref.watch(connectivityServiceProvider),
  ),
);

final Provider<HistoryRepository> historyRepositoryProvider = Provider<HistoryRepository>(
  (Ref ref) => HistoryRepository(
    storage: ref.watch(localStorageProvider),
    firebase: ref.watch(firebaseServiceProvider),
    connectivity: ref.watch(connectivityServiceProvider),
  ),
);

/// Saved videos. Local-only by design — see the class doc for why it is not
/// folded into [favoritesRepositoryProvider].
final Provider<VideoFavoritesRepository> videoFavoritesRepositoryProvider =
    Provider<VideoFavoritesRepository>(
  (Ref ref) => VideoFavoritesRepository(storage: ref.watch(localStorageProvider)),
);

final Provider<SettingsRepository> settingsRepositoryProvider = Provider<SettingsRepository>(
  (Ref ref) => SettingsRepository(storage: ref.watch(localStorageProvider)),
);

final Provider<AccountRepository> accountRepositoryProvider = Provider<AccountRepository>(
  (Ref ref) => AccountRepository(
    storage: ref.watch(localStorageProvider),
    firebase: ref.watch(firebaseServiceProvider),
    connectivity: ref.watch(connectivityServiceProvider),
  ),
);

/// The only writer to a public collection. Deliberately *not* registered as a
/// [Syncable]: administering the library is an explicit act, not something that
/// should happen because the app came back to the foreground.
final Provider<AdminRepository> adminRepositoryProvider = Provider<AdminRepository>(
  (Ref ref) => AdminRepository(
    firebase: ref.watch(firebaseServiceProvider),
    connectivity: ref.watch(connectivityServiceProvider),
    seed: ref.watch(seedDataSourceProvider),
  ),
);

// ---------------------------------------------------------------------------
// Sync
// ---------------------------------------------------------------------------

/// Everything that syncs, in the order it runs.
///
/// Order matters once: the account document is written first, so a brand-new
/// device has a profile on the server before any subcollection hangs off it.
/// Everything after is independent, and one failing does not stop the rest.
final Provider<List<Syncable>> syncablesProvider = Provider<List<Syncable>>(
  (Ref ref) => <Syncable>[
    ref.watch(accountRepositoryProvider),
    ref.watch(favoritesRepositoryProvider),
    ref.watch(historyRepositoryProvider),
    ref.watch(scriptureRepositoryProvider),
  ],
);

final Provider<SyncService> syncServiceProvider = Provider<SyncService>(
  (Ref ref) => SyncService(
    storage: ref.watch(localStorageProvider),
    firebase: ref.watch(firebaseServiceProvider),
    connectivity: ref.watch(connectivityServiceProvider),
    syncables: ref.watch(syncablesProvider),
  ),
);

// ---------------------------------------------------------------------------
// Connectivity
// ---------------------------------------------------------------------------

/// Live network status. Seeded with the service's current value so the first
/// build is correct rather than optimistic.
final StreamProvider<NetworkStatus> networkStatusProvider =
    StreamProvider<NetworkStatus>((Ref ref) {
  final ConnectivityService service = ref.watch(connectivityServiceProvider);
  return service.onStatusChange;
});

/// Convenience boolean for the offline banner.
final Provider<bool> isOfflineProvider = Provider<bool>((Ref ref) {
  final ConnectivityService service = ref.watch(connectivityServiceProvider);
  return ref.watch(networkStatusProvider).maybeWhen(
        data: (NetworkStatus status) => status.isOffline,
        orElse: () => service.isOffline,
      );
});
