import 'package:flutter/material.dart';

import '../theme/app_dimens.dart';

/// Ergonomic shortcuts on [BuildContext].
///
/// These exist purely to cut noise at call sites: `context.colors.primary`
/// reads better than `Theme.of(context).colorScheme.primary` a hundred times
/// over, and it makes theme lookups trivially greppable.
extension BuildContextX on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Brightness get brightness => Theme.of(this).brightness;

  MediaQueryData get mq => MediaQuery.of(this);
  Size get screenSize => MediaQuery.sizeOf(this);
  double get screenWidth => MediaQuery.sizeOf(this).width;
  double get screenHeight => MediaQuery.sizeOf(this).height;
  EdgeInsets get viewPadding => MediaQuery.viewPaddingOf(this);
  double get topInset => MediaQuery.viewPaddingOf(this).top;
  double get bottomInset => MediaQuery.viewPaddingOf(this).bottom;

  bool get isPhone => screenWidth < AppBreakpoints.phone;
  bool get isTablet => screenWidth >= AppBreakpoints.phone && screenWidth < AppBreakpoints.desktop;
  bool get isDesktop => screenWidth >= AppBreakpoints.desktop;

  /// Column count for the Library grid, chosen by available width.
  int get gridColumns {
    if (screenWidth >= AppBreakpoints.desktop) return 4;
    if (screenWidth >= AppBreakpoints.tablet) return 3;
    if (screenWidth >= AppBreakpoints.phone) return 3;
    return 2;
  }

  /// Shows a themed snack bar, replacing any currently visible one so rapid
  /// taps do not queue up a backlog of toasts.
  void showSnack(String message, {IconData? icon, Duration? duration}) {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(this);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: duration ?? const Duration(seconds: 2),
          content: Row(
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: 18, color: isDark ? Colors.black87 : Colors.white),
                const SizedBox(width: AppSpacing.md),
              ],
              Expanded(child: Text(message)),
            ],
          ),
        ),
      );
  }
}
