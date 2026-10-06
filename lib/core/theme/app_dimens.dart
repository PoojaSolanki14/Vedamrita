import 'package:flutter/widgets.dart';

/// Spacing, radii and elevation tokens.
///
/// Spacing follows a 4pt base grid. Using these constants instead of magic
/// numbers is what keeps the app feeling rhythmically consistent.
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 48;

  /// Horizontal page gutter. Every screen uses this so content lines up
  /// vertically as the user navigates between tabs.
  static const double pageH = 20;

  /// Extra bottom padding on scrollables so the last item clears the bottom
  /// navigation bar and the mini audio player.
  static const double bottomNavClearance = 108;
}

/// Corner radii.
///
/// ## Why these are so small
///
/// They used to run 8-32px. A 20px radius on every card is the house style of
/// every app template in existence, and combined with a drop shadow it makes a
/// screen read as a stack of floating pills rather than as a page.
///
/// Print has no rounded corners. These values are a *trim*, not a pillow —
/// enough to stop a corner looking accidentally sharp on a phone screen, not
/// enough to read as a bubble. Structure is carried by [AppColors.rule]
/// hairlines and whitespace instead; see [AppColors] on the two-ink discipline.
abstract final class AppRadius {
  static const double xs = 2;
  static const double sm = 3;
  static const double md = 4;
  static const double lg = 5;
  static const double xl = 6;
  static const double xxl = 10;

  /// Still fully round, and now rare. A pill is right for a count badge and
  /// wrong for everything else in a print layout.
  static const double pill = 999;

  static const BorderRadius card = BorderRadius.all(Radius.circular(lg));

  /// Sheets keep a visible curve because they are a physical object sliding
  /// over the page rather than part of it.
  static const BorderRadius sheet = BorderRadius.vertical(top: Radius.circular(xxl));
  static const BorderRadius chip = BorderRadius.all(Radius.circular(sm));
}

/// Named breakpoints. Phase 1 ships phone + tablet layouts; the desktop
/// breakpoint exists so later phases have somewhere to hang wider layouts.
abstract final class AppBreakpoints {
  static const double phone = 600;
  static const double tablet = 900;
  static const double desktop = 1280;

  /// Widest a column of scripture is allowed to become. Beyond roughly this
  /// measure the eye loses the line when it wraps, which matters more for
  /// long-form reading than for UI.
  static const double readingMaxWidth = 720;
}
