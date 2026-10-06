import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/helpers/formatters.dart';
import '../../core/helpers/greeting_helper.dart';
import '../../core/l10n/gujarati_calendar.dart';
import '../../core/router/app_router.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/content_tile.dart';
import '../../shared/models/app_settings.dart';
import '../../shared/models/category_model.dart';
import '../../shared/models/collection_model.dart';
import '../../shared/models/content_model.dart';
import '../../shared/models/festival_model.dart';
import '../../shared/models/panchang_model.dart';
import '../../shared/models/reading_history_model.dart';
import '../../shared/providers/collection_providers.dart';
import '../../shared/providers/content_providers.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/favorites_providers.dart';
import '../../shared/providers/festival_providers.dart';
import '../../shared/providers/panchang_providers.dart';
import '../../shared/providers/settings_providers.dart';
import '../../shared/repositories/seed_data_source.dart';
import '../festivals/festival_widgets.dart';
import '../shell/app_shell.dart';

/// The Home screen.
///
/// A fixed composition rather than a stack of interchangeable rails: the day
/// and its verse lead and get the space, everything after is progressively
/// quieter. Sections can be switched off in Personalise but not reordered —
/// the order is what gives the page its shape.
///
/// Each section is a separate `ConsumerWidget` watching only what it needs, so
/// today's verse resolving does not rebuild the deity grid. Sections with
/// nothing to show render nothing.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<HomeSection> visible = ref.watch(homeSectionsProvider);
    bool on(HomeSection section) => visible.contains(section);

    final List<Widget> sections = <Widget>[
      const _Masthead(),
      if (on(HomeSection.festivals)) const _FestivalToday(),
      if (on(HomeSection.todaysShloka)) const _TodaysVerse(),
      if (on(HomeSection.continueReading)) const _ContinueReading(),
      if (on(HomeSection.categories)) const _DeityGrid(),
      if (on(HomeSection.festivals)) const _ComingUp(),
      if (on(HomeSection.frequentlyRead)) const _YourVerses(),
      if (on(HomeSection.collections)) const _Collections(),
      if (on(HomeSection.dailyQuote)) const _ThoughtForToday(),
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.saffron,
          onRefresh: () => refreshContent(ref),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: <Widget>[
              for (final Widget section in sections)
                SliverToBoxAdapter(
                  // Full width inside the reading measure: [ReadingWidth]
                  // centres, so a section narrower than the screen would
                  // otherwise drift off the left edge the others share.
                  child: ReadingWidth(
                    child: SizedBox(width: double.infinity, child: section),
                  ),
                ),
              SliverPadding(padding: shellScrollPadding(context)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared pieces
// ---------------------------------------------------------------------------

/// A section heading: the title in the display serif, with an optional link.
///
/// No explanatory subtitle and no all-caps label. What a section is should be
/// obvious from what is in it; a grey line restating it is filler.
class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.huge,
          AppSpacing.pageH,
          AppSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: Text(
                title,
                style: AppTypography.display(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: context.colors.onSurface,
                  height: 1.1,
                ),
              ),
            ),
            if (action != null && onAction != null)
              GestureDetector(
                onTap: onAction,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.only(left: AppSpacing.lg, bottom: 2),
                  child: Text(
                    '$action →',
                    style: AppTypography.ui(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent(context.brightness),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// A plain text link, used where a button would be louder than the action.
class _TextLink extends StatelessWidget {
  const _TextLink({required this.label, required this.onTap, this.icon});

  final String label;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final Color color = AppColors.accent(context.brightness);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 16, color: color),
              const SizedBox(width: AppSpacing.xs + 2),
            ],
            Text(
              label,
              style: AppTypography.ui(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Masthead
// ---------------------------------------------------------------------------

/// The top of the page: the name, the greeting, and the date in both
/// reckonings — the comparison a reader of this app actually opens it for.
class _Masthead extends ConsumerWidget {
  const _Masthead();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime now = DateTime.now();
    final Greeting greeting = GreetingHelper.of(now);
    final PanchangDay? today = ref.watch(todayPanchangProvider).value;
    final Color muted = context.colors.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageH,
        AppSpacing.md,
        AppSpacing.pageH - AppSpacing.sm,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Vedamrita',
                  style: AppTypography.display(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accent(context.brightness),
                  ),
                ),
              ),
              IconButton(
                onPressed: () => context.push(AppRoutes.calendar),
                tooltip: 'Gujarati calendar',
                icon: Icon(Icons.calendar_month_outlined, size: 22, color: muted),
              ),
              IconButton(
                onPressed: () => context.go(AppRoutes.profile),
                tooltip: 'Profile',
                icon: Icon(Icons.person_outline_rounded, size: 23, color: muted),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  greeting.sanskrit,
                  style: AppTypography.sanskrit(
                    scale: 1,
                    baseSize: 30,
                    color: context.colors.onSurface,
                  ).copyWith(height: 1.4),
                ),
                const SizedBox(height: AppSpacing.md),
                // The date line. Tapping it opens the calendar it summarises.
                GestureDetector(
                  onTap: () => context.push(AppRoutes.calendar),
                  behavior: HitTestBehavior.opaque,
                  child: Text.rich(
                    TextSpan(
                      children: <InlineSpan>[
                        TextSpan(text: Formatters.longDate(now)),
                        if (today != null) ...<InlineSpan>[
                          const TextSpan(text: '   ·   '),
                          TextSpan(
                            text: today.gujaratiLabel,
                            style: AppTypography.gujarati(
                              scale: 1,
                              baseSize: 14,
                              color: AppColors.accent(context.brightness),
                            ).copyWith(fontWeight: FontWeight.w600),
                          ),
                          TextSpan(
                            text: '  વિ.સં. ${gujaratiNumerals(today.gujaratiSamvat)}',
                            style: AppTypography.gujarati(
                              scale: 1,
                              baseSize: 12.5,
                              color: muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                    style: AppTypography.ui(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: muted,
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Festival today
// ---------------------------------------------------------------------------

/// The banner for a festival being observed today. On the morning of
/// Janmashtami this is the most timely thing the app knows.
class _FestivalToday extends ConsumerWidget {
  const _FestivalToday();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final FestivalOccurrence? live = ref.watch(currentFestivalProvider).value;
    if (live == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: FestivalTodayBanner(occurrence: live, today: ref.watch(todayProvider)),
    );
  }
}

// ---------------------------------------------------------------------------
// Today's verse
// ---------------------------------------------------------------------------

/// Today's verse — the one thing on this page worth reading, so it gets the
/// width, the size and the whitespace. No box around it.
class _TodaysVerse extends ConsumerWidget {
  const _TodaysVerse();

  Future<void> _openRandom(BuildContext context, WidgetRef ref) async {
    final ContentModel? content =
        await ref.read(contentRepositoryProvider).getRandomShloka();
    if (content == null || !context.mounted) return;
    context.openShloka(content.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<ContentModel?> shloka = ref.watch(todaysShlokaProvider);

    return shloka.when(
      loading: () => const Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.xxxl,
          AppSpacing.pageH,
          0,
        ),
        child: AppSkeleton(height: 200, radius: AppRadius.sm),
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (ContentModel? content) {
        if (content == null) return const SizedBox.shrink();

        final Color accent = AppColors.accent(context.brightness);

        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageH,
            AppSpacing.xxxl,
            AppSpacing.pageH,
            0,
          ),
          child: Container(
            padding: const EdgeInsets.only(left: AppSpacing.lg + 2),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: accent, width: 3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  "Today's verse",
                  style: AppTypography.ui(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                GestureDetector(
                  onTap: () => context.openShloka(content.id),
                  behavior: HitTestBehavior.opaque,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        content.translations.sanskrit.trim(),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.sanskrit(
                          scale: 1,
                          baseSize: 22,
                          color: context.colors.onSurface,
                        ).copyWith(height: 1.75),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        content.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.display(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: context.colors.onSurface,
                          height: 1.3,
                        ),
                      ),
                      Text(
                        content.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xl,
                  children: <Widget>[
                    _TextLink(
                      label: 'Read',
                      icon: Icons.menu_book_outlined,
                      onTap: () => context.openShloka(content.id),
                    ),
                    _TextLink(
                      label: 'Another verse',
                      icon: Icons.shuffle_rounded,
                      onTap: () => _openRandom(context, ref),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ).appear();
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Continue reading
// ---------------------------------------------------------------------------

/// One line, not a card: where the reader left off and how far through.
class _ContinueReading extends ConsumerWidget {
  const _ContinueReading();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ReadingHistoryEntry? entry = ref.watch(continueReadingProvider);
    if (entry == null) return const SizedBox.shrink();

    final Color rule = AppColors.rule(context.brightness);
    final Color accent = AppColors.accent(context.brightness);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageH,
        AppSpacing.xxxl,
        AppSpacing.pageH,
        0,
      ),
      child: PressableRow(
        onTap: () => context.openShloka(entry.contentId),
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: rule), bottom: BorderSide(color: rule)),
          ),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md + 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: <InlineSpan>[
                          TextSpan(
                            text: 'Continue  ',
                            style: AppTypography.ui(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                          TextSpan(
                            text: entry.title,
                            style: AppTypography.display(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: context.colors.onSurface,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    // A verse opened but not yet scrolled reads as "0%", which
                    // looks broken; when it was read says more.
                    entry.progress >= 0.01
                        ? '${(entry.progress * 100).round()}%'
                        : Formatters.relativeDate(entry.lastReadAt),
                    style: AppTypography.ui(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Icon(Icons.chevron_right_rounded, size: 20, color: accent),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              // Fills to where the reader stopped rather than appearing there.
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: entry.progress.clamp(0.02, 1.0)),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (BuildContext context, double value, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(1),
                  child: LinearProgressIndicator(
                    value: value,
                    minHeight: 2,
                    backgroundColor: rule,
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Deities
// ---------------------------------------------------------------------------

/// The deities as a grid of their artwork — the pictures carry the page here,
/// so there is no emoji, glow or count laid over them, just the name.
///
/// The reader's chosen deity, when set, comes first.
class _DeityGrid extends ConsumerWidget {
  const _DeityGrid();

  static const int _shown = 6;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<CategoryModel>> featured = ref.watch(featuredCategoriesProvider);
    final List<CategoryModel> all =
        ref.watch(categoriesProvider).value ?? const <CategoryModel>[];
    final String? favouriteId = ref.watch(favouriteDeityIdProvider);

    return featured.when(
      loading: () => const Padding(
        padding: EdgeInsets.fromLTRB(AppSpacing.pageH, AppSpacing.huge, AppSpacing.pageH, 0),
        child: AppSkeleton(height: 320, radius: AppRadius.lg),
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (List<CategoryModel> list) {
        if (list.isEmpty) return const SizedBox.shrink();

        final CategoryModel? favourite = favouriteId == null
            ? null
            : all.where((CategoryModel c) => c.id == favouriteId).firstOrNull;
        final List<CategoryModel> shown = <CategoryModel>[
          ?favourite,
          ...list.where((CategoryModel c) => c.id != favouriteId),
        ].take(_shown).toList(growable: false);

        final int columns = MediaQuery.sizeOf(context).width >= AppBreakpoints.phone ? 3 : 2;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _Heading(
              'Deities',
              action: 'All',
              onAction: () => context.go(AppRoutes.library),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: AppSpacing.md,
                  crossAxisSpacing: AppSpacing.md,
                  childAspectRatio: 0.8,
                ),
                itemCount: shown.length,
                itemBuilder: (BuildContext context, int index) =>
                    _DeityTile(category: shown[index]),
              ),
            ),
          ],
        ).appear();
      },
    );
  }
}

class _DeityTile extends StatelessWidget {
  const _DeityTile({required this.category});

  final CategoryModel category;

  @override
  Widget build(BuildContext context) {
    final String? art = AppColors.artFor(category.id);

    return PressableScale(
      onTap: () => context.openCategory(category.id),
      borderRadius: AppRadius.card,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          // Beneath the artwork: what a category without a picture shows, and
          // what shows while the image decodes.
          gradient: AppColors.heroGradient(category.id),
          borderRadius: AppRadius.card,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (art != null) ...<Widget>[
              // Flies into the category screen's header, so opening a deity
              // reads as the picture opening up rather than a page swap.
              Hero(
                tag: deityArtHeroTag(category.id),
                child: Image.asset(
                  art,
                  fit: BoxFit.cover,
                  // Devotional art puts the face in the upper half.
                  alignment: Alignment.topCenter,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(gradient: AppColors.artScrim),
              ),
            ],
            Positioned(
              left: AppSpacing.md + 2,
              right: AppSpacing.md + 2,
              bottom: AppSpacing.md,
              child: Text(
                category.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.display(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  height: 1.15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Coming up
// ---------------------------------------------------------------------------

/// Festivals in the coming weeks, as dated lines in an almanac rather than a
/// rail of gradient cards. Renders nothing for most of the year.
class _ComingUp extends ConsumerWidget {
  const _ComingUp();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    final List<FestivalOccurrence> upcoming =
        ref.watch(homeFestivalsProvider).value ?? const <FestivalOccurrence>[];
    final String? liveId = ref.watch(currentFestivalProvider).value?.festival.id;

    // The banner already covers the one being observed today.
    final List<FestivalOccurrence> rows = upcoming
        .where((FestivalOccurrence o) => o.festival.id != liveId)
        .take(4)
        .toList(growable: false);
    if (rows.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _Heading(
          'Coming up',
          action: 'Calendar',
          onAction: () => context.push(AppRoutes.festivals),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
          child: Column(
            children: <Widget>[
              for (int i = 0; i < rows.length; i++)
                _FestivalRow(
                  occurrence: rows[i],
                  today: today,
                  showRule: i < rows.length - 1,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FestivalRow extends StatelessWidget {
  const _FestivalRow({
    required this.occurrence,
    required this.today,
    required this.showRule,
  });

  final FestivalOccurrence occurrence;
  final DateTime today;
  final bool showRule;

  String get _when {
    if (occurrence.isOngoing(today)) return 'Now';
    final int days = occurrence.daysUntil(today);
    return switch (days) {
      0 => 'Today',
      1 => 'Tomorrow',
      _ => 'In $days days',
    };
  }

  @override
  Widget build(BuildContext context) {
    final Color accent = AppColors.accent(context.brightness);

    return PressableRow(
      onTap: () => context.push(AppRoutes.festival(occurrence.festival.id)),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md + 2),
        decoration: showRule
            ? BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: AppColors.rule(context.brightness)),
                ),
              )
            : null,
        child: Row(
          children: <Widget>[
            // The date as a printed calendar sets it: the day large, the month
            // small beneath.
            SizedBox(
              width: 48,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${occurrence.start.day}',
                    style: AppTypography.display(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: accent,
                      height: 1,
                    ),
                  ),
                  Text(
                    Formatters.shortMonth(occurrence.start),
                    style: AppTypography.ui(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Text(
                occurrence.festival.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.display(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: context.colors.onSurface,
                ),
              ),
            ),
            Text(_when, style: context.text.bodySmall),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Your verses
// ---------------------------------------------------------------------------

/// One list of verses, where there used to be three overlapping ones.
///
/// What this reader keeps reopening, when there is enough history to say;
/// otherwise the verses people return to most. Labelled for which it is — a
/// list derived from local history must not be called "popular".
class _YourVerses extends ConsumerWidget {
  const _YourVerses();

  static const int _shown = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<ContentModel> frequent =
        ref.watch(frequentlyReadProvider).value ?? const <ContentModel>[];
    final bool personal = frequent.isNotEmpty;
    final List<ContentModel> list = personal
        ? frequent
        : ref.watch(popularContentProvider).value ?? const <ContentModel>[];

    if (list.isEmpty) return const SizedBox.shrink();
    final List<ContentModel> shown = list.take(_shown).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _Heading(
          personal ? 'You return to' : 'Most read',
          action: personal ? 'Favorites' : null,
          onAction: personal ? () => context.go(AppRoutes.favorites) : null,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
          child: Column(
            children: <Widget>[
              for (int i = 0; i < shown.length; i++)
                ContentTile(
                  content: shown[i],
                  showRule: i < shown.length - 1,
                  onTap: () => context.openShloka(shown[i].id),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Collections
// ---------------------------------------------------------------------------

class _Collections extends ConsumerWidget {
  const _Collections();

  static const int _shown = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<CollectionModel> list =
        ref.watch(featuredCollectionsProvider).value ?? const <CollectionModel>[];
    if (list.isEmpty) return const SizedBox.shrink();
    final List<CollectionModel> shown = list.take(_shown).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _Heading(
          'Collections',
          action: 'All',
          onAction: () => context.push(AppRoutes.collections),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
          child: Column(
            children: <Widget>[
              for (int i = 0; i < shown.length; i++)
                _CollectionRow(collection: shown[i], showRule: i < shown.length - 1),
            ],
          ),
        ),
      ],
    );
  }
}

class _CollectionRow extends StatelessWidget {
  const _CollectionRow({required this.collection, required this.showRule});

  final CollectionModel collection;
  final bool showRule;

  @override
  Widget build(BuildContext context) => PressableRow(
        onTap: () => context.push(AppRoutes.collection(collection.id)),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md + 2),
          decoration: showRule
              ? BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: AppColors.rule(context.brightness)),
                  ),
                )
              : null,
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      collection.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.display(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: context.colors.onSurface,
                        height: 1.25,
                      ),
                    ),
                    if (collection.subtitle.isNotEmpty)
                      Text(
                        collection.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Text(
                '${collection.contentIds.length}',
                style: AppTypography.display(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
}

// ---------------------------------------------------------------------------
// Thought for today
// ---------------------------------------------------------------------------

/// The close of the page: a short verse set centred, with nothing around it.
class _ThoughtForToday extends ConsumerWidget {
  const _ThoughtForToday();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DailyQuote? value = ref.watch(dailyQuoteProvider).value;
    if (value == null) return const SizedBox.shrink();

    final AppLanguage language = ref.watch(preferredLanguageProvider);
    final double scale = ref.watch(fontScaleProvider);
    final String meaning = language == AppLanguage.gujarati ? value.gujarati : value.hindi;
    final Color muted = context.colors.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageH + AppSpacing.lg,
        AppSpacing.huge + AppSpacing.lg,
        AppSpacing.pageH + AppSpacing.lg,
        AppSpacing.xl,
      ),
      child: Column(
        children: <Widget>[
          Text(
            '॥',
            style: AppTypography.sanskrit(
              scale: 1,
              baseSize: 22,
              color: AppColors.accent(context.brightness),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SelectableText(
            value.text,
            textAlign: TextAlign.center,
            style: AppTypography.sanskrit(
              scale: scale,
              baseSize: 19,
              color: context.colors.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SelectableText(
            meaning,
            textAlign: TextAlign.center,
            style: language == AppLanguage.gujarati
                ? AppTypography.gujarati(scale: scale, baseSize: 14.5, color: muted)
                : AppTypography.hindi(scale: scale, baseSize: 14.5, color: muted),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            value.source,
            textAlign: TextAlign.center,
            style: AppTypography.display(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: muted,
            ).copyWith(fontStyle: FontStyle.italic),
          ),
        ],
      ),
    );
  }
}
