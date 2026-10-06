import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_dimens.dart';
import 'app_typography.dart';

/// Builds the light and dark [ThemeData] for Vedamrita.
///
/// Deliberate departures from stock Material 3:
///   * **No tonal surface tinting.** Material 3 tints every surface with the
///     seed colour, which turns a saffron-seeded app muddy orange. Surfaces are
///     set explicitly to ivory / warm-black instead.
///   * **No ink splash.** The default ripple looks dated on premium surfaces;
///     interactions use scale + opacity instead.
///   * **Hairline borders over elevation.** Cards use a 1px warm border and a
///     very soft shadow rather than Material's grey drop shadows.
abstract final class AppTheme {
  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final bool isLight = brightness == Brightness.light;

    final Color background = isLight ? AppColors.lightBackground : AppColors.darkBackground;
    final Color surface = isLight ? AppColors.lightSurface : AppColors.darkSurface;
    final Color surfaceAlt = isLight ? AppColors.lightSurfaceAlt : AppColors.darkSurfaceAlt;
    final Color border = isLight ? AppColors.lightBorder : AppColors.darkBorder;
    final Color textPrimary = isLight ? AppColors.lightTextPrimary : AppColors.darkTextPrimary;
    final Color textSecondary = isLight ? AppColors.lightTextSecondary : AppColors.darkTextSecondary;

    final ColorScheme scheme = ColorScheme(
      brightness: brightness,
      primary: AppColors.saffron,
      onPrimary: Colors.white,
      primaryContainer: isLight ? const Color(0xFFFFE6C7) : const Color(0xFF4A3218),
      onPrimaryContainer: isLight ? AppColors.saffronDeep : AppColors.saffronSoft,
      secondary: AppColors.gold,
      onSecondary: isLight ? Colors.white : AppColors.ink,
      secondaryContainer: isLight ? const Color(0xFFF7EBC6) : const Color(0xFF413715),
      onSecondaryContainer: isLight ? const Color(0xFF6B5410) : AppColors.goldSoft,
      tertiary: AppColors.info,
      onTertiary: Colors.white,
      error: AppColors.error,
      onError: Colors.white,
      errorContainer: isLight ? const Color(0xFFFBE0DD) : const Color(0xFF4A1F1A),
      onErrorContainer: isLight ? const Color(0xFF8C2C22) : const Color(0xFFF3B4AD),
      surface: surface,
      onSurface: textPrimary,
      surfaceContainerLowest: background,
      surfaceContainerLow: background,
      surfaceContainer: surfaceAlt,
      surfaceContainerHigh: surfaceAlt,
      surfaceContainerHighest: surfaceAlt,
      onSurfaceVariant: textSecondary,
      outline: border,
      outlineVariant: border,
      shadow: isLight ? const Color(0x1A6B4A1E) : Colors.black,
      scrim: Colors.black54,
      inverseSurface: isLight ? AppColors.darkSurface : AppColors.lightSurface,
      onInverseSurface: isLight ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
      inversePrimary: AppColors.saffronDeep,
    );

    final TextTheme textTheme = AppTypography.textTheme(brightness);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      textTheme: textTheme,
      primaryTextTheme: textTheme,

      // Premium feel: no ripple, no highlight rectangles.
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: AppColors.saffron.withValues(alpha: 0.04),

      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        },
      ),

      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        systemOverlayStyle: isLight
            ? SystemUiOverlayStyle.dark.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: background,
                systemNavigationBarIconBrightness: Brightness.dark,
              )
            : SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: background,
                systemNavigationBarIconBrightness: Brightness.light,
              ),
      ),

      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.card,
          side: BorderSide(color: border),
        ),
      ),

      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.saffron,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.saffron.withValues(alpha: 0.35),
          disabledForegroundColor: Colors.white70,
          minimumSize: const Size.fromHeight(52),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
          elevation: 0,
          textStyle: AppTypography.ui(fontSize: 16, fontWeight: FontWeight.w700),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadius.md)),
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          minimumSize: const Size.fromHeight(54),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
          side: BorderSide(color: border, width: 1.4),
          textStyle: AppTypography.ui(fontSize: 16, fontWeight: FontWeight.w600),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadius.md)),
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.saffronDeep,
          textStyle: AppTypography.ui(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),

      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: textPrimary,
          highlightColor: Colors.transparent,
        ),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: surfaceAlt,
        selectedColor: AppColors.saffron.withValues(alpha: isLight ? 0.16 : 0.24),
        side: BorderSide(color: border),
        labelStyle: AppTypography.ui(fontSize: 13, fontWeight: FontWeight.w600, color: textPrimary),
        secondaryLabelStyle:
            AppTypography.ui(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.saffronDeep),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.chip),
        showCheckmark: false,
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        hintStyle: AppTypography.ui(fontSize: 15, color: isLight ? AppColors.lightTextTertiary : AppColors.darkTextTertiary),
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.lg),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.saffron, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.error),
        ),
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: border,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          side: BorderSide(color: border),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isLight ? AppColors.darkSurface : AppColors.lightSurface,
        contentTextStyle: AppTypography.ui(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: isLight ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.sm)),
        ),
        insetPadding: const EdgeInsets.all(AppSpacing.lg),
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.saffron.withValues(alpha: isLight ? 0.14 : 0.22),
        elevation: 0,
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          final bool selected = states.contains(WidgetState.selected);
          return AppTypography.ui(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.saffronDeep : textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          final bool selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected ? AppColors.saffronDeep : textSecondary,
          );
        }),
      ),

      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.saffron,
        inactiveTrackColor: border,
        thumbColor: AppColors.saffron,
        overlayColor: AppColors.saffron.withValues(alpha: 0.12),
        trackHeight: 3,
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) =>
            states.contains(WidgetState.selected) ? Colors.white : surface),
        trackColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) =>
            states.contains(WidgetState.selected) ? AppColors.saffron : border),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),

      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.saffron,
        linearMinHeight: 3,
      ),

      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.xs),
        titleTextStyle: textTheme.titleMedium,
        subtitleTextStyle: textTheme.bodySmall,
        iconColor: textSecondary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
      ),

      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isLight ? AppColors.darkSurface : AppColors.lightSurface,
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        textStyle: AppTypography.ui(
          fontSize: 12,
          color: isLight ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
        ),
      ),
    );
  }
}

/// Reusable soft shadows. Material's default elevation shadows are grey and
/// read as "cheap" on a warm palette, so cards use these instead.
/// Elevation.
///
/// ## Why both of these are almost nothing
///
/// A drop shadow says "this object floats above the page". In a printed layout
/// nothing floats — a panel is ink laid *on* the paper, and its edge is a rule.
/// The old values (18-32px blurs tinted warm brown) were doing most of the work
/// of making the app look like a generated template: every card lifted off the
/// background, so the eye read a pile of tiles instead of a page with sections.
///
/// They are kept as functions rather than deleted because a dozen call sites
/// ask for them, and because two things genuinely do float: a bottom sheet and
/// a dialog, which sit over the page rather than in it.
abstract final class AppShadows {
  /// For panels that sit *in* the page. Deliberately a whisper — just enough
  /// to keep a surface from disappearing into the ground on a dim screen.
  static List<BoxShadow> soft(Brightness brightness) =>
      brightness == Brightness.light
          ? const <BoxShadow>[
              BoxShadow(color: Color(0x0A2A2015), blurRadius: 2, offset: Offset(0, 1)),
            ]
          : const <BoxShadow>[
              BoxShadow(color: Color(0x33000000), blurRadius: 2, offset: Offset(0, 1)),
            ];

  /// For the things that really are above the page: sheets, dialogs, the
  /// mini player. Still far shallower than before.
  static List<BoxShadow> lifted(Brightness brightness) =>
      brightness == Brightness.light
          ? const <BoxShadow>[
              BoxShadow(color: Color(0x1F2A2015), blurRadius: 14, offset: Offset(0, 4)),
            ]
          : const <BoxShadow>[
              BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 5)),
            ];
}
