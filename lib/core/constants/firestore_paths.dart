/// Single source of truth for every Firestore collection and document path.
///
/// Nothing in the app should ever type a collection name inline — a typo in a
/// string literal fails silently at runtime, whereas a typo here fails once and
/// is fixed once.
abstract final class FirestorePaths {
  // Root collections
  static const String categories = 'categories';
  static const String content = 'content';
  static const String dailyShloka = 'daily_shloka';
  static const String users = 'users';

  /// Festival overrides.
  ///
  /// Festivals were seed-only through Phase 6, which made the date table
  /// unextendable without an app release — and the table runs out after 2027.
  /// This is the collection that fixes that: a festival document here wins over
  /// its bundled counterpart of the same id, exactly the way [content] does.
  static const String festivals = 'festivals';

  /// Append-only record of every admin write.
  ///
  /// Deliberately a root collection rather than a subcollection of the editor's
  /// user document: an audit trail filed under the person being audited is not
  /// an audit trail.
  static const String adminAudit = 'admin_audit';

  // User sub-collections
  static const String bookmarks = 'bookmarks';
  static const String readingHistory = 'reading_history';

  /// Per-day reading aggregates, one document per calendar date (`2026-03-12`).
  ///
  /// Each document holds a per-device breakdown rather than a single total —
  /// see [AccountRepository] for why summing on the server is the only merge
  /// that is both correct and safe to run twice.
  static const String activity = 'activity';

  /// Per-work scripture progress, one document per work id.
  static const String scriptureProgress = 'scripture_progress';

  static String user(String uid) => '$users/$uid';
  static String userBookmarks(String uid) => '$users/$uid/$bookmarks';
  static String userBookmark(String uid, String contentId) => '$users/$uid/$bookmarks/$contentId';
  static String userHistory(String uid) => '$users/$uid/$readingHistory';
  static String userHistoryEntry(String uid, String contentId) =>
      '$users/$uid/$readingHistory/$contentId';
  static String userActivity(String uid) => '$users/$uid/$activity';
  static String userActivityDay(String uid, String dateKey) =>
      '$users/$uid/$activity/$dateKey';
  static String userScriptureProgress(String uid) => '$users/$uid/$scriptureProgress';
  static String userScriptureWork(String uid, String workId) =>
      '$users/$uid/$scriptureProgress/$workId';
}

/// Names of the Hive boxes used for the offline cache.
abstract final class HiveBoxes {
  /// Cached categories, keyed by category id.
  static const String categories = 'box_categories';

  /// Cached content documents, keyed by content id.
  static const String content = 'box_content';

  /// Cached festival overrides, keyed by festival id.
  ///
  /// Holds only what came from Firestore, never the bundled festivals — which
  /// is what makes the box's key set answer "which festivals have been edited",
  /// a question the admin panel asks on every list build.
  static const String festivals = 'box_festivals';

  /// Favourites, keyed by content id. Value carries a `pendingSync` flag.
  static const String favorites = 'box_favorites';

  /// Saved videos, keyed by YouTube id.
  ///
  /// Separate from [favorites] rather than folded into it: that box is keyed by
  /// content id and syncs to `users/{uid}/bookmarks`, whose rules validate a
  /// `contentId` field. A video has no content id — most are attached to a whole
  /// category — so it would fail those rules and, worse, would appear in the
  /// Favorites tab as a shloka that cannot be opened.
  static const String videoFavorites = 'box_video_favorites';

  /// Reading history, keyed by content id.
  static const String history = 'box_history';

  /// Key/value store for settings, onboarding flags, cache timestamps.
  static const String preferences = 'box_preferences';

  /// Recent search terms.
  static const String searchHistory = 'box_search_history';

  /// Downloaded audio metadata, keyed by content id. The files themselves live
  /// on disk; this box only tracks what exists and how big it is.
  static const String downloads = 'box_downloads';

  /// Per-day reading aggregates, keyed `yyyy-MM-dd`. Backs the statistics
  /// dashboard, which cumulative totals alone cannot answer.
  static const String dailyActivity = 'box_daily_activity';

  /// Per-work scripture progress, keyed by work id.
  ///
  /// Separate from [history] because history is trimmed to the most recent
  /// [AppConstants.recentlyViewedLimit] entries — deriving "63 of 700 verses
  /// read" from a list capped at 20 would silently cap the count at 20.
  static const String scriptureProgress = 'box_scripture_progress';

  /// Other devices' share of each day's reading, keyed `yyyy-MM-dd`.
  ///
  /// Kept apart from [dailyActivity], which holds only what *this* device
  /// recorded. Merging the two on write would make the local record
  /// unpushable — this device could no longer tell which of the seconds in it
  /// were its own to report, and every sync would inflate the total.
  static const String remoteActivity = 'box_remote_activity';

  /// Cached panchang days, keyed `yyyy-MM-dd@lat,lon`.
  ///
  /// Never expired, on purpose. The tithi for a past date at a fixed place is a
  /// fact about the solar system, not a cached server opinion, so a TTL would
  /// only buy repeated requests for an answer that cannot have changed. The
  /// place is in the key because the tithi genuinely depends on it — the same
  /// morning is a different tithi in Ahmedabad and in New Jersey.
  static const String panchang = 'box_panchang';

  static const List<String> all = <String>[
    categories,
    content,
    festivals,
    favorites,
    videoFavorites,
    history,
    preferences,
    searchHistory,
    downloads,
    dailyActivity,
    scriptureProgress,
    remoteActivity,
    panchang,
  ];
}

/// Keys used inside the preferences box.
abstract final class PrefKeys {
  static const String onboardingComplete = 'onboarding_complete';
  static const String themeMode = 'theme_mode';
  static const String fontScale = 'font_scale';
  static const String preferredLanguage = 'preferred_language';
  static const String lastReadContentId = 'last_read_content_id';
  static const String recentlyViewed = 'recently_viewed';
  static const String categoriesSyncedAt = 'categories_synced_at';
  static const String contentSyncedAt = 'content_synced_at';

  /// When the festival overrides were last pulled. Kept apart from
  /// [contentSyncedAt] so a festival edit reaches devices on its own schedule
  /// rather than waiting on the content TTL.
  static const String festivalsSyncedAt = 'festivals_synced_at';
  static const String totalReadingSeconds = 'total_reading_seconds';
  static const String firstLaunchAt = 'first_launch_at';
  static const String activeDays = 'active_days';
  static const String seedVersion = 'seed_version';
  static const String guestMode = 'guest_mode';

  /// When a full sync last completed. Null until one does — which is also the
  /// state of a signed-in device that has never had a connection.
  static const String lastSyncedAt = 'last_synced_at';

  /// This install's identity, used to attribute its share of each day's
  /// reading. Generated once and never sent anywhere but the user's own
  /// account document.
  static const String deviceId = 'device_id';

  /// When the account-level preferences last changed on this device. The
  /// tie-breaker when two devices have both edited them.
  static const String accountPrefsUpdatedAt = 'account_prefs_updated_at';

  /// Set when account preferences change locally, cleared once the server has
  /// them.
  static const String accountPrefsPending = 'account_prefs_pending';

  /// Date keys whose activity this device has recorded but not yet reported.
  ///
  /// A list rather than a single "today", because a device can be offline
  /// across a week and each of those days is a separate document.
  static const String activityPendingDays = 'activity_pending_days';

  /// The coordinates the Gujarati calendar computes tithis for, as a
  /// [PanchangPlace] JSON record. Absent until a device fix succeeds.
  static const String panchangPlace = 'panchang_place';

  /// Set once the user declines location for the calendar.
  ///
  /// Its only job is to stop the app asking again on every open, which is how
  /// a permission gets permanently revoked by an irritated user. Cleared when
  /// they ask for location themselves from the calendar.
  static const String panchangLocationRefused = 'panchang_location_refused';
}
