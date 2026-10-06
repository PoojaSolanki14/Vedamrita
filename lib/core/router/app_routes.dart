/// Every route path and name in one place.
///
/// Using these constants instead of string literals means a renamed route
/// breaks the build rather than producing a 404 at runtime.
abstract final class AppRoutes {
  // Full-screen, outside the bottom-nav shell
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String signIn = '/sign-in';

  // Shell branches (bottom navigation)
  static const String home = '/home';
  static const String library = '/library';
  static const String favorites = '/favorites';

  /// Every video in the app, as its own bottom-nav destination.
  ///
  /// It was briefly folded into Library on the argument that Home, Library and
  /// Watch were three card grids answering the same question. The argument was
  /// tidy and wrong in practice: the first thing that happened was going to the
  /// bottom bar to find it and not finding it. Watching is a thing people open
  /// the app *to do*, and a destination people reach for belongs where they
  /// reach.
  static const String videos = '/videos';

  /// `/videos/krishna` — one category's videos.
  ///
  /// A screen of its own rather than a section in a long scroll: at nearly
  /// forty videos the grouped list needed a dozen swipes to reach the Devi, and
  /// the categories are the thing being chosen between.
  static const String savedVideosName = 'savedVideos';

  /// `/videos/saved`. A fixed segment registered *before* `:categoryId`, so it
  /// is matched as itself rather than as a category called "saved".
  static const String savedVideos = '$videos/saved';

  static const String categoryVideosName = 'categoryVideos';
  static String categoryVideos(String categoryId) => '$videos/$categoryId';
  static const String settings = '/settings';

  // Nested under their branch, so the bottom bar stays visible
  static const String categoryName = 'category';
  static const String shlokaName = 'shloka';
  static const String profileName = 'profile';
  static const String aboutName = 'about';
  static const String downloadsName = 'downloads';
  static const String remindersName = 'reminders';
  static const String collectionsName = 'collections';
  static const String collectionName = 'collection';
  static const String festivalsName = 'festivals';
  static const String festivalName = 'festival';
  static const String statsName = 'stats';
  static const String personaliseName = 'personalise';
  static const String scriptureName = 'scripture';
  static const String workName = 'work';
  static const String chapterName = 'chapter';
  static const String kidsName = 'kids';
  static const String kidsVerseName = 'kidsVerse';
  static const String pronunciationName = 'pronunciation';
  static const String calendarName = 'calendar';

  // Admin. Nested under Settings rather than given its own branch: it is not a
  // place anyone navigates *to*, it is a thing a handful of accounts can reach
  // from where account-level settings already live. A sixth bottom-nav tab that
  // 99.99% of users never see would be a worse trade than five taps.
  static const String adminName = 'admin';
  static const String adminContentName = 'adminContent';
  static const String adminContentNewName = 'adminContentNew';
  static const String adminContentEditName = 'adminContentEdit';
  static const String adminCategoriesName = 'adminCategories';
  static const String adminCategoryEditName = 'adminCategoryEdit';
  static const String adminCategoryNewName = 'adminCategoryNew';
  static const String adminFestivalsName = 'adminFestivals';
  static const String adminFestivalEditName = 'adminFestivalEdit';
  static const String adminFestivalNewName = 'adminFestivalNew';
  static const String adminImportName = 'adminImport';
  static const String adminAuditName = 'adminAudit';

  /// `/library/category/hanuman`
  static String category(String categoryId) => '$library/category/$categoryId';

  /// `/library/collection/morning_rituals`
  static String collection(String collectionId) => '$library/collection/$collectionId';

  /// `/library/festival/diwali`
  static String festival(String festivalId) => '$library/festival/$festivalId';

  /// `/library/scripture/bhagavad_gita`
  static String work(String workId) => '$scripture/$workId';

  /// `/library/scripture/bhagavad_gita/chapter/2`
  ///
  /// Chapters sit under their work rather than at the top level so the back
  /// gesture walks chapter → work → library, which is the way a reader thinks
  /// about where they are in a text.
  static String chapter(String workId, int number) => '${work(workId)}/chapter/$number';

  /// `/home/calendar` — the Gujarati calendar.
  ///
  /// Under Home rather than Library because it is not a text to read, it is a
  /// thing to check: which tithi is it, when is Poonam. It hangs off the branch
  /// whose header carries its icon, so the back gesture returns to Home.
  static const String calendar = '$home/calendar';

  static const String collections = '$library/collections';
  static const String festivals = '$library/festivals';
  static const String scripture = '$library/scripture';

  /// The children's selection, and the pronunciation guide.
  ///
  /// Both sit under Library rather than Settings because they are *content* —
  /// things to read — not preferences about how content is shown.
  static const String kids = '$library/kids';
  static const String pronunciation = '$library/pronunciation';

  /// `/library/kids/ganesha_vakratunda` — the child-facing view of one verse.
  static String kidsVerse(String contentId) => '$kids/$contentId';
  static const String stats = '$settings/stats';
  static const String personalise = '$settings/personalise';

  /// `/home/shloka/hanuman_chalisa` — the reader, reachable from any branch.
  static String shlokaFrom(String branchPath, String contentId) =>
      '$branchPath/shloka/$contentId';

  static const String profile = '$settings/profile';
  static const String about = '$settings/about';
  static const String downloads = '$settings/downloads';
  static const String reminders = '$settings/reminders';

  // ---- Admin ----
  //
  // `new` is a fixed segment placed *before* the `:id` route in the router, so
  // it is matched as itself rather than as a record whose id happens to be
  // "new". Without that ordering, creating a shloka would open an editor for a
  // record that does not exist.
  static const String admin = '$settings/admin';
  static const String adminContent = '$admin/content';
  static const String adminContentNew = '$adminContent/new';
  static const String adminCategories = '$admin/categories';
  static const String adminCategoryNew = '$adminCategories/new';
  static const String adminFestivals = '$admin/festivals';
  static const String adminFestivalNew = '$adminFestivals/new';
  static const String adminImport = '$admin/import';
  static const String adminAudit = '$admin/audit';

  static String adminContentEdit(String contentId) => '$adminContent/$contentId';
  static String adminCategoryEdit(String categoryId) =>
      '$adminCategories/$categoryId';
  static String adminFestivalEdit(String festivalId) =>
      '$adminFestivals/$festivalId';

  /// Bottom-nav destinations, in display order.
  static const List<String> branches = <String>[
    home,
    library,
    videos,
    favorites,
    settings,
  ];

  /// `/home/search` — reachable from every branch rather than owning a tab.
  ///
  /// Search stopped being a bottom-nav destination because a tab is for a place
  /// you *go*, and search is something you *do* to whatever you are already
  /// looking at. Registering it per branch keeps the bottom bar visible and
  /// returns you to the screen you searched from rather than to Home.
  static String searchFrom(String branchPath) => '$branchPath/search';
}
