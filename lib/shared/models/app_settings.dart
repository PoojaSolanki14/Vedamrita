import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_typography.dart';

/// All user-adjustable presentation settings, as one immutable value.
///
/// Modelled as a single object rather than several loose providers so that the
/// whole settings state can be persisted, restored and compared atomically —
/// and so a widget that depends on two settings rebuilds once, not twice.
/// A toggleable section of the Home screen.
///
/// Home is now a fixed composition — see [HomeSection.layout] for the sections
/// it renders. The rest are kept only so settings saved by older versions
/// still parse; nothing reads them.
enum HomeSection {
  todaysShloka('Today\'s Shloka', 'The verse of the day'),
  festivals('Festivals', 'What is being observed now and soon'),
  continueReading('Continue Reading', 'Pick up where you left off'),
  quickActions('Quick Actions', 'Surprise me, favourites, search'),
  favouriteDeity('Your Deity', 'Shortcut to your chosen category'),
  categories('Explore', 'Browse by deity and scripture'),
  collections('Collections', 'Curated sets by occasion'),
  recentlyViewed('Recently Viewed', 'What you opened lately'),
  frequentlyRead('Your Verses', 'What you reopen most, or the most read'),
  popular('Most Loved', 'The verses people return to'),
  dailyQuote('Thought For Today', 'A short verse to sit with');

  const HomeSection(this.label, this.description);

  /// The sections Home actually renders, in the order it renders them, and so
  /// the ones Personalise offers a switch for.
  static const List<HomeSection> layout = <HomeSection>[
    todaysShloka,
    festivals,
    continueReading,
    categories,
    frequentlyRead,
    collections,
    dailyQuote,
  ];

  final String label;
  final String description;

  static HomeSection? fromName(String name) {
    for (final HomeSection section in HomeSection.values) {
      if (section.name == name) return section;
    }
    return null;
  }
}

@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.fontScale = AppFontScale.medium,
    this.preferredLanguage = AppLanguage.hindi,
    this.showTransliteration = true,
    this.keepScreenAwake = true,
    this.favouriteDeityId,
    this.hiddenHomeSections = const <HomeSection>{},
    this.homeSectionOrder = const <HomeSection>[],
    this.speechRate = 0.42,
    this.speechVoice,
    this.interfaceLanguage,
  });

  /// What language the buttons and menus are in.
  ///
  /// Null means "not chosen yet", and resolves to whichever meaning language
  /// the reader picked — so a fresh install is already in a language they can
  /// use rather than in English. Once they choose here, it is theirs: changing
  /// the meaning language afterwards no longer moves the interface.
  ///
  /// Account-level rather than device-only. Which language someone reads is a
  /// fact about the person, not about the handset in their hand — unlike theme
  /// or text size, which legitimately differ between a phone at night and a
  /// tablet at a desk.
  final UiLanguage? interfaceLanguage;

  /// How fast a verse is read aloud.
  ///
  /// Device-only, like theme and font size: the right pace depends on how well
  /// *this* listener reads the script, and on whether they are following along
  /// or listening across a room. The platform default (0.5 on Android) is a
  /// conversational pace and much too fast for scripture, so this starts lower.
  final double speechRate;

  /// The engine voice chosen in Settings, or null to let the app pick.
  ///
  /// Device-only of necessity as much as by design: voice names identify packs
  /// installed on *this* handset, and syncing one to a tablet that does not
  /// have it would silently select nothing.
  final String? speechVoice;

  final ThemeMode themeMode;
  final AppFontScale fontScale;

  /// Which meaning is expanded first on the reader screen. The Sanskrit is
  /// always shown; this chooses between the Hindi and Gujarati explanations.
  final AppLanguage preferredLanguage;

  final bool showTransliteration;

  /// Prevents the screen dimming mid-recitation.
  final bool keepScreenAwake;

  /// The reader's chosen deity, pinned to the top of Home. Null means "no
  /// preference", which is a legitimate and common answer — many people read
  /// across the whole tradition rather than to one form.
  final String? favouriteDeityId;

  /// Sections the user has switched off.
  final Set<HomeSection> hiddenHomeSections;

  /// The account-level half of these settings, as a comparable value.
  ///
  /// Theme and font size are deliberately absent: they are properties of *this
  /// screen in this room*, stay on the device, and must not mark the account
  /// preferences dirty. Everything here is a fact about the person, and a
  /// change to any of it is worth a sync.
  ///
  /// A test asserts that changing a device-only field leaves this untouched —
  /// otherwise the split is one careless `copyWith` away from leaking.
  String get accountFingerprint => <String>[
        preferredLanguage.id,
        interfaceLanguage?.id ?? '',
        favouriteDeityId ?? '',
        (hiddenHomeSections.map((HomeSection s) => s.name).toList()..sort()).join(','),
        homeSectionOrder.map((HomeSection s) => s.name).join(','),
      ].join('|');

  /// Custom section order. Empty means "use the declaration order".
  ///
  /// Stored as a partial list on purpose: a section added in a future app
  /// version is absent from a saved order, and [homeSections] appends unknown
  /// sections at the end rather than dropping them. Storing a full list would
  /// make new sections invisible to every existing install.
  final List<HomeSection> homeSectionOrder;

  /// The visible sections, in the order they should render.
  List<HomeSection> get homeSections {
    final List<HomeSection> ordered = <HomeSection>[
      ...homeSectionOrder.where(HomeSection.values.contains),
      ...HomeSection.values.where((HomeSection s) => !homeSectionOrder.contains(s)),
    ];
    return ordered
        .where((HomeSection s) => !hiddenHomeSections.contains(s))
        .toList(growable: false);
  }

  bool isSectionVisible(HomeSection section) => !hiddenHomeSections.contains(section);

  AppSettings copyWith({
    ThemeMode? themeMode,
    AppFontScale? fontScale,
    AppLanguage? preferredLanguage,
    bool? showTransliteration,
    bool? keepScreenAwake,
    String? favouriteDeityId,
    bool clearFavouriteDeity = false,
    Set<HomeSection>? hiddenHomeSections,
    List<HomeSection>? homeSectionOrder,
    double? speechRate,
    String? speechVoice,
    bool clearSpeechVoice = false,
    UiLanguage? interfaceLanguage,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        fontScale: fontScale ?? this.fontScale,
        preferredLanguage: preferredLanguage ?? this.preferredLanguage,
        showTransliteration: showTransliteration ?? this.showTransliteration,
        keepScreenAwake: keepScreenAwake ?? this.keepScreenAwake,
        favouriteDeityId:
            clearFavouriteDeity ? null : (favouriteDeityId ?? this.favouriteDeityId),
        hiddenHomeSections: hiddenHomeSections ?? this.hiddenHomeSections,
        homeSectionOrder: homeSectionOrder ?? this.homeSectionOrder,
        speechRate: speechRate ?? this.speechRate,
        speechVoice: clearSpeechVoice ? null : (speechVoice ?? this.speechVoice),
        interfaceLanguage: interfaceLanguage ?? this.interfaceLanguage,
      );

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        themeMode: switch (json['themeMode'] as String?) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        fontScale: AppFontScale.fromName(json['fontScale'] as String?),
        preferredLanguage: AppLanguage.fromId(json['preferredLanguage'] as String?),
        showTransliteration: json['showTransliteration'] as bool? ?? true,
        keepScreenAwake: json['keepScreenAwake'] as bool? ?? true,
        favouriteDeityId: json['favouriteDeityId'] as String?,
        hiddenHomeSections: _parseSections(json['hiddenHomeSections']).toSet(),
        homeSectionOrder: _parseSections(json['homeSectionOrder']),
        speechRate: (json['speechRate'] as num?)?.toDouble() ?? 0.42,
        speechVoice: json['speechVoice'] as String?,
        interfaceLanguage: UiLanguage.fromId(json['interfaceLanguage'] as String?),
      );

  /// Parses a list of section names, silently dropping any this build does not
  /// recognise — a downgrade must not crash on a newer version's section.
  static List<HomeSection> _parseSections(Object? raw) {
    if (raw is! List<dynamic>) return const <HomeSection>[];

    final List<HomeSection> parsed = <HomeSection>[];
    for (final dynamic value in raw) {
      if (value is! String) continue;
      final HomeSection? section = HomeSection.fromName(value);
      if (section != null) parsed.add(section);
    }
    return parsed;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'themeMode': themeMode.name,
        'fontScale': fontScale.name,
        'preferredLanguage': preferredLanguage.id,
        'showTransliteration': showTransliteration,
        'keepScreenAwake': keepScreenAwake,
        'favouriteDeityId': favouriteDeityId,
        'hiddenHomeSections':
            hiddenHomeSections.map((HomeSection s) => s.name).toList(growable: false),
        'homeSectionOrder':
            homeSectionOrder.map((HomeSection s) => s.name).toList(growable: false),
        'speechRate': speechRate,
        'speechVoice': speechVoice,
        'interfaceLanguage': interfaceLanguage?.id,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettings &&
          other.themeMode == themeMode &&
          other.fontScale == fontScale &&
          other.preferredLanguage == preferredLanguage &&
          other.showTransliteration == showTransliteration &&
          other.keepScreenAwake == keepScreenAwake &&
          other.favouriteDeityId == favouriteDeityId &&
          setEquals(other.hiddenHomeSections, hiddenHomeSections) &&
          listEquals(other.homeSectionOrder, homeSectionOrder) &&
          other.speechRate == speechRate &&
          other.speechVoice == speechVoice &&
          other.interfaceLanguage == interfaceLanguage;

  @override
  int get hashCode => Object.hash(
        themeMode,
        fontScale,
        preferredLanguage,
        showTransliteration,
        keepScreenAwake,
        favouriteDeityId,
        Object.hashAllUnordered(hiddenHomeSections),
        Object.hashAll(homeSectionOrder),
        speechRate,
        speechVoice,
        interfaceLanguage,
      );
}
