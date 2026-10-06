/// App-wide constant values.
abstract final class AppConstants {
  static const String appName = 'Vedamrita';
  static const String appTagline = 'The Divine Essence of the Vedas';
  static const String supportEmail = 'support@vedamrita.app';
  static const String websiteUrl = 'https://vedamrita.app';
  static const String privacyPolicyUrl = 'https://vedamrita.app/privacy';
  static const String termsUrl = 'https://vedamrita.app/terms';

  /// Store identifiers used by the "Rate app" action.
  static const String androidPackageId = 'com.vedamrita.vedamrita';
  static const String iosAppId = '0000000000';

  // ---------------------------------------------------------------------
  // Behaviour tuning
  // ---------------------------------------------------------------------

  /// Items fetched per page in category listings.
  static const int pageSize = 20;

  /// Debounce applied to the search field before a query runs.
  static const Duration searchDebounce = Duration(milliseconds: 280);

  /// Maximum entries retained in "Recently Viewed" and search history.
  static const int recentlyViewedLimit = 20;
  static const int searchHistoryLimit = 12;

  /// How long cached Firestore content is considered fresh. Past this the app
  /// still serves the cache instantly, but refreshes in the background.
  static const Duration cacheTtl = Duration(hours: 12);

  /// Minimum seconds on a shloka before it counts as "read" for statistics.
  /// Stops a fast scroll-through from inflating reading time.
  static const int minReadSeconds = 5;

  /// Splash screen minimum display time so the logo animation can complete.
  static const Duration splashMinDuration = Duration(milliseconds: 1600);

  /// How far ahead a festival must be before Home stops mentioning it.
  ///
  /// Two months is roughly the point at which "coming up" becomes "at some
  /// point" — long enough that Navratri and Diwali overlap into one season on
  /// the Home screen, short enough that nothing sits there all year.
  static const Duration festivalHorizon = Duration(days: 60);

  /// How many festival reminders are armed at once.
  ///
  /// Each is a one-shot alarm on a specific morning, so they have to be
  /// scheduled ahead rather than left to recur. Six covers about a year without
  /// approaching any platform's pending-notification limit.
  static const int festivalRemindersAhead = 6;
}

/// Content languages offered in Phase 1.
enum AppLanguage {
  sanskrit('sanskrit', 'संस्कृत', 'Sanskrit'),
  hindi('hindi', 'हिंदी', 'Hindi'),
  gujarati('gujarati', 'ગુજરાતી', 'Gujarati');

  const AppLanguage(this.id, this.nativeLabel, this.englishLabel);

  final String id;

  /// Label rendered in the language's own script.
  final String nativeLabel;
  final String englishLabel;

  static AppLanguage fromId(String? id) => AppLanguage.values.firstWhere(
        (AppLanguage e) => e.id == id,
        orElse: () => AppLanguage.hindi,
      );
}
