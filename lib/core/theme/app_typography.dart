import 'package:flutter/material.dart';

import 'app_colors.dart';

/// The bundled font families, by the role they play rather than by their name.
///
/// These strings must match the `family:` entries in `pubspec.yaml` exactly. A
/// typo does not throw — Flutter falls back to the platform default — and for
/// the three Indic families that means a page of missing or wrongly-shaped
/// glyphs rather than a slightly different look. A test asserts the two lists
/// agree.
///
/// The fonts are bundled rather than fetched at runtime. `google_fonts` was
/// dropped for this: disabling its network fetching is a flag, and a flag is
/// something that can be flipped back by someone who does not know that a first
/// launch in airplane mode is a case this app has to handle.
abstract final class AppFonts {
  static const String display = 'CormorantGaramond';
  static const String ui = 'PlusJakartaSans';
  static const String sanskrit = 'NotoSerifDevanagari';
  static const String hindi = 'NotoSansDevanagari';
  static const String gujarati = 'NotoSansGujarati';

  /// Every family the app declares, for the test that checks pubspec matches.
  static const List<String> all = <String>[
    display,
    ui,
    sanskrit,
    hindi,
    gujarati,
  ];
}

/// The reader's chosen text size.
///
/// Persisted in settings and applied *only* to scripture text (Sanskrit, Hindi,
/// Gujarati). Chrome — buttons, tabs, labels — deliberately does not scale, so
/// enlarging the text never breaks the layout.
enum AppFontScale {
  small('Small', 0.88),
  medium('Medium', 1.0),
  large('Large', 1.16),
  extraLarge('Extra Large', 1.32);

  const AppFontScale(this.label, this.factor);

  final String label;
  final double factor;

  static AppFontScale fromName(String? name) => AppFontScale.values.firstWhere(
        (AppFontScale e) => e.name == name,
        orElse: () => AppFontScale.medium,
      );
}

/// Typography system for Vedamrita.
///
/// Four type families, each with a distinct job:
///
/// | Family                | Role                                            |
/// |-----------------------|-------------------------------------------------|
/// | Cormorant Garamond    | Brand / display headings — sacred, editorial     |
/// | Plus Jakarta Sans     | All UI chrome — buttons, labels, tabs, body      |
/// | Noto Serif Devanagari | Original Sanskrit — largest, highest gravitas    |
/// | Noto Sans Devanagari  | Hindi meaning — modern, highly legible           |
/// | Noto Sans Gujarati    | Gujarati meaning — matched optical size to Hindi |
abstract final class AppTypography {
  // ---------------------------------------------------------------------
  // Family accessors
  // ---------------------------------------------------------------------

  /// Display / brand serif.
  static TextStyle display({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) =>
      const TextStyle(fontFamily: AppFonts.display).copyWith(
        fontSize: fontSize,
        fontWeight: fontWeight ?? FontWeight.w600,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );

  /// UI sans used for every non-scripture string.
  static TextStyle ui({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) =>
      const TextStyle(fontFamily: AppFonts.ui).copyWith(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );

  /// Original Sanskrit verse. Serif, generous line height, never cramped.
  static TextStyle sanskrit({
    required double scale,
    Color? color,
    double baseSize = 24,
  }) =>
      const TextStyle(fontFamily: AppFonts.sanskrit).copyWith(
        fontSize: baseSize * scale,
        fontWeight: FontWeight.w500,
        color: color,
        // Devanagari carries matras above and below the baseline; anything
        // below ~1.75 causes the shirorekha of one line to collide with the
        // descenders of the line above.
        height: 1.95,
        letterSpacing: 0.2,
      );

  /// Hindi meaning.
  static TextStyle hindi({
    required double scale,
    Color? color,
    double baseSize = 17,
  }) =>
      const TextStyle(fontFamily: AppFonts.hindi).copyWith(
        fontSize: baseSize * scale,
        fontWeight: FontWeight.w400,
        color: color,
        height: 1.85,
      );

  /// Gujarati meaning. Gujarati glyphs run optically smaller than Devanagari at
  /// the same point size, so it gets a small size bump to match visually.
  static TextStyle gujarati({
    required double scale,
    Color? color,
    double baseSize = 17.5,
  }) =>
      const TextStyle(fontFamily: AppFonts.gujarati).copyWith(
        fontSize: baseSize * scale,
        fontWeight: FontWeight.w400,
        color: color,
        height: 1.8,
      );

  /// Transliteration / IAST romanisation shown under the Sanskrit.
  static TextStyle transliteration({
    required double scale,
    Color? color,
    double baseSize = 15,
  }) =>
      const TextStyle(fontFamily: AppFonts.ui).copyWith(
        fontSize: baseSize * scale,
        fontWeight: FontWeight.w400,
        fontStyle: FontStyle.italic,
        color: color,
        height: 1.7,
      );

  // ---------------------------------------------------------------------
  // Material TextTheme
  // ---------------------------------------------------------------------

  /// Builds the [TextTheme] consumed by Material widgets.
  ///
  /// Display sizes use the serif; everything from `titleLarge` down uses the
  /// UI sans, because that is what real interface text is made of.
  static TextTheme textTheme(Brightness brightness) {
    final Color primary = brightness == Brightness.light
        ? AppColors.lightTextPrimary
        : AppColors.darkTextPrimary;
    final Color secondary = brightness == Brightness.light
        ? AppColors.lightTextSecondary
        : AppColors.darkTextSecondary;

    return TextTheme(
      displayLarge: display(fontSize: 46, fontWeight: FontWeight.w700, color: primary, height: 1.1),
      displayMedium: display(fontSize: 38, fontWeight: FontWeight.w700, color: primary, height: 1.12),
      displaySmall: display(fontSize: 31, fontWeight: FontWeight.w600, color: primary, height: 1.15),

      headlineLarge: display(fontSize: 28, fontWeight: FontWeight.w600, color: primary, height: 1.2),
      headlineMedium: display(fontSize: 24, fontWeight: FontWeight.w600, color: primary, height: 1.25),
      headlineSmall: ui(fontSize: 20, fontWeight: FontWeight.w700, color: primary, height: 1.3),

      titleLarge: ui(fontSize: 18, fontWeight: FontWeight.w700, color: primary, height: 1.35),
      titleMedium: ui(fontSize: 16, fontWeight: FontWeight.w600, color: primary, height: 1.4),
      titleSmall: ui(fontSize: 14, fontWeight: FontWeight.w600, color: primary, height: 1.4),

      bodyLarge: ui(fontSize: 16, fontWeight: FontWeight.w400, color: primary, height: 1.55),
      bodyMedium: ui(fontSize: 14, fontWeight: FontWeight.w400, color: secondary, height: 1.55),
      bodySmall: ui(fontSize: 12.5, fontWeight: FontWeight.w400, color: secondary, height: 1.5),

      labelLarge: ui(fontSize: 15, fontWeight: FontWeight.w600, color: primary, letterSpacing: 0.1),
      labelMedium: ui(fontSize: 13, fontWeight: FontWeight.w600, color: secondary, letterSpacing: 0.2),
      labelSmall: ui(fontSize: 11.5, fontWeight: FontWeight.w600, color: secondary, letterSpacing: 0.4),
    );
  }
}
