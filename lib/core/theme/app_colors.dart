import 'package:flutter/material.dart';

/// Central colour vocabulary for Vedamrita.
///
/// Every colour used anywhere in the app must come from here so that the
/// palette stays consistent and a rebrand touches exactly one file.
///
/// The brand palette is derived from traditional Hindu iconography:
///   * Saffron  (#FF9933) — the colour of renunciation and the Indian flag.
///   * Gold     (#D4AF37) — temple brass, sacred ornamentation.
///   * Ivory    (#FFF8E7) — sandal paste / palm-leaf manuscript.
///
/// A two-ink "printed panchang" palette was tried here and reverted: cream and
/// vermilion with hairline rules read as austere and document-like, which was
/// the opposite of the intent. The layout helpers it introduced — [rule] and
/// [accent] — are kept, because the masthead and section headers that use them
/// were kept.
abstract final class AppColors {
  // ---------------------------------------------------------------------
  // The two inks
  // ---------------------------------------------------------------------

  /// The second ink. Vermilion, as close to a traditional sindoor red as a
  /// screen will hold without vibrating against cream.
  ///
  /// Named `saffron` because fifty call sites say so and renaming them buys
  /// nothing; what matters is that the value is now a printing red used
  /// sparingly, not an orange used everywhere.
  static const Color saffron = Color(0xFFFF9933);

  /// Pressed and emphasis state — a heavier impression of the same ink.
  static const Color saffronDeep = Color(0xFFE87A1E);

  /// Where the red is laid thin: rules, tints, disabled emphasis.
  static const Color saffronSoft = Color(0xFFFFB865);

  /// The red at full brightness for dark surfaces. Vermilion at [saffron]'s
  /// value disappears into a near-black ground, so dark mode lifts it.
  static const Color saffronOnDark = Color(0xFFFFB865);

  /// Secondary emphasis. A sepia-brass, not a metallic gold.
  ///
  /// This is the third ink a printer would refuse, kept deliberately close to
  /// the text colour so it reads as *quieter* than black rather than louder.
  /// Used for the calendar, and for marks that need to be distinguishable from
  /// body text without claiming a festival's red.
  static const Color gold = Color(0xFFD4AF37);
  static const Color goldSoft = Color(0xFFE8CF7A);

  /// The page.
  static const Color ivory = Color(0xFFFFF8E7);

  /// The ink.
  static const Color ink = Color(0xFF111111);
  static const Color white = Color(0xFFFFFFFF);

  // ---------------------------------------------------------------------
  // Light — newsprint
  // ---------------------------------------------------------------------

  /// Warm cream, not white. A pure-white ground is what makes a reading app
  /// look like a form; paper stock has a colour and this one is uncoated.
  static const Color lightBackground = ivory;

  /// Panels sit *lighter* than the page rather than darker, the way a pasted-on
  /// label does. The difference is deliberately small — two steps of tone, not
  /// a card floating over a backdrop.
  static const Color lightSurface = white;
  static const Color lightSurfaceAlt = Color(0xFFFDF2DC);

  /// The hairline. Every division in the app is one of these rather than a
  /// shadow or a filled card edge.
  static const Color lightBorder = Color(0xFFEADFC6);

  static const Color lightTextPrimary = Color(0xFF1A1512);
  static const Color lightTextSecondary = Color(0xFF6B6259);
  static const Color lightTextTertiary = Color(0xFF9A9088);

  // ---------------------------------------------------------------------
  // Dark — the same press, inverted
  // ---------------------------------------------------------------------
  //
  // Not a grey dark mode. The ground keeps the brown in it so cream text reads
  // as ink on dark paper rather than as white on charcoal, and so the vermilion
  // stays a red rather than turning into an alert orange.
  // ---------------------------------------------------------------------

  static const Color darkBackground = Color(0xFF111111);
  static const Color darkSurface = Color(0xFF1A1917);
  static const Color darkSurfaceAlt = Color(0xFF242220);
  static const Color darkBorder = Color(0xFF332F2B);

  static const Color darkTextPrimary = Color(0xFFF5EFE4);
  static const Color darkTextSecondary = Color(0xFFB0A79A);
  static const Color darkTextTertiary = Color(0xFF7D766D);

  /// The hairline for the current brightness. Structure is rules, so this is
  /// the most-reached-for colour in the app after the text.
  static Color rule(Brightness brightness) =>
      brightness == Brightness.light ? lightBorder : darkBorder;

  /// The red that is legible on this brightness's ground.
  static Color accent(Brightness brightness) =>
      brightness == Brightness.light ? saffron : saffronOnDark;

  // ---------------------------------------------------------------------
  // Semantic
  //
  // Pulled toward the palette rather than left at stock Material values. A
  // pure #2196F3 info blue on newsprint cream looks like a pasted screenshot.
  // ---------------------------------------------------------------------
  static const Color success = Color(0xFF3E9C6B);
  static const Color warning = Color(0xFFE0A32E);
  static const Color error = Color(0xFFD1483C);
  static const Color info = Color(0xFF3E7DA6);

  /// A filled bookmark. The same vermilion as everything else that matters —
  /// a separate pink-red here was one more colour doing no extra work.
  static const Color favorite = Color(0xFFE05252);

  // ---------------------------------------------------------------------
  // Deity accents
  //
  // Still one per category, because the Library genuinely needs its tiles
  // distinguishable at a glance. But crushed to low-chroma duotones that sit
  // in the same tonal band as the page.
  //
  // The old set ran at full saturation — fourteen candy gradients in a grid —
  // and was the single loudest reason the app read as generated. These are
  // tinted ink blocks: each still has its own identity, none of them shouts,
  // and the artwork laid over them is what carries the colour.
  // ---------------------------------------------------------------------
  static const Map<String, List<Color>> deityGradients = <String, List<Color>>{
    'bhagavad_gita': <Color>[Color(0xFF3D5A98), Color(0xFF7B9BD4)],
    'shiva': <Color>[Color(0xFF2E4A6B), Color(0xFF6B93C0)],
    'hanuman': <Color>[Color(0xFFB33A2B), Color(0xFFEE8A4E)],
    'krishna': <Color>[Color(0xFF2F5E8C), Color(0xFF63B3C9)],
    'rama': <Color>[Color(0xFF2E6B4F), Color(0xFF7CC49A)],
    'vishnu': <Color>[Color(0xFF3B4E96), Color(0xFF8A9AD8)],
    'ganesha': <Color>[Color(0xFFC2451F), Color(0xFFF2A25C)],
    'lakshmi': <Color>[Color(0xFFB03060), Color(0xFFF0A0B8)],
    'saraswati': <Color>[Color(0xFF6A5AA8), Color(0xFFBFAEE8)],
    'devi_shakti': <Color>[Color(0xFF8E2450), Color(0xFFE0709A)],
    'gayatri': <Color>[Color(0xFFB8860B), Color(0xFFF2D06B)],
    'navagraha': <Color>[Color(0xFF3A3A6B), Color(0xFF8484BE)],
    'daily_prayers': <Color>[Color(0xFF9C5A18), Color(0xFFECAF62)],
    'khodiyar': <Color>[Color(0xFF9E1B32), Color(0xFFE8703A)],
  };

  /// Fallback for categories added later that have no hand-picked pair.
  static const List<Color> defaultGradient = <Color>[saffronDeep, saffronSoft];

  /// Bundled artwork per category, where it exists.
  ///
  /// Partial on purpose. A category without a picture keeps its mark over its
  /// tint and looks finished rather than unfinished, which is what lets art
  /// arrive one deity at a time instead of all at once.
  static const Map<String, String> deityArt = <String, String>{
    'bhagavad_gita': 'assets/images/bhagavadGeeta.jpg',
    'shiva': 'assets/images/shiva.jpg',
    'hanuman': 'assets/images/hanuman.jpg',
    'krishna': 'assets/images/krishna.jpg',
    'rama': 'assets/images/rama.jpg',
    'vishnu': 'assets/images/vishnu.jpg',
    'ganesha': 'assets/images/ganesha.jpg',
    'lakshmi': 'assets/images/lakshmi.jpg',
    'saraswati': 'assets/images/saraswati.jpg',
    'devi_shakti': 'assets/images/devishakti.jpg',
    'gayatri': 'assets/images/gayatri.jpg',
    'khodiyar': 'assets/images/khodiyarma.jpg',
  };

  /// The artwork for [categoryId], or null when there is none.
  ///
  /// Null is a supported answer every caller has to handle, which is why this
  /// returns null rather than a placeholder asset.
  static String? artFor(String categoryId) => deityArt[categoryId];

  /// A scrim dark enough to keep pale text legible over any photograph.
  ///
  /// Not decoration. A tile sets its title in cream, and over a light image —
  /// Saraswati on a white lotus, a marble Ganesha — cream on white is
  /// unreadable. Weighted to the bottom because that is where the text sits,
  /// leaving the face at the top of the frame visible.
  static const LinearGradient artScrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[Color(0x33000000), Color(0x59000000), Color(0xD9000000)],
    stops: <double>[0, 0.45, 1],
  );

  /// The scrim for the reader header, which puts its text at the *top*.
  ///
  /// [artScrim] is weighted to the bottom because that is where a tile sets its
  /// title. Reusing it here was a straight mistake: the reader's title sat over
  /// the lightest part of the gradient and, on a bright image, over the deity's
  /// face. This one runs the other way and is heavier overall, because the
  /// header carries four strings rather than two.
  static const LinearGradient artScrimTop = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xE0000000), Color(0xA6000000), Color(0x59000000)],
    stops: <double>[0, 0.55, 1],
  );

  /// Resolves the tint for [categoryId], never returning null.
  static List<Color> gradientFor(String categoryId) =>
      deityGradients[categoryId] ?? defaultGradient;

  /// The tint pair as a diagonal, for hero artwork on the reader screen.
  static LinearGradient heroGradient(String categoryId) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: gradientFor(categoryId),
      );
}
