import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/firebase_service.dart';
import '../../core/theme/app_typography.dart';
import '../models/app_settings.dart';
import '../repositories/settings_repository.dart';
import 'core_providers.dart';
import 'speech_providers.dart';
import 'sync_providers.dart';

/// Owns [AppSettings] and writes every change straight through to storage.
///
/// Loading is synchronous in [build] because Hive is already open by the time
/// the first widget builds — bootstrap guarantees it. That means no
/// `AsyncValue` wrapper, no loading flicker, and no chance of the app painting
/// one frame in the wrong theme.
class SettingsNotifier extends Notifier<AppSettings> {
  SettingsRepository get _repository => ref.read(settingsRepositoryProvider);
  FirebaseService get _firebase => ref.read(firebaseServiceProvider);

  @override
  AppSettings build() => _repository.load();

  Future<void> _update(AppSettings next) async {
    if (next == state) return;

    final bool accountChanged = next.accountFingerprint != state.accountFingerprint;

    state = next;
    await _repository.save(next);

    // Only account-level edits queue a sync. Switching to dark mode must not
    // reach the server, let alone change it on someone's other device.
    if (accountChanged) {
      await ref.read(accountRepositoryProvider).markPreferencesChanged();
      ref.read(syncControllerProvider.notifier).refreshPending();
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _update(state.copyWith(themeMode: mode));
    await _firebase.logEvent(
      AnalyticsEvents.changeTheme,
      parameters: <String, Object>{'mode': mode.name},
    );
  }

  /// Sets how fast a verse is read aloud, and applies it to the live engine.
  ///
  /// Applied immediately rather than on the next utterance, so dragging the
  /// slider while a sample is playing does what dragging a slider should.
  /// Sets the interface language explicitly.
  ///
  /// From here on the interface stops following the meaning setting: someone
  /// who wants Gujarati buttons with Hindi meanings is expressing a real
  /// preference, not a mistake to be corrected on their next edit.
  Future<void> setInterfaceLanguage(UiLanguage language) =>
      _update(state.copyWith(interfaceLanguage: language));

  Future<void> setSpeechRate(double rate) async {
    await _update(state.copyWith(speechRate: rate));
    await ref.read(speechServiceProvider).setRate(rate);
  }

  Future<void> setSpeechVoice(String? voice) async {
    await _update(
      voice == null
          ? state.copyWith(clearSpeechVoice: true)
          : state.copyWith(speechVoice: voice),
    );
    await ref.read(speechServiceProvider).setPreferredVoice(voice);
  }

  Future<void> setFontScale(AppFontScale scale) async {
    await _update(state.copyWith(fontScale: scale));
    await _firebase.logEvent(
      AnalyticsEvents.changeFontSize,
      parameters: <String, Object>{'scale': scale.name},
    );
  }

  Future<void> setPreferredLanguage(AppLanguage language) =>
      _update(state.copyWith(preferredLanguage: language));

  Future<void> setShowTransliteration({required bool value}) =>
      _update(state.copyWith(showTransliteration: value));

  Future<void> setKeepScreenAwake({required bool value}) =>
      _update(state.copyWith(keepScreenAwake: value));

  /// Cycles system → light → dark → system. Backs the quick toggle in the app
  /// bar, where a full picker would be overkill.
  Future<void> cycleThemeMode() => setThemeMode(
        switch (state.themeMode) {
          ThemeMode.system => ThemeMode.light,
          ThemeMode.light => ThemeMode.dark,
          ThemeMode.dark => ThemeMode.system,
        },
      );

  // ---------------------------------------------------------------------
  // Personalisation
  // ---------------------------------------------------------------------

  /// Pins a category to the top of Home. Pass null to clear — "no preference"
  /// is a legitimate answer, not an unset state to nag about.
  Future<void> setFavouriteDeity(String? categoryId) => _update(
        categoryId == null
            ? state.copyWith(clearFavouriteDeity: true)
            : state.copyWith(favouriteDeityId: categoryId),
      );

  Future<void> setSectionVisible(HomeSection section, {required bool visible}) {
    final Set<HomeSection> hidden = <HomeSection>{...state.hiddenHomeSections};
    if (visible) {
      hidden.remove(section);
    } else {
      hidden.add(section);
    }
    return _update(state.copyWith(hiddenHomeSections: hidden));
  }

  /// Moves a section one place up or down in the Home order.
  ///
  /// Operates on the *full* section list rather than the visible one, so
  /// reordering while something is hidden does not silently drop it from the
  /// saved order.
  Future<void> moveSection(HomeSection section, {required bool up}) {
    final List<HomeSection> order = <HomeSection>[
      ...state.homeSectionOrder.where(HomeSection.values.contains),
      ...HomeSection.values.where((HomeSection s) => !state.homeSectionOrder.contains(s)),
    ];

    final int index = order.indexOf(section);
    final int target = up ? index - 1 : index + 1;
    if (index == -1 || target < 0 || target >= order.length) {
      return Future<void>.value();
    }

    order
      ..removeAt(index)
      ..insert(target, section);

    return _update(state.copyWith(homeSectionOrder: order));
  }

  /// Restores the default Home layout.
  Future<void> resetHomeLayout() => _update(
        state.copyWith(
          hiddenHomeSections: const <HomeSection>{},
          homeSectionOrder: const <HomeSection>[],
        ),
      );
}

final NotifierProvider<SettingsNotifier, AppSettings> settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

/// Narrow selectors.
///
/// Watching these instead of the whole [AppSettings] means a font-size change
/// does not rebuild widgets that only care about the theme, and vice versa.
final Provider<ThemeMode> themeModeProvider = Provider<ThemeMode>(
  (Ref ref) => ref.watch(settingsProvider.select((AppSettings s) => s.themeMode)),
);

final Provider<double> fontScaleProvider = Provider<double>(
  (Ref ref) => ref.watch(settingsProvider.select((AppSettings s) => s.fontScale.factor)),
);

final Provider<AppLanguage> preferredLanguageProvider = Provider<AppLanguage>(
  (Ref ref) => ref.watch(settingsProvider.select((AppSettings s) => s.preferredLanguage)),
);

final Provider<String?> favouriteDeityIdProvider = Provider<String?>(
  (Ref ref) => ref.watch(settingsProvider.select((AppSettings s) => s.favouriteDeityId)),
);

/// The visible Home sections, in the reader's chosen order.
final Provider<List<HomeSection>> homeSectionsProvider = Provider<List<HomeSection>>(
  (Ref ref) => ref.watch(settingsProvider.select((AppSettings s) => s.homeSections)),
);

/// The language the interface is currently in.
///
/// An explicit choice when one has been made, and otherwise derived from the
/// meaning language — so a fresh install is already readable without anyone
/// having visited Settings, and someone who does visit gets to disagree.
final Provider<UiLanguage> uiLanguageProvider = Provider<UiLanguage>((Ref ref) {
  final AppSettings settings = ref.watch(settingsProvider);
  return settings.interfaceLanguage ?? UiLanguage.from(settings.preferredLanguage);
});

final Provider<Strings> stringsProvider = Provider<Strings>(
  (Ref ref) => Strings.of(ref.watch(uiLanguageProvider)),
);

/// How much to scale the *interface*, as opposed to scripture.
///
/// Damped against [AppFontScale.factor] rather than equal to it. Scripture at
/// 1.35 is a deliberate reading choice; navigation labels at 1.35 wrap onto two
/// lines and push the bar into the content. Half the reader's chosen increase
/// is enough to help without breaking the frame — and it still moves, which is
/// what someone who turned the setting up is asking for.
final Provider<double> chromeScaleProvider = Provider<double>((Ref ref) {
  final double reading =
      ref.watch(settingsProvider.select((AppSettings s) => s.fontScale.factor));
  return 1 + (reading - 1) * 0.5;
});
