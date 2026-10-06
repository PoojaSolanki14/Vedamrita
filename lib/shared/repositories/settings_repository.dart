import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/firestore_paths.dart';
import '../../core/services/local_storage_service.dart';
import '../../core/theme/app_typography.dart';
import '../../core/l10n/app_strings.dart';
import '../models/app_settings.dart';

/// Persists user preferences.
///
/// Settings stay device-local even when signed in. Theme and font size are
/// properties of *this screen in this room* — someone reading on a phone at
/// night and a tablet at their desk wants different answers, and syncing them
/// would be a misfeature dressed as a feature.
class SettingsRepository {
  SettingsRepository({required this._storage});

  final LocalStorageService _storage;

  static const String _favouriteDeityKey = 'favourite_deity';
  static const String _hiddenSectionsKey = 'home_hidden_sections';
  static const String _sectionOrderKey = 'home_section_order';

  // Device-only, like theme and font size. A test asserts these stay off
  // AccountRepository.accountKeys: a voice name identifies a pack installed on
  // this handset, and syncing it to a device without that pack selects nothing.
  static const String _speechRateKey = 'speech_rate';
  static const String _speechVoiceKey = 'speech_voice';

  /// Account-level: which language someone reads is a fact about the person.
  static const String interfaceLanguageKey = 'interface_language';

  AppSettings load() => AppSettings(
        themeMode: switch (_storage.getString(PrefKeys.themeMode)) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        fontScale: AppFontScale.fromName(_storage.getString(PrefKeys.fontScale)),
        preferredLanguage: AppLanguage.fromId(_storage.getString(PrefKeys.preferredLanguage)),
        showTransliteration: _storage.getBool('show_transliteration', defaultValue: true),
        keepScreenAwake: _storage.getBool('keep_screen_awake', defaultValue: true),
        favouriteDeityId: _storage.getString(_favouriteDeityKey),
        hiddenHomeSections: _parseSections(_storage.getStringList(_hiddenSectionsKey)).toSet(),
        homeSectionOrder: _parseSections(_storage.getStringList(_sectionOrderKey)),
        speechRate: _readSpeechRate(),
        speechVoice: _storage.getString(_speechVoiceKey),
        interfaceLanguage: UiLanguage.fromId(_storage.getString(interfaceLanguageKey)),
      );

  /// Stored as a string because the preferences box is string-keyed. A value
  /// outside the usable band is dropped rather than clamped — it can only come
  /// from a corrupt write, and the default is a better guess than the edge.
  double _readSpeechRate() {
    final double? stored = double.tryParse(_storage.getString(_speechRateKey) ?? '');
    if (stored == null || stored < 0.2 || stored > 0.9) return 0.42;
    return stored;
  }

  /// Resolves stored section names, dropping any this build does not know —
  /// a downgrade must not crash on a newer version's section.
  List<HomeSection> _parseSections(List<String> names) {
    final List<HomeSection> parsed = <HomeSection>[];
    for (final String name in names) {
      final HomeSection? section = HomeSection.fromName(name);
      if (section != null) parsed.add(section);
    }
    return parsed;
  }

  Future<void> save(AppSettings settings) async {
    await _storage.setString(PrefKeys.themeMode, settings.themeMode.name);
    await _storage.setString(PrefKeys.fontScale, settings.fontScale.name);
    await _storage.setString(PrefKeys.preferredLanguage, settings.preferredLanguage.id);
    await _storage.setBool('show_transliteration', value: settings.showTransliteration);
    await _storage.setBool('keep_screen_awake', value: settings.keepScreenAwake);
    await _storage.setString(_speechRateKey, '${settings.speechRate}');

    final UiLanguage? ui = settings.interfaceLanguage;
    if (ui == null) {
      await _storage.removeKey(interfaceLanguageKey);
    } else {
      await _storage.setString(interfaceLanguageKey, ui.id);
    }

    final String? voice = settings.speechVoice;
    if (voice == null) {
      await _storage.removeKey(_speechVoiceKey);
    } else {
      await _storage.setString(_speechVoiceKey, voice);
    }

    final String? deity = settings.favouriteDeityId;
    if (deity == null) {
      await _storage.removeKey(_favouriteDeityKey);
    } else {
      await _storage.setString(_favouriteDeityKey, deity);
    }

    await _storage.setStringList(
      _hiddenSectionsKey,
      settings.hiddenHomeSections.map((HomeSection s) => s.name).toList(growable: false),
    );
    await _storage.setStringList(
      _sectionOrderKey,
      settings.homeSectionOrder.map((HomeSection s) => s.name).toList(growable: false),
    );
  }

  // ---------------------------------------------------------------------
  // Onboarding
  // ---------------------------------------------------------------------

  bool get hasCompletedOnboarding => _storage.getBool(PrefKeys.onboardingComplete);

  Future<void> completeOnboarding() =>
      _storage.setBool(PrefKeys.onboardingComplete, value: true);

  /// Records the very first launch, so the profile can show "member since".
  Future<void> markFirstLaunch() async {
    if (_storage.getDateTime(PrefKeys.firstLaunchAt) != null) return;
    await _storage.setDateTime(PrefKeys.firstLaunchAt, DateTime.now());
  }

  DateTime? get firstLaunchAt => _storage.getDateTime(PrefKeys.firstLaunchAt);

  // ---------------------------------------------------------------------
  // Search history
  // ---------------------------------------------------------------------

  List<String> get searchHistory => _storage.getStringList('search_terms');

  /// Records a term, moving an existing entry to the front rather than
  /// duplicating it, and capping the list.
  Future<void> addSearchTerm(String term) async {
    final String trimmed = term.trim();
    if (trimmed.isEmpty) return;

    final List<String> history = <String>[
      trimmed,
      ...searchHistory.where((String t) => t.toLowerCase() != trimmed.toLowerCase()),
    ];

    await _storage.setStringList(
      'search_terms',
      history.length <= AppConstants.searchHistoryLimit
          ? history
          : history.sublist(0, AppConstants.searchHistoryLimit),
    );
  }

  Future<void> removeSearchTerm(String term) => _storage.setStringList(
        'search_terms',
        searchHistory.where((String t) => t != term).toList(),
      );

  Future<void> clearSearchHistory() => _storage.setStringList('search_terms', const <String>[]);
}
