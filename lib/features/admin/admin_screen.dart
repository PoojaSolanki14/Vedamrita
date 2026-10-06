import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/helpers/formatters.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../shared/models/admin_models.dart';
import '../../shared/providers/admin_providers.dart';
import '../../shared/providers/core_providers.dart';
import '../settings/settings_widgets.dart';
import 'admin_widgets.dart';

/// The admin hub.
///
/// Two jobs, and the first matters more than it looks: this screen has to be
/// honest about *why* editing is or is not available. An admin panel that says
/// nothing when a claim has not propagated, or when the build has no Firebase
/// project, sends whoever is looking at it to go and check the wrong thing —
/// usually the rules, usually for an hour.
class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});

  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> {
  /// Incremented to force a genuinely fresh claim check rather than a cached
  /// one — see [adminRefreshProvider].
  int _refreshNonce = 0;
  bool _refreshing = false;

  Future<void> _refreshClaim() async {
    setState(() {
      _refreshing = true;
      _refreshNonce += 1;
    });

    final AdminSession session =
        await ref.read(adminRefreshProvider(_refreshNonce).future);

    // The forced check is the authoritative one; fold it back into the session
    // every other screen reads so a newly granted claim lights up Settings too.
    ref.invalidate(adminSessionProvider);

    if (!mounted) return;
    setState(() => _refreshing = false);

    context.showSnack(
      session.isAdmin
          ? 'Admin access confirmed.'
          : 'Still no admin claim on this account.',
      icon: session.isAdmin ? Icons.verified_rounded : Icons.info_outline_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<AdminSession> session = ref.watch(adminSessionProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Content admin')),
      body: session.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace stack) => _Gate(
          session: const AdminSession.denied(AdminGate.unknown),
          onRefresh: _refreshClaim,
          refreshing: _refreshing,
        ),
        data: (AdminSession session) => session.isAdmin
            ? _Hub(session: session, onRefresh: _refreshClaim, refreshing: _refreshing)
            : _Gate(session: session, onRefresh: _refreshClaim, refreshing: _refreshing),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Denied
// ---------------------------------------------------------------------------

/// Shown when the claim is absent, with the reason spelled out.
///
/// The refresh button is offered even for [AdminGate.signedOut] and
/// [AdminGate.noFirebase], where it cannot possibly help. That is deliberate:
/// hiding it would make the two states differ by one control as well as by
/// their text, and someone who taps it learns immediately that the problem is
/// elsewhere. A dead end that says why is better than a screen that looks
/// broken.
class _Gate extends StatelessWidget {
  const _Gate({
    required this.session,
    required this.onRefresh,
    required this.refreshing,
  });

  final AdminSession session;
  final VoidCallback onRefresh;
  final bool refreshing;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.pageH),
      children: <Widget>[
        const SizedBox(height: AppSpacing.xxl),
        Center(
          child: Icon(
            Icons.lock_outline_rounded,
            size: 56,
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          'Editing is not available',
          textAlign: TextAlign.center,
          style: context.text.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          session.gate.explanation,
          textAlign: TextAlign.center,
          style: context.text.bodyMedium,
        ),
        if (session.email != null) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          Center(child: AdminIdChip(session.email!)),
        ],
        const SizedBox(height: AppSpacing.xxl),

        if (session.gate == AdminGate.noClaim)
          const AdminNotice(
            icon: Icons.key_outlined,
            message:
                'Grant it server-side with the Admin SDK:\n\n'
                'admin.auth().setCustomUserClaims(uid, { admin: true })\n\n'
                'Then refresh below. The claim is carried in the ID token, so it '
                'only appears once that token is reissued — which is why this '
                'screen can keep saying no for up to an hour after the grant.',
          ),

        if (session.gate == AdminGate.noFirebase)
          const AdminNotice(
            icon: Icons.cloud_off_rounded,
            message:
                'Run `flutterfire configure` and pass the generated options to '
                'FirebaseService.init() in lib/main.dart. Until then the app '
                'reads entirely from its bundled content, which is a supported '
                'way to run it — just not one with anything to administer.',
          ),

        const SizedBox(height: AppSpacing.xl),
        FilledButton.icon(
          onPressed: refreshing ? null : onRefresh,
          icon: refreshing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh_rounded),
          label: Text(refreshing ? 'Checking…' : 'Refresh my access'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Granted
// ---------------------------------------------------------------------------

class _Hub extends ConsumerWidget {
  const _Hub({
    required this.session,
    required this.onRefresh,
    required this.refreshing,
  });

  final AdminSession session;
  final VoidCallback onRefresh;
  final bool refreshing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool offline = ref.watch(isOfflineProvider);

    return ListView(
      padding: EdgeInsets.zero,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageH,
            AppSpacing.lg,
            AppSpacing.pageH,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // The one thing this screen must never be coy about. Everything
              // below writes straight to the collection every device reads.
              const AdminNotice(
                icon: Icons.public_rounded,
                tint: AppColors.warning,
                message:
                    'Saving publishes. There is no draft state — an edit here is '
                    'live to every reader as soon as their app refreshes. '
                    'Anything that shipped in the app binary can be reverted '
                    'back to it in one tap.',
              ),
              if (offline) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                const AdminNotice(
                  icon: Icons.cloud_off_rounded,
                  message:
                      'You are offline. The lists below still read from this '
                      'device, but nothing can be saved and the Bundled/Edited '
                      'labels may be out of date.',
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      session.checkedAt == null
                          ? 'Signed in as ${session.email ?? 'an admin'}'
                          : 'Signed in as ${session.email ?? 'an admin'} · access '
                              'checked ${Formatters.relativeDate(session.checkedAt!).toLowerCase()}',
                      style: context.text.labelSmall,
                    ),
                  ),
                  TextButton(
                    onPressed: refreshing ? null : onRefresh,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Refresh'),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SettingsSectionTitle('Library'),
        SettingsGroup(
          children: <Widget>[
            SettingsTile(
              icon: Icons.menu_book_outlined,
              title: 'Shlokas',
              subtitle: _countLabel(
                ref.watch(adminContentProvider).value?.length,
                'shloka',
                'shlokas',
              ),
              onTap: () => context.go(AppRoutes.adminContent),
            ),
            SettingsTile(
              icon: Icons.category_outlined,
              title: 'Categories',
              subtitle: _countLabel(
                ref.watch(adminCategoriesProvider).value?.length,
                'category',
                'categories',
              ),
              onTap: () => context.go(AppRoutes.adminCategories),
            ),
            SettingsTile(
              icon: Icons.celebration_outlined,
              title: 'Festivals',
              subtitle: _festivalSubtitle(ref),
              onTap: () => context.go(AppRoutes.adminFestivals),
            ),
          ],
        ),

        const SettingsSectionTitle('Project'),
        SettingsGroup(
          children: <Widget>[
            SettingsTile(
              icon: Icons.cloud_upload_outlined,
              title: 'Import bundled data',
              subtitle: 'Push the app\'s built-in library into a fresh Firestore '
                  'project. Never overwrites.',
              onTap: () => context.go(AppRoutes.adminImport),
            ),
            SettingsTile(
              icon: Icons.history_rounded,
              title: 'Change log',
              subtitle: 'Who edited what, and when',
              onTap: () => context.go(AppRoutes.adminAudit),
            ),
          ],
        ),

        const SizedBox(height: AppSpacing.xxl),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
          child: Text(
            'Scripture works — the Gita, the Upanishads — are not editable here. '
            'Seven hundred verses is a bulk-authoring job, not a form: they are '
            'added as JSON under assets/data/scripture/ with a row in the index, '
            'and the tests check the two agree.',
            style: context.text.labelSmall,
          ),
        ),
        const SizedBox(height: AppSpacing.huge),
      ],
    );
  }

  static String _countLabel(int? count, String singular, String plural) =>
      count == null ? 'Loading…' : '$count ${count == 1 ? singular : plural}';

  /// Leads with the year the calendar runs out, because that is the fact that
  /// makes this screen worth opening at all.
  static String _festivalSubtitle(WidgetRef ref) {
    final Set<int>? years = ref.watch(adminCalendarYearsProvider).value;
    final int? count = ref.watch(adminFestivalsProvider).value?.length;
    if (years == null || count == null) return 'Loading…';
    if (years.isEmpty) return '$count festivals · no dates';

    final int last = years.reduce((int a, int b) => a > b ? a : b);
    final int thisYear = DateTime.now().year;
    final String horizon = last < thisYear
        ? 'dates ran out in $last'
        : 'dated through $last';
    return '$count festivals · $horizon';
  }
}
