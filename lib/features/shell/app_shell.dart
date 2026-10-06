import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/router/app_router.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/widget_service.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/content_model.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/festival_providers.dart';
import '../../shared/providers/notification_providers.dart';
import '../../shared/providers/settings_providers.dart';
import 'mini_player.dart';

/// The persistent frame around the five bottom-nav branches.
///
/// Holds three things that must survive tab switches: the navigation bar, the
/// offline banner, and the mini audio player. Putting the player here rather
/// than on each screen is what lets a recitation keep playing while the user
/// browses to another category.
///
/// It is also where notification taps are turned into navigation — this is the
/// first widget guaranteed to be mounted whenever the app is usable.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with WidgetsBindingObserver {
  /// Icons only. The labels come from [Strings] at build time, because they
  /// change with the reader's language and a const list cannot.
  static const List<_Destination> _destinations = <_Destination>[
    _Destination(Icons.home_outlined, Icons.home_rounded),
    _Destination(Icons.auto_stories_outlined, Icons.auto_stories_rounded),
    _Destination(Icons.play_circle_outline_rounded, Icons.play_circle_rounded),
    _Destination(Icons.favorite_outline_rounded, Icons.favorite_rounded),
    _Destination(Icons.settings_outlined, Icons.settings_rounded),
  ];

  StreamSubscription<String>? _notificationTaps;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final NotificationService notifications = ref.read(notificationServiceProvider);
    _notificationTaps = notifications.onNotificationTap.listen(_handlePayload);

    // A cold start delivers the tap before anything is listening, so the
    // payload is stashed by the service and replayed here once the UI exists.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final String? launch = notifications.consumeLaunchPayload();
      if (launch != null) _handlePayload(launch);

      // Seed the widget on first launch, so it stops saying "open the app" as
      // soon as the app has in fact been opened.
      unawaited(_refreshWidget());
    });

    // Note: a widget *tap* is not handled here. The launch intent carries
    // `vedamrita://shloka/<id>` as its data, which Flutter hands straight to
    // the router — see `_shlokaDeepLink` in app_router.dart. Listening for it
    // here as well would navigate twice for one tap.
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationTaps?.cancel();
    super.dispose();
  }

  /// Re-reads the calendar day when the app comes back to the foreground.
  ///
  /// Phones are rarely closed — an app left in the background overnight resumes
  /// with yesterday's date cached, which would have the festival countdown say
  /// "Tomorrow" on the actual morning of Diwali. Cheap to invalidate, and the
  /// only moment it can go wrong.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    ref.invalidate(todayProvider);

    // The home screen widget is the same problem one layer out: it renders text
    // this app stored, so a device left overnight shows yesterday's verse until
    // something pushes a new one. Resume is that moment. The service skips the
    // write when the verse has not actually changed.
    unawaited(_refreshWidget());
  }

  /// Pushes today's shloka to the home screen widget.
  Future<void> _refreshWidget() async {
    final ContentModel? shloka =
        await ref.read(contentRepositoryProvider).getTodaysShloka();
    if (shloka == null) return;

    await WidgetService.instance.update(
      shloka,
      language: ref.read(settingsProvider).preferredLanguage,
    );
  }

  /// Turns a notification payload into navigation.
  ///
  /// Every notification lands on the thing it was about rather than just
  /// raising the app: a daily reminder opens today's shloka, a festival
  /// reminder opens that festival. Dropping the user on Home and making them
  /// find it would waste the tap.
  Future<void> _handlePayload(String payload) async {
    if (payload.startsWith('festival:')) {
      final String festivalId = payload.substring('festival:'.length);
      if (!mounted || festivalId.isEmpty) return;
      // The returned future completes when the pushed route pops, which is not
      // something this handler waits for.
      unawaited(context.push(AppRoutes.festival(festivalId)));
      return;
    }

    if (!payload.startsWith('reminder:')) return;

    final ContentModel? shloka =
        await ref.read(contentRepositoryProvider).getTodaysShloka();

    if (!mounted || shloka == null) return;
    context.openShloka(shloka.id);
  }

  void _onTap(int index) {
    HapticFeedback.selectionClick();
    widget.navigationShell.goBranch(
      index,
      // Tapping the already-active tab pops that branch back to its root —
      // the behaviour users expect from every major app.
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isOffline = ref.watch(isOfflineProvider);
    final Strings strings = ref.watch(stringsProvider);

    final List<String> labels = <String>[
      strings.navHome,
      strings.navLibrary,
      strings.navWatch,
      strings.navFavorites,
      strings.navSettings,
    ];

    return Scaffold(
      body: Column(
        children: <Widget>[
          if (isOffline) ...<Widget>[
            const SafeArea(bottom: false, child: OfflineBanner()),
            // The banner's SafeArea only consumes the status-bar inset for its
            // own subtree, not for its sibling. Without stripping it here the
            // branch screens — which each apply their own SafeArea — would add
            // a *second* status-bar-sized gap directly under the banner.
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: _BranchFade(
                  index: widget.navigationShell.currentIndex,
                  child: widget.navigationShell,
                ),
              ),
            ),
          ] else
            Expanded(
              child: _BranchFade(
                index: widget.navigationShell.currentIndex,
                child: widget.navigationShell,
              ),
            ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const MiniPlayer(),
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: context.colors.outline)),
            ),
            child: NavigationBar(
              selectedIndex: widget.navigationShell.currentIndex,
              onDestinationSelected: _onTap,
              destinations: <Widget>[
                for (int i = 0; i < _destinations.length; i++)
                  NavigationDestination(
                    icon: Icon(_destinations[i].icon),
                    selectedIcon: Icon(_destinations[i].selectedIcon),
                    label: labels[i],
                    tooltip: labels[i],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Destination {
  const _Destination(this.icon, this.selectedIcon);

  final IconData icon;
  final IconData selectedIcon;
}

/// A short fade-and-rise whenever the bottom-nav tab changes.
///
/// Replays an animation on the *same* child rather than swapping children, as
/// an [AnimatedSwitcher] would: the navigation shell holds every branch's
/// state, and remounting it would throw away each tab's scroll position.
class _BranchFade extends StatefulWidget {
  const _BranchFade({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_BranchFade> createState() => _BranchFadeState();
}

class _BranchFadeState extends State<_BranchFade> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );

  late final Animation<double> _curve =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);

  late final Animation<Offset> _offset = Tween<Offset>(
    begin: const Offset(0, 0.012),
    end: Offset.zero,
  ).animate(_curve);

  @override
  void didUpdateWidget(_BranchFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _curve,
        child: SlideTransition(position: _offset, child: widget.child),
      );
}

/// Standard bottom padding for scrollables inside the shell, so the last item
/// clears both the navigation bar and the mini player.
EdgeInsets shellScrollPadding(BuildContext context) => EdgeInsets.only(
      bottom: AppSpacing.bottomNavClearance + context.bottomInset,
    );
