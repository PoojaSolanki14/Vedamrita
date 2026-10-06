import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/helpers/formatters.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/sync_state.dart';
import '../../shared/models/user_model.dart';
import '../../shared/providers/auth_providers.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/favorites_providers.dart';
import '../../shared/providers/sync_providers.dart';
import '../../shared/utils/result.dart';
import '../settings/settings_widgets.dart';

/// Profile and reading statistics.
///
/// Statistics are framed as encouragement, never as a streak the user can
/// break. A spiritual reading app that guilt-trips someone for missing a day
/// has misunderstood what it is for — so there is no streak counter here, only
/// cumulative totals that can never go down.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Your favorites and reading history stay saved in the cloud and will '
          'come back when you sign in again.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    await ref.read(authControllerProvider.notifier).signOut();
    if (context.mounted) context.showSnack('Signed out');
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'This permanently deletes your account and everything synced to it. '
          'This cannot be undone.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              'Delete',
              style: TextStyle(color: context.colors.error),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    final Result<void> result =
        await ref.read(authControllerProvider.notifier).deleteAccount();
    if (!context.mounted) return;

    result.when(
      success: (_) {
        context.showSnack('Your account has been deleted');
        context.go(AppRoutes.home);
      },
      failure: (AppFailure failure) => context.showSnack(failure.message),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppUser user = ref.watch(currentUserProvider);
    final ReadingStats stats = ref.watch(readingStatsProvider);
    final bool canSignIn = ref.watch(authRepositoryProvider).canSignIn;
    final DateTime? since = ref.watch(settingsRepositoryProvider).firstLaunchAt;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: SafeArea(
        top: false,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.only(bottom: AppSpacing.huge),
          children: <Widget>[
            // ---- Identity ----
            Padding(
              padding: const EdgeInsets.all(AppSpacing.pageH),
              child: Column(
                children: <Widget>[
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: <Color>[AppColors.saffron, AppColors.gold],
                      ),
                      shape: BoxShape.circle,
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: AppColors.saffron.withValues(alpha: 0.32),
                          blurRadius: 26,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    alignment: Alignment.center,
                    child: user.photoUrl != null && user.photoUrl!.isNotEmpty
                        ? Image.network(
                            user.photoUrl!,
                            width: 88,
                            height: 88,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => _Monogram(user: user),
                          )
                        : _Monogram(user: user),
                  ).animate().scale(
                        begin: const Offset(0.8, 0.8),
                        end: const Offset(1, 1),
                        duration: 380.ms,
                        curve: Curves.easeOutBack,
                      ),

                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    user.name,
                    style: AppTypography.display(
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      color: context.colors.onSurface,
                    ),
                  ),
                  if (user.email != null)
                    Text(user.email!, style: context.text.bodySmall),
                  if (since != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Reading since ${Formatters.longDate(since)}',
                      style: context.text.labelSmall,
                    ),
                  ],
                ],
              ),
            ),

            // ---- Statistics ----
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: _StatCard(
                      icon: Icons.favorite_rounded,
                      color: AppColors.favorite,
                      value: '${stats.favoriteCount}',
                      label: 'Favorites',
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: _StatCard(
                      icon: Icons.menu_book_rounded,
                      color: AppColors.info,
                      value: '${stats.itemsRead}',
                      label: 'Completed',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: _StatCard(
                      icon: Icons.schedule_rounded,
                      color: AppColors.gold,
                      value: Formatters.readingTime(stats.totalSeconds),
                      label: 'Time reading',
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: _StatCard(
                      icon: Icons.calendar_today_rounded,
                      color: AppColors.success,
                      value: '${stats.activeDays}',
                      label: 'Days active',
                    ),
                  ),
                ],
              ),
            ),

            // ---- Account actions ----
            if (user.isGuest) ...<Widget>[
              const SettingsSectionTitle('Account'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('Sync across devices', style: context.text.titleMedium),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        canSignIn
                            ? 'Sign in to back up your favorites and reading '
                                'progress and pick them up on another device. '
                                'Everything you already saved stays exactly where it is.'
                            : 'Cloud sync is not configured in this build. '
                                'Everything is saved locally on this device.',
                        style: context.text.bodySmall?.copyWith(height: 1.55),
                      ),
                      if (canSignIn) ...<Widget>[
                        const SizedBox(height: AppSpacing.lg),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () => context.push(AppRoutes.signIn),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(46),
                            ),
                            child: const Text('Sign in with Google'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ] else ...<Widget>[
              const SettingsSectionTitle('Account'),
              SettingsGroup(
                children: <Widget>[
                  const _SyncTile(),
                  SettingsTile(
                    icon: Icons.logout_rounded,
                    title: 'Sign out',
                    onTap: () => _signOut(context, ref),
                  ),
                  SettingsTile(
                    icon: Icons.delete_forever_outlined,
                    title: 'Delete account',
                    destructive: true,
                    onTap: () => _deleteAccount(context, ref),
                  ),
                ],
              ),
            ],

            // ---- History ----
            const SettingsSectionTitle('Reading data'),
            SettingsGroup(
              children: <Widget>[
                SettingsTile(
                  icon: Icons.history_rounded,
                  title: 'Clear reading history',
                  subtitle: 'Removes recently viewed and continue reading',
                  onTap: () async {
                    await ref.read(historyControllerProvider).clearAll();
                    if (context.mounted) context.showSnack('Reading history cleared');
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Live sync status, and the only place to ask for a sync by hand.
///
/// This tile used to be a hard-coded "Synced — favorites and reading progress
/// are backed up", shown to every signed-in user regardless of whether anything
/// had ever reached the server. On a device that had been offline since sign-in
/// that was simply false, and it was false in the most damaging possible
/// direction: it told someone their data was safe while it sat in a queue.
///
/// What it says now is derived from the queue itself.
class _SyncTile extends ConsumerWidget {
  const _SyncTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SyncState sync = ref.watch(syncControllerProvider);
    final bool offline = ref.watch(isOfflineProvider);

    final (IconData icon, String title, String subtitle) = switch (sync) {
      SyncState(status: SyncStatus.syncing) => (
          Icons.cloud_sync_outlined,
          'Syncing…',
          'Backing up your reading',
        ),
      SyncState(status: SyncStatus.failed, failureMessage: final String? message) => (
          Icons.cloud_off_outlined,
          'Sync failed',
          message ?? 'Nothing has been lost — it will retry',
        ),
      // Pending work while offline is the normal state on a metro, not a
      // problem, and it is worded as such.
      SyncState(pendingCount: final int pending) when pending > 0 && offline => (
          Icons.cloud_queue_outlined,
          '$pending waiting to sync',
          'Will send when you are back online',
        ),
      SyncState(pendingCount: final int pending) when pending > 0 => (
          Icons.cloud_upload_outlined,
          '$pending waiting to sync',
          'Tap to sync now',
        ),
      SyncState(lastSyncedAt: final DateTime? at) when at != null => (
          Icons.cloud_done_outlined,
          'Synced',
          'Last backed up · ${Formatters.relativeDate(at)}',
        ),
      // Signed in, nothing queued, but nothing has ever been sent either. Not
      // an error, and not "Synced" — just not yet.
      _ => (
          Icons.cloud_outlined,
          'Not yet synced',
          'Tap to back up your reading',
        ),
    };

    return SettingsTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      trailing: sync.status.isBusy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      onTap: sync.status.isBusy
          ? null
          : () async {
              final SyncState result = await ref
                  .read(syncControllerProvider.notifier)
                  .syncNow();

              if (!context.mounted) return;
              context.showSnack(
                switch (result.status) {
                  SyncStatus.synced => 'Everything is backed up',
                  SyncStatus.offline => 'No connection — nothing has been lost',
                  SyncStatus.unavailable => 'Sync is not available in this build',
                  _ => result.failureMessage ?? 'Could not sync — it will retry',
                },
              );
            },
    );
  }
}

class _Monogram extends StatelessWidget {
  const _Monogram({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) => Text(
        user.initials,
        style: AppTypography.ui(
          fontSize: 30,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      );
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: context.isDark ? 0.18 : 0.12),
                borderRadius: BorderRadius.circular(AppRadius.xs + 2),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 17, color: color),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              value,
              style: AppTypography.display(
                fontSize: 27,
                fontWeight: FontWeight.w700,
                color: context.colors.onSurface,
              ),
            ),
            Text(label, style: context.text.labelSmall),
          ],
        ),
      );
}
