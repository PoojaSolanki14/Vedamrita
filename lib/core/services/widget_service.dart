import 'dart:async';

import 'package:home_widget/home_widget.dart';

import '../../shared/models/content_model.dart';
import '../constants/app_constants.dart';
import '../extensions/string_extensions.dart';
import '../helpers/logger.dart';

/// Pushes today's shloka to the home screen widget.
///
/// ## The whole design in one line: the app writes, the widget only reads.
///
/// A widget is drawn by the launcher, in the launcher's process, at moments the
/// app has no say over — a reboot, a resize, a theme change. No Flutter engine
/// is running then, and starting one to render a card would be slow and, on
/// most modern Android versions, blocked from the background anyway.
///
/// So this writes plain strings into shared preferences whenever the verse
/// could have changed, and the native side renders whatever it finds. The cost
/// is stated plainly rather than hidden: **a device that has not opened the app
/// since midnight shows yesterday's verse.** The alternative is a widget that
/// is blank until something launches the app, which is worse.
///
/// ## Failure is silent by design
///
/// Every method here swallows its errors. A widget is an accessory: on a device
/// with no launcher support, on iOS without the extension added, or when the
/// platform channel is simply not there, the app must carry on exactly as
/// before. Nothing in the app reads back from the widget, so there is no state
/// to get out of step.
class WidgetService {
  WidgetService._();

  static final WidgetService instance = WidgetService._();

  /// Must match the keys read in `TodaysShlokaWidget.kt`.
  static const String keyTitle = 'widget_title';
  static const String keySanskrit = 'widget_sanskrit';
  static const String keyMeaning = 'widget_meaning';
  static const String keyContentId = 'widget_content_id';

  /// The Android provider class, and the iOS widget kind.
  static const String _androidProvider = 'TodaysShlokaWidget';
  static const String _iosWidgetKind = 'TodaysShlokaWidget';

  /// The app group id an iOS widget extension would share.
  ///
  /// Set here so the Dart side is complete; the extension itself has to be
  /// added in Xcode, which cannot be scripted. Until it is, these calls are
  /// harmless no-ops on iOS.
  static const String _iosAppGroupId = 'group.com.vedamrita.vedamrita';

  bool _initialised = false;

  /// The verse currently on the widget, so a redundant write is skipped.
  ///
  /// Matters more than it looks: [update] is called on every app resume, and
  /// each write crosses a platform channel and then asks the launcher to
  /// redraw. Doing that on every foreground for a value that changes once a day
  /// is a visible flicker on some launchers.
  String? _lastPushedId;

  Future<void> init() async {
    if (_initialised) return;
    try {
      await HomeWidget.setAppGroupId(_iosAppGroupId);
      _initialised = true;
    } on Object catch (error) {
      Log.w('Home widget unavailable — continuing without it ($error)');
    }
  }

  /// Writes [content] to the widget and asks the launcher to redraw.
  ///
  /// [language] chooses which meaning is shown, so the widget follows the same
  /// preference as the rest of the app rather than defaulting to Hindi for a
  /// Gujarati reader.
  Future<void> update(ContentModel? content, {required AppLanguage language}) async {
    if (content == null) return;
    if (content.id == _lastPushedId) return;

    try {
      await init();

      await HomeWidget.saveWidgetData<String>(keyTitle, content.title);
      await HomeWidget.saveWidgetData<String>(
        keySanskrit,
        // The widget cannot scroll, so a forty-verse Chalisa has to be cut
        // somewhere. Cutting at the first line is honest — it is the opening of
        // the verse, not an arbitrary 200 characters of it.
        _widgetSanskrit(content),
      );
      await HomeWidget.saveWidgetData<String>(
        keyMeaning,
        _widgetMeaning(content, language),
      );
      await HomeWidget.saveWidgetData<String>(keyContentId, content.id);

      await HomeWidget.updateWidget(
        androidName: _androidProvider,
        iOSName: _iosWidgetKind,
      );

      _lastPushedId = content.id;
      Log.i('Widget updated -> ${content.id}');
    } on Object catch (error) {
      // Never surfaced. A home screen widget failing to redraw is not something
      // to interrupt someone's reading over.
      Log.w('Widget update failed ($error)');
    }
  }

  /// The first two lines of the verse, which is as much as the smallest widget
  /// can show without truncating mid-word.
  static String _widgetSanskrit(ContentModel content) {
    final List<String> lines = content.translations.sanskrit
        .split('\n')
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty)
        .toList(growable: false);

    if (lines.isEmpty) return content.translations.sanskrit.trim();
    return lines.take(2).join('\n');
  }

  static String _widgetMeaning(ContentModel content, AppLanguage language) {
    final String preferred = content.translations.forLanguage(language);
    // Fall back to the other meaning rather than showing an empty strip: a
    // verse missing one translation is rare but the widget should still say
    // something.
    final String text = preferred.isNotBlank
        ? preferred
        : content.translations.hindiMeaning;
    return text.firstLine.truncate(110);
  }

  /// Clears the widget.
  ///
  /// Used when the app can no longer vouch for what is on it — currently only
  /// on sign-out, where the daily verse itself does not change but a stale card
  /// attributed to a signed-out account is worth resetting.
  Future<void> clear() async {
    try {
      await init();
      await HomeWidget.saveWidgetData<String>(keyTitle, null);
      await HomeWidget.saveWidgetData<String>(keySanskrit, null);
      await HomeWidget.saveWidgetData<String>(keyMeaning, null);
      await HomeWidget.saveWidgetData<String>(keyContentId, null);
      await HomeWidget.updateWidget(
        androidName: _androidProvider,
        iOSName: _iosWidgetKind,
      );
      _lastPushedId = null;
    } on Object catch (error) {
      Log.w('Widget clear failed ($error)');
    }
  }

  // A widget *tap* is deliberately not handled here.
  //
  // `HomeWidgetLaunchIntent` sets `vedamrita://shloka/<id>` as the launch
  // intent's data, which Flutter hands to the router as the incoming route —
  // so `_shlokaDeepLink` in app_router.dart already turns it into navigation,
  // for both a cold start and a tap while the app is running.
  //
  // This class used to expose its own launch and tap streams as well. Running
  // it on a device showed why that was wrong: with the router handling the URI
  // too, one tap navigated twice. One mechanism, in the layer that owns
  // navigation.
}
