import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/admin_audit_screen.dart';
import '../../features/admin/admin_category_editor_screen.dart';
import '../../features/admin/admin_content_editor_screen.dart';
import '../../features/admin/admin_content_list_screen.dart';
import '../../features/admin/admin_festival_editor_screen.dart';
import '../../features/admin/admin_import_screen.dart';
import '../../features/admin/admin_screen.dart';
import '../../features/authentication/onboarding_screen.dart';
import '../../features/authentication/sign_in_screen.dart';
import '../../features/authentication/splash_screen.dart';
import '../../features/calendar/gujarati_calendar_screen.dart';
import '../../features/collections/collection_detail_screen.dart';
import '../../features/collections/collections_screen.dart';
import '../../features/downloads/downloads_screen.dart';
import '../../features/favorites/favorites_screen.dart';
import '../../features/festivals/festival_detail_screen.dart';
import '../../features/festivals/festivals_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/learn/kids_screen.dart';
import '../../features/learn/pronunciation_screen.dart';
import '../../features/library/category_screen.dart';
import '../../features/library/library_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/scripture/chapter_screen.dart';
import '../../features/scripture/scripture_screen.dart';
import '../../features/scripture/work_screen.dart';
import '../../features/search/search_screen.dart';
import '../../features/settings/about_screen.dart';
import '../../features/settings/personalise_screen.dart';
import '../../features/settings/reminders_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/shell/app_shell.dart';
import '../../features/shloka/shloka_screen.dart';
import '../../features/stats/stats_screen.dart';
import '../../features/videos/category_videos_screen.dart';
import '../../features/videos/saved_videos_screen.dart';
import '../../features/videos/videos_screen.dart';
import '../../shared/models/user_model.dart';
import '../../shared/providers/auth_providers.dart';
import '../../shared/providers/core_providers.dart';
import 'app_routes.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// The app's [GoRouter].
///
/// ## Shape
///
/// A [StatefulShellRoute.indexedStack] holds the five bottom-nav branches. Each
/// branch keeps its own navigator, so moving Library → Search → Library returns
/// the user to the category they were browsing rather than the Library root.
///
/// ## Reader placement
///
/// `shloka/:id` is registered under *every* branch rather than once at the
/// root. It costs a few lines of duplication and buys two things: the bottom
/// bar stays visible while reading, and the back gesture returns to the list
/// the user actually came from — Favorites back to Favorites, Search back to
/// Search results.
///
/// ## Guarding
///
/// Two guards, in order: onboarding, then sign-in. Google sign-in is required
/// to use the app. The one exception is a build without Firebase, where
/// signing in is impossible — gating that build would lock everyone out, so it
/// falls back to local-only use.
final Provider<GoRouter> routerProvider = Provider<GoRouter>((Ref ref) {
  final settings = ref.watch(settingsRepositoryProvider);
  final bool signInRequired = ref.watch(authRepositoryProvider).canSignIn;

  // Auth changes re-run the redirect without rebuilding the router, which
  // would throw away every branch's navigation stack.
  final ValueNotifier<int> authRefresh = ValueNotifier<int>(0);
  ref
    ..listen<AsyncValue<AppUser>>(authStateProvider, (_, _) => authRefresh.value++)
    ..onDispose(authRefresh.dispose);

  /// Null while the auth stream has not emitted yet: no decision can be made.
  bool? signedIn() => ref.read(authStateProvider).whenOrNull(
        data: (AppUser user) => user.isSignedIn,
      );

  final GoRouter router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: AppRoutes.splash,
    debugLogDiagnostics: false,
    refreshListenable: authRefresh,

    redirect: (BuildContext context, GoRouterState state) {
      final String location = state.matchedLocation;

      final bool onboarded = settings.hasCompletedOnboarding;

      // A home screen widget tap arrives as the custom-scheme URI
      // `vedamrita://shloka/<id>`, which GoRouter cannot match: it routes on
      // the *path*, and that URI's path is just `/<id>`.
      //
      // Left untranslated this lands on the 404 screen, which is exactly what
      // it did until it was tried on a real device — the widget's whole reason
      // to exist is opening the verse it is showing, and it opened "Page not
      // found" instead. Registering the scheme in the manifest is what makes
      // Flutter hand the URI to the router at all; translating it is this.
      //
      // Onboarding still wins: someone who has never finished setup should not
      // be dropped straight into the reader, even from a widget.
      final String? deepLinked = _shlokaDeepLink(state.uri);
      if (deepLinked != null) {
        if (!onboarded) return AppRoutes.onboarding;
        if (signInRequired && signedIn() == false) return AppRoutes.signIn;
        return deepLinked;
      }

      // The splash screen drives its own exit once bootstrap settles.
      if (location == AppRoutes.splash) return null;

      final bool atOnboarding = location == AppRoutes.onboarding;

      // First run: everything funnels through onboarding.
      if (!onboarded && !atOnboarding) return AppRoutes.onboarding;

      // Returning user should never see onboarding again, even via deep link.
      if (onboarded && atOnboarding) return AppRoutes.home;

      if (!signInRequired || atOnboarding) return null;

      final bool? isSignedIn = signedIn();
      if (isSignedIn == null) return null;

      final bool atSignIn = location == AppRoutes.signIn;
      if (!isSignedIn && !atSignIn) return AppRoutes.signIn;
      if (isSignedIn && atSignIn) return AppRoutes.home;

      return null;
    },

    errorBuilder: (BuildContext context, GoRouterState state) =>
        RouteNotFoundScreen(location: state.uri.toString()),

    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.splash,
        builder: (_, _) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, _) => const OnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.signIn,
        builder: (_, _) => const SignInScreen(),
      ),

      StatefulShellRoute.indexedStack(
        builder: (BuildContext context, GoRouterState state, StatefulNavigationShell shell) =>
            AppShell(navigationShell: shell),
        branches: <StatefulShellBranch>[
          _branch(
            path: AppRoutes.home,
            builder: (_, _) => const HomeScreen(),
            extraRoutes: <RouteBase>[
              // The calendar hangs off Home because that is where its icon is,
              // so closing it returns to the header the user tapped rather than
              // to a branch root they were never on.
              GoRoute(
                path: 'calendar',
                name: AppRoutes.calendarName,
                builder: (_, _) => const GujaratiCalendarScreen(),
              ),
            ],
          ),
          _branch(
            path: AppRoutes.library,
            builder: (_, _) => const LibraryScreen(),
            extraRoutes: <RouteBase>[
              GoRoute(
                path: 'category/:categoryId',
                name: AppRoutes.categoryName,
                builder: (BuildContext context, GoRouterState state) => CategoryScreen(
                  categoryId: state.pathParameters['categoryId']!,
                ),
                routes: <RouteBase>[_shlokaRoute()],
              ),
              GoRoute(
                path: 'collections',
                name: AppRoutes.collectionsName,
                builder: (_, _) => const CollectionsScreen(),
              ),
              GoRoute(
                path: 'collection/:collectionId',
                name: AppRoutes.collectionName,
                builder: (BuildContext context, GoRouterState state) =>
                    CollectionDetailScreen(
                  collectionId: state.pathParameters['collectionId']!,
                ),
                routes: <RouteBase>[_shlokaRoute()],
              ),
              GoRoute(
                path: 'festivals',
                name: AppRoutes.festivalsName,
                builder: (_, _) => const FestivalsScreen(),
              ),

              GoRoute(
                path: 'pronunciation',
                name: AppRoutes.pronunciationName,
                builder: (_, _) => const PronunciationScreen(),
              ),
              GoRoute(
                path: 'kids',
                name: AppRoutes.kidsName,
                builder: (_, _) => const KidsScreen(),
                routes: <RouteBase>[
                  GoRoute(
                    path: ':contentId',
                    name: AppRoutes.kidsVerseName,
                    builder: (BuildContext context, GoRouterState state) =>
                        KidsVerseScreen(
                      contentId: state.pathParameters['contentId']!,
                    ),
                    // The reader hangs off the kids verse so "read the whole
                    // shloka" returns here rather than to the Library root.
                    routes: <RouteBase>[_shlokaRoute()],
                  ),
                ],
              ),
              GoRoute(
                path: 'festival/:festivalId',
                name: AppRoutes.festivalName,
                builder: (BuildContext context, GoRouterState state) =>
                    FestivalDetailScreen(
                  festivalId: state.pathParameters['festivalId']!,
                ),
                routes: <RouteBase>[_shlokaRoute()],
              ),

              // Scripture nests three deep — texts → work → chapter — because
              // that is the containment a reader has in their head, and it is
              // what makes the back gesture land where they expect. The reader
              // route hangs off both the work and the chapter, so "resume" from
              // a work and a tap from a verse list each return to where they
              // came from.
              GoRoute(
                path: 'scripture',
                name: AppRoutes.scriptureName,
                builder: (_, _) => const ScriptureScreen(),
                routes: <RouteBase>[
                  GoRoute(
                    path: ':workId',
                    name: AppRoutes.workName,
                    builder: (BuildContext context, GoRouterState state) => WorkScreen(
                      workId: state.pathParameters['workId']!,
                    ),
                    routes: <RouteBase>[
                      _shlokaRoute(),
                      GoRoute(
                        path: 'chapter/:chapter',
                        name: AppRoutes.chapterName,
                        builder: (BuildContext context, GoRouterState state) {
                          // A non-numeric chapter is an unresolvable deep link,
                          // not a crash: fall back to the first chapter rather
                          // than throwing inside a route builder.
                          final int number =
                              int.tryParse(state.pathParameters['chapter'] ?? '') ?? 1;
                          return ChapterScreen(
                            workId: state.pathParameters['workId']!,
                            chapterNumber: number,
                          );
                        },
                        routes: <RouteBase>[_shlokaRoute()],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          _branch(
            path: AppRoutes.videos,
            builder: (_, _) => const VideosScreen(),
            extraRoutes: <RouteBase>[
              // `saved` is a fixed segment registered before `:categoryId`, so
              // it is matched as itself rather than as a category of that name.
              GoRoute(
                path: 'saved',
                name: AppRoutes.savedVideosName,
                builder: (_, _) => const SavedVideosScreen(),
                routes: <RouteBase>[_shlokaRoute()],
              ),
              GoRoute(
                path: ':categoryId',
                name: AppRoutes.categoryVideosName,
                builder: (BuildContext context, GoRouterState state) =>
                    CategoryVideosScreen(
                  categoryId: state.pathParameters['categoryId']!,
                ),
                routes: <RouteBase>[_shlokaRoute()],
              ),
            ],
          ),
          _branch(
            path: AppRoutes.favorites,
            builder: (_, _) => const FavoritesScreen(),
          ),
          _branch(
            path: AppRoutes.settings,
            builder: (_, _) => const SettingsScreen(),
            extraRoutes: <RouteBase>[
              GoRoute(
                path: 'profile',
                name: AppRoutes.profileName,
                builder: (_, _) => const ProfileScreen(),
              ),
              GoRoute(
                path: 'about',
                name: AppRoutes.aboutName,
                builder: (_, _) => const AboutScreen(),
              ),
              GoRoute(
                path: 'downloads',
                name: AppRoutes.downloadsName,
                builder: (_, _) => const DownloadsScreen(),
              ),
              GoRoute(
                path: 'reminders',
                name: AppRoutes.remindersName,
                builder: (_, _) => const RemindersScreen(),
              ),
              GoRoute(
                path: 'stats',
                name: AppRoutes.statsName,
                builder: (_, _) => const StatsScreen(),
              ),
              GoRoute(
                path: 'personalise',
                name: AppRoutes.personaliseName,
                builder: (_, _) => const PersonaliseScreen(),
              ),

              // Admin.
              //
              // Deliberately *not* guarded by a redirect. The claim is checked
              // by every screen behind this path, and the screens say why they
              // are refusing — a redirect would bounce an admin whose token has
              // not refreshed yet back to Settings with no explanation, which is
              // the one failure mode this feature is most likely to hit.
              //
              // Note the ordering within each editor: the literal `new` segment
              // is registered before `:id`, so creating a record is never
              // matched as editing one whose id happens to be "new".
              GoRoute(
                path: 'admin',
                name: AppRoutes.adminName,
                builder: (_, _) => const AdminScreen(),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'content',
                    name: AppRoutes.adminContentName,
                    builder: (_, _) => const AdminContentListScreen(),
                    routes: <RouteBase>[
                      GoRoute(
                        path: 'new',
                        name: AppRoutes.adminContentNewName,
                        builder: (_, _) => const AdminContentEditorScreen(),
                      ),
                      GoRoute(
                        path: ':contentId',
                        name: AppRoutes.adminContentEditName,
                        builder: (BuildContext context, GoRouterState state) =>
                            AdminContentEditorScreen(
                          contentId: state.pathParameters['contentId'],
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'categories',
                    name: AppRoutes.adminCategoriesName,
                    builder: (_, _) => const AdminCategoryListScreen(),
                    routes: <RouteBase>[
                      GoRoute(
                        path: 'new',
                        name: AppRoutes.adminCategoryNewName,
                        builder: (_, _) => const AdminCategoryEditorScreen(),
                      ),
                      GoRoute(
                        path: ':categoryId',
                        name: AppRoutes.adminCategoryEditName,
                        builder: (BuildContext context, GoRouterState state) =>
                            AdminCategoryEditorScreen(
                          categoryId: state.pathParameters['categoryId'],
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'festivals',
                    name: AppRoutes.adminFestivalsName,
                    builder: (_, _) => const AdminFestivalListScreen(),
                    routes: <RouteBase>[
                      GoRoute(
                        path: 'new',
                        name: AppRoutes.adminFestivalNewName,
                        builder: (_, _) => const AdminFestivalEditorScreen(),
                      ),
                      GoRoute(
                        path: ':festivalId',
                        name: AppRoutes.adminFestivalEditName,
                        builder: (BuildContext context, GoRouterState state) =>
                            AdminFestivalEditorScreen(
                          festivalId: state.pathParameters['festivalId'],
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'import',
                    name: AppRoutes.adminImportName,
                    builder: (_, _) => const AdminImportScreen(),
                  ),
                  GoRoute(
                    path: 'audit',
                    name: AppRoutes.adminAuditName,
                    builder: (_, _) => const AdminAuditScreen(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});

/// Translates `vedamrita://shloka/<id>` into an in-app location.
///
/// Returns null for anything else, including a malformed URI with no id — a
/// deep link the app cannot resolve should fall through to the normal 404
/// rather than be guessed at.
String? _shlokaDeepLink(Uri uri) {
  // The widget now emits `vedamrita://open/home/shloka/<id>`, whose *path* is
  // already a valid route — so the common case needs no translation at all and
  // this returns null for it.
  //
  // What remains here is the older `vedamrita://shloka/<id>` form, kept because
  // a widget placed before this build is still on somebody's home screen
  // holding a pending intent with the old URI in it. Android does not rewrite
  // those; only the next widget update does.
  if (uri.scheme != 'vedamrita' || uri.host != 'shloka') return null;
  if (uri.pathSegments.isEmpty) return null;

  final String contentId = uri.pathSegments.first;
  if (contentId.isEmpty) return null;

  // Opened under the Home branch, so the back gesture lands somewhere sensible
  // rather than on an empty navigator.
  return AppRoutes.shlokaFrom(AppRoutes.home, contentId);
}

/// Builds one bottom-nav branch with the reader route attached.
StatefulShellBranch _branch({
  required String path,
  required Widget Function(BuildContext, GoRouterState) builder,
  List<RouteBase> extraRoutes = const <RouteBase>[],
}) =>
    StatefulShellBranch(
      routes: <RouteBase>[
        GoRoute(
          path: path,
          builder: builder,
          routes: <RouteBase>[_shlokaRoute(), _searchRoute(), ...extraRoutes],
        ),
      ],
    );

/// Search, shared by every branch.
///
/// Unnamed for the same reason the reader is: one name cannot be registered on
/// five branches, and every call site navigates by path through
/// [AppNavigation.openSearch].
GoRoute _searchRoute() => GoRoute(
      path: 'search',
      builder: (_, _) => const SearchScreen(),
      routes: <RouteBase>[_shlokaRoute()],
    );

/// The reader route, shared by every branch.
/// Intentionally unnamed — the same route name cannot be registered on five
/// branches, and every call site navigates by path via [AppNavigation].
GoRoute _shlokaRoute() => GoRoute(
      path: 'shloka/:contentId',
      builder: (BuildContext context, GoRouterState state) => ShlokaScreen(
        contentId: state.pathParameters['contentId']!,
      ),
    );

/// Shown for an unresolvable deep link.
class RouteNotFoundScreen extends StatelessWidget {
  const RouteNotFoundScreen({required this.location, super.key});

  final String location;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text('🕉', style: theme.textTheme.displayMedium),
                const SizedBox(height: 16),
                Text('Page not found', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text(
                  'We could not find "$location".',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => context.go(AppRoutes.home),
                  child: const Text('Go Home'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Navigation helpers used across features.
extension AppNavigation on BuildContext {
  /// Opens the reader, staying inside the branch the user is currently in.
  void openShloka(String contentId) {
    final String location = GoRouterState.of(this).uri.path;

    // Find which branch we are under so the reader pushes onto that branch's
    // navigator instead of jumping the user to Home.
    final String branch = AppRoutes.branches.firstWhere(
      (String b) => location == b || location.startsWith('$b/'),
      orElse: () => AppRoutes.home,
    );

    // Push relative to the deepest matched location, so a shloka opened from a
    // category screen returns to that category rather than the Library root.
    String base = location.startsWith('$branch/') ? location : branch;

    // ...but never nest a reader inside a reader. Opening a related shloka from
    // the reader must replace it, not build `/home/shloka/a/shloka/b`, which
    // matches no route and would land on the 404 screen.
    final int nested = base.indexOf('/shloka/');
    if (nested != -1) {
      base = base.substring(0, nested);
      pushReplacement('$base/shloka/$contentId');
      return;
    }

    push('$base/shloka/$contentId');
  }

  void openCategory(String categoryId) => push(AppRoutes.category(categoryId));

  /// Opens search without leaving the current branch, so closing it returns to
  /// the screen it was opened from rather than to Home.
  void openSearch() {
    final String location = GoRouterState.of(this).uri.path;

    final String branch = AppRoutes.branches.firstWhere(
      (String b) => location == b || location.startsWith('$b/'),
      orElse: () => AppRoutes.home,
    );

    // Never stack a second search on top of one already open.
    if (location.endsWith('/search')) return;
    push(AppRoutes.searchFrom(branch));
  }
}
