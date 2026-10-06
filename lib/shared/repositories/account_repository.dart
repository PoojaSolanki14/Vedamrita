import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/firestore_paths.dart';
import '../../core/helpers/logger.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/firebase_service.dart';
import '../../core/services/local_storage_service.dart';
import '../models/user_model.dart';
import 'syncable.dart';

/// The account document, and the half of the user's preferences that belongs to
/// the person rather than to the device.
///
/// ## The line this draws
///
/// Theme, font size, keep-screen-awake and show-transliteration stay on the
/// device, deliberately. They are properties of *this screen in this room* —
/// someone reading on a phone at night and a tablet at their desk wants
/// different answers, and forcing them to agree is a misfeature dressed as a
/// feature.
///
/// Preferred meaning language, favourite deity, home layout and reminder times
/// are facts about the *person*. A new device that does not know them is a new
/// device that feels like someone else's.
///
/// [_accountKeys] is that line, written down. Anything not in it never leaves
/// the device, and a test asserts the device-only keys stay out.
///
/// ## Why the whole bag moves together
///
/// Preferences resolve wholesale on a single [PrefKeys.accountPrefsUpdatedAt]
/// timestamp, not per key. Merging key-by-key would let a device end up holding
/// half of one edit and half of another — a home layout from the phone with a
/// deity from the tablet — which is a state neither device ever chose and
/// neither user can explain. Losing the older of two edits is worse in theory
/// and much better in practice.
class AccountRepository implements Syncable {
  AccountRepository({
    required this._storage,
    required this._firebase,
    required this._connectivity,
  });

  final LocalStorageService _storage;
  final FirebaseService _firebase;
  final ConnectivityService _connectivity;

  /// The preference keys that follow the account.
  ///
  /// Reminder settings are stored as opaque JSON blobs and synced as such —
  /// this repository has no business knowing their shape, and the reminder
  /// notifiers re-read and re-arm the OS schedule after a pull.
  static const List<String> _accountKeys = <String>[
    PrefKeys.preferredLanguage,
    'favourite_deity',
    'home_hidden_sections',
    'home_section_order',
    'reminder_settings',
    'festival_reminder_settings',
  ];

  /// Keys that must never be uploaded. Not consulted at runtime — [_accountKeys]
  /// is the allowlist and is authoritative — but named here so the test that
  /// guards the split has something to assert against, and so the intent
  /// survives someone adding a key to the wrong list.
  static const List<String> deviceOnlyKeys = <String>[
    PrefKeys.themeMode,
    PrefKeys.fontScale,
    'show_transliteration',
    'keep_screen_awake',
    'search_terms',
    PrefKeys.recentlyViewed,
    PrefKeys.deviceId,
    PrefKeys.lastSyncedAt,
    PrefKeys.seedVersion,
    PrefKeys.onboardingComplete,
    PrefKeys.guestMode,
  ];

  static List<String> get accountKeys => List<String>.unmodifiable(_accountKeys);

  @override
  String get syncId => 'account';

  bool get _canSync => _firebase.isAvailable && _connectivity.isOnline;

  DocumentReference<Map<String, dynamic>>? _document(AppUser user) {
    if (user.isGuest || !_firebase.isAvailable) return null;
    return _firebase.firestore?.doc(FirestorePaths.user(user.uid));
  }

  // ---------------------------------------------------------------------
  // Local bookkeeping
  // ---------------------------------------------------------------------

  /// Call whenever an account-level preference changes. Marks the bag dirty and
  /// stamps it, so the next sync knows both that it must push and which edit is
  /// the newer one.
  Future<void> markPreferencesChanged() async {
    await _storage.setDateTime(PrefKeys.accountPrefsUpdatedAt, DateTime.now());
    await _storage.setBool(PrefKeys.accountPrefsPending, value: true);
  }

  DateTime? get preferencesUpdatedAt =>
      _storage.getDateTime(PrefKeys.accountPrefsUpdatedAt);

  @override
  int get pendingCount => _storage.getBool(PrefKeys.accountPrefsPending) ? 1 : 0;

  Map<String, String> _localPreferences() => <String, String>{
        for (final String key in _accountKeys)
          if (_storage.getString(key) case final String value) key: value,
      };

  // ---------------------------------------------------------------------
  // Profile
  // ---------------------------------------------------------------------

  /// Writes the identity half of the account document.
  ///
  /// Merged rather than set, so it can never clobber the preferences written
  /// beside it — the two halves are updated on different schedules and a plain
  /// set would race.
  Future<void> touchProfile(AppUser user) async {
    final DocumentReference<Map<String, dynamic>>? document = _document(user);
    if (document == null || !_canSync) return;

    try {
      await document.set(<String, dynamic>{
        'displayName': user.displayName,
        'email': user.email,
        'photoUrl': user.photoUrl,
        if (user.createdAt != null) 'createdAt': Timestamp.fromDate(user.createdAt!),
        'lastActiveAt': FieldValue.serverTimestamp(),
        'lastDeviceId': _storage.deviceId,
      }, SetOptions(merge: true));
    } on Object catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'Profile touch failed');
    }
  }

  // ---------------------------------------------------------------------
  // Sync
  // ---------------------------------------------------------------------

  @override
  Future<void> syncPending(AppUser user) async {
    if (pendingCount == 0) return;
    await _push(user);
  }

  Future<void> _push(AppUser user) async {
    final DocumentReference<Map<String, dynamic>>? document = _document(user);
    if (document == null || !_canSync) return;

    final DateTime stamp = preferencesUpdatedAt ?? DateTime.now();

    await document.set(<String, dynamic>{
      'preferences': _localPreferences(),
      'preferencesUpdatedAt': Timestamp.fromDate(stamp),
    }, SetOptions(merge: true));

    await _storage.setBool(PrefKeys.accountPrefsPending, value: false);
  }

  /// Two-way reconcile. Returns true when the local preferences changed, so the
  /// caller can rebuild the providers that read them.
  Future<bool> pullPreferences(AppUser user) async {
    final DocumentReference<Map<String, dynamic>>? document = _document(user);
    if (document == null || !_canSync) return false;

    final DocumentSnapshot<Map<String, dynamic>> snapshot = await document.get();
    final Map<String, dynamic>? data = snapshot.data();

    final Object? rawPreferences = data?['preferences'];
    if (rawPreferences is! Map<dynamic, dynamic>) return false;

    final DateTime? remoteStamp =
        (data?['preferencesUpdatedAt'] as Timestamp?)?.toDate();
    final DateTime? localStamp = preferencesUpdatedAt;

    // No remote stamp means preferences predate this field. Treat local as
    // newer rather than adopting an undateable blob over a known-current one.
    if (remoteStamp == null) return false;

    // Ties go to local: re-applying an identical bag would churn providers on
    // every sync for no gain.
    if (localStamp != null && !remoteStamp.isAfter(localStamp)) return false;

    bool changed = false;
    for (final String key in _accountKeys) {
      final Object? value = rawPreferences[key];

      if (value is String) {
        if (_storage.getString(key) != value) {
          await _storage.setString(key, value);
          changed = true;
        }
      } else if (value == null && _storage.getString(key) != null) {
        // Absent remotely means cleared, not "leave alone" — otherwise a
        // favourite deity removed on one device can never be removed on
        // another.
        await _storage.removeKey(key);
        changed = true;
      }
    }

    await _storage.setDateTime(PrefKeys.accountPrefsUpdatedAt, remoteStamp);
    await _storage.setBool(PrefKeys.accountPrefsPending, value: false);

    if (changed) Log.i('Account preferences adopted from cloud');
    return changed;
  }

  @override
  Future<void> syncAll(AppUser user) async {
    final DocumentReference<Map<String, dynamic>>? document = _document(user);
    if (document == null || !_canSync) return;

    try {
      await touchProfile(user);

      // Push first when this device has an unsent edit: otherwise a pull could
      // adopt an older remote bag and the local edit would be lost before it
      // was ever sent.
      if (pendingCount > 0) {
        await _push(user);
      } else {
        await pullPreferences(user);
      }
    } on Object catch (error, stack) {
      await _firebase.recordError(error, stack, reason: 'Account sync failed');
      rethrow;
    }
  }
}
