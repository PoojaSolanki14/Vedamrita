import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:hive_ce_flutter/hive_flutter.dart';

import '../constants/firestore_paths.dart';
import '../helpers/logger.dart';

/// Thin, typed wrapper over Hive.
///
/// Every box stores **JSON strings**, not registered `TypeAdapter`s. That is a
/// deliberate trade:
///
///   * No `build_runner` step, so the project builds with `flutter run` alone.
///   * Adding a field to a model can never corrupt an existing box — an old
///     record simply parses with the new field defaulted, exactly like the
///     Firestore path does. Binary adapters would need a schema migration.
///
/// The cost is a JSON encode/decode per record, which for a few thousand
/// shlokas is immaterial next to the frame budget.
class LocalStorageService {
  LocalStorageService._();

  static LocalStorageService? _instance;
  static LocalStorageService get instance =>
      _instance ??= LocalStorageService._();

  bool _initialised = false;
  final Map<String, Box<String>> _boxes = <String, Box<String>>{};

  /// Opens every box the app uses. Called once from bootstrap, before
  /// `runApp`, so no screen ever has to await storage.
  Future<void> init() async {
    if (_initialised) return;

    await Hive.initFlutter('vedamrita');

    for (final String name in HiveBoxes.all) {
      _boxes[name] = await Hive.openBox<String>(name);
    }

    await _ensureDeviceId();

    _initialised = true;
    Log.i('Hive ready — ${_boxes.length} boxes open');
  }

  /// This install's identity.
  ///
  /// Used to attribute each device's share of a day's reading, so that two
  /// devices used on the same day add up instead of overwriting each other.
  /// Generated locally, never derived from hardware identifiers, and written
  /// only to the user's own account document.
  ///
  /// Regenerating it — on reinstall, or on restoring to a new phone — costs
  /// nothing but a new attribution bucket. It cannot lose or double any
  /// already-recorded reading, because every bucket is only ever written by the
  /// device that owns it.
  String get deviceId => getString(PrefKeys.deviceId) ?? _fallbackDeviceId;

  static const String _fallbackDeviceId = 'unknown-device';

  Future<void> _ensureDeviceId() async {
    if (getString(PrefKeys.deviceId) != null) return;

    final Random random = Random.secure();
    final String id = List<String>.generate(
      16,
      (int _) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();

    await setString(PrefKeys.deviceId, id);
  }

  Box<String> _box(String name) {
    final Box<String>? box = _boxes[name];
    if (box == null) {
      throw StateError(
        'Hive box "$name" was not opened. Did LocalStorageService.init() run?',
      );
    }
    return box;
  }

  // ---------------------------------------------------------------------
  // Object records
  // ---------------------------------------------------------------------

  /// Writes a single JSON-serialisable record.
  Future<void> put(String boxName, String key, Map<String, dynamic> value) =>
      _box(boxName).put(key, jsonEncode(value));

  /// Writes many records in one transaction — far cheaper than N puts when
  /// syncing a whole category down from Firestore.
  Future<void> putAll(String boxName, Map<String, Map<String, dynamic>> entries) {
    final Map<String, String> encoded = <String, String>{
      for (final MapEntry<String, Map<String, dynamic>> e in entries.entries)
        e.key: jsonEncode(e.value),
    };
    return _box(boxName).putAll(encoded);
  }

  /// Reads one record, or null when absent or unparseable.
  Map<String, dynamic>? get(String boxName, String key) {
    final String? raw = _box(boxName).get(key);
    if (raw == null) return null;
    return _decode(raw, boxName, key);
  }

  /// Reads every record in a box, skipping any that fail to parse.
  List<Map<String, dynamic>> getAll(String boxName) {
    final Box<String> box = _box(boxName);
    final List<Map<String, dynamic>> results = <Map<String, dynamic>>[];

    for (final dynamic key in box.keys) {
      final String? raw = box.get(key);
      if (raw == null) continue;
      final Map<String, dynamic>? decoded = _decode(raw, boxName, '$key');
      if (decoded != null) results.add(decoded);
    }
    return results;
  }

  Map<String, dynamic>? _decode(String raw, String boxName, String key) {
    try {
      return (jsonDecode(raw) as Map<dynamic, dynamic>).cast<String, dynamic>();
    } on Object catch (error) {
      // A record we cannot read is worse than no record: drop it so the box
      // self-heals on the next sync rather than failing forever.
      Log.w('Corrupt record $boxName/$key — dropping ($error)');
      unawaited(_box(boxName).delete(key));
      return null;
    }
  }

  Future<void> delete(String boxName, String key) => _box(boxName).delete(key);

  Future<void> deleteAll(String boxName, Iterable<String> keys) =>
      _box(boxName).deleteAll(keys);

  Future<void> clearBox(String boxName) => _box(boxName).clear();

  bool contains(String boxName, String key) => _box(boxName).containsKey(key);

  int count(String boxName) => _box(boxName).length;

  List<String> keys(String boxName) =>
      _box(boxName).keys.map((dynamic k) => '$k').toList(growable: false);

  /// Emits whenever the box changes — used to keep favourites and history
  /// providers live without manual invalidation.
  Stream<BoxEvent> watch(String boxName) => _box(boxName).watch();

  // ---------------------------------------------------------------------
  // Scalar preferences
  //
  // Stored in the same string box, so preferences survive the same
  // initialisation path as everything else.
  // ---------------------------------------------------------------------

  String? getString(String key) => _box(HiveBoxes.preferences).get(key);

  Future<void> setString(String key, String value) =>
      _box(HiveBoxes.preferences).put(key, value);

  bool getBool(String key, {bool defaultValue = false}) {
    final String? raw = getString(key);
    return raw == null ? defaultValue : raw == 'true';
  }

  Future<void> setBool(String key, {required bool value}) =>
      setString(key, '$value');

  int getInt(String key, {int defaultValue = 0}) {
    final String? raw = getString(key);
    return raw == null ? defaultValue : (int.tryParse(raw) ?? defaultValue);
  }

  Future<void> setInt(String key, int value) => setString(key, '$value');

  DateTime? getDateTime(String key) {
    final String? raw = getString(key);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> setDateTime(String key, DateTime value) =>
      setString(key, value.toIso8601String());

  /// Reads a JSON-encoded list of strings (recently viewed, search history).
  List<String> getStringList(String key) {
    final String? raw = getString(key);
    if (raw == null) return const <String>[];
    try {
      return (jsonDecode(raw) as List<dynamic>).cast<String>();
    } on Object {
      return const <String>[];
    }
  }

  Future<void> setStringList(String key, List<String> value) =>
      setString(key, jsonEncode(value));

  Future<void> removeKey(String key) => _box(HiveBoxes.preferences).delete(key);

  /// Wipes user-scoped data on sign-out. Cached scripture is intentionally
  /// kept — it is not personal, and re-downloading it would be wasteful.
  Future<void> clearUserData() async {
    await _box(HiveBoxes.favorites).clear();
    await _box(HiveBoxes.history).clear();
    await _box(HiveBoxes.searchHistory).clear();
    await removeKey(PrefKeys.lastReadContentId);
    await removeKey(PrefKeys.recentlyViewed);
    await removeKey(PrefKeys.totalReadingSeconds);
    Log.i('Cleared user-scoped local data');
  }
}
