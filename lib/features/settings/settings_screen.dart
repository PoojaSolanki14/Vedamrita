import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_constants.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/common_widgets.dart';
import '../../core/widgets/search_entry.dart';
import '../../shared/models/app_settings.dart';
import '../../shared/models/download_model.dart';
import '../../shared/models/user_model.dart';
import '../../shared/providers/admin_providers.dart';
import '../../shared/providers/auth_providers.dart';
import '../../shared/providers/downloads_providers.dart';
import '../../shared/providers/notification_providers.dart';
import '../../shared/providers/settings_providers.dart';
import '../shell/app_shell.dart';
import 'settings_widgets.dart';
import 'speech_sheet.dart';

/// Settings.
///
/// Grouped by what the user is trying to change — how it looks, what it says,
/// who they are — rather than by which subsystem owns the value.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _openUrl(BuildContext context, String url) async {
    final Uri uri = Uri.parse(url);
    final bool launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      context.showSnack('Could not open the link.');
    }
  }

  Future<void> _shareApp() => SharePlus.instance.share(
        ShareParams(
          text:
              'I have been reading mantras and shlokas on ${AppConstants.appName} — '
              'Sanskrit with Hindi and Gujarati meanings, and it works offline.\n\n'
              '${AppConstants.websiteUrl}',
          subject: AppConstants.appName,
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings settings = ref.watch(settingsProvider);
    final AppUser user = ref.watch(currentUserProvider);
    final SettingsNotifier notifier = ref.read(settingsProvider.notifier);
    final Strings strings = ref.watch(stringsProvider);
    final UiLanguage uiLanguage = ref.watch(uiLanguageProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.only(bottom: shellScrollPadding(context).bottom),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageH,
                AppSpacing.xxl,
                AppSpacing.pageH,
                AppSpacing.lg,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      strings.settings,
                      style: AppTypography.display(
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                        color: context.colors.onSurface,
                      ),
                    ),
                  ),
                  const SearchEntryButton(),
                ],
              ),
            ),

            // ---- Account ----
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
              child: AppCard(
                onTap: () => context.go(AppRoutes.profile),
                child: Row(
                  children: <Widget>[
                    _Avatar(user: user),
                    const SizedBox(width: AppSpacing.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(user.name, style: context.text.titleMedium),
                          Text(
                            user.isGuest ? 'Guest · tap to sign in' : (user.email ?? 'Signed in'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: context.colors.onSurfaceVariant),
                  ],
                ),
              ),
            ),

            // ---- Appearance ----
            SettingsSectionTitle(strings.appearance),
            SettingsGroup(
              children: <Widget>[
                // First in the list on purpose: it is the one setting that
                // decides whether the others can be read at all.
                SettingsTile(
                  icon: Icons.translate_rounded,
                  title: strings.appLanguage,
                  subtitle: uiLanguage.nativeLabel,
                  onTap: () => _showAppLanguagePicker(context, ref, uiLanguage),
                ),
                SettingsTile(
                  icon: Icons.brightness_6_outlined,
                  title: strings.theme,
                  subtitle: switch (settings.themeMode) {
                    ThemeMode.system => strings.themeSystem,
                    ThemeMode.light => strings.themeLight,
                    ThemeMode.dark => strings.themeDark,
                  },
                  onTap: () => _showThemePicker(context, ref, settings.themeMode),
                ),
                SettingsTile(
                  icon: Icons.format_size_rounded,
                  title: strings.textSize,
                  subtitle: '${settings.fontScale.label} · applies to scripture',
                  onTap: () => _showFontSizeSheet(context, ref),
                ),
              ],
            ),

            // ---- Audio & offline ----
            const SettingsSectionTitle('Audio & offline'),
            SettingsGroup(
              children: <Widget>[
                SettingsTile(
                  icon: Icons.download_outlined,
                  title: 'Downloads',
                  subtitle: () {
                    final int count = ref.watch(downloadCountProvider);
                    final int bytes = ref.watch(downloadStorageBytesProvider);
                    return count == 0
                        ? 'No recitations downloaded'
                        : '$count ${count == 1 ? 'recitation' : 'recitations'} · ${formatBytes(bytes)}';
                  }(),
                  onTap: () => context.go(AppRoutes.downloads),
                ),
                SettingsTile(
                  icon: Icons.notifications_none_rounded,
                  title: 'Daily reminders',
                  subtitle: () {
                    final int enabled = ref.watch(enabledReminderCountProvider);
                    return enabled == 0
                        ? 'Off'
                        : '$enabled ${enabled == 1 ? 'reminder' : 'reminders'} on';
                  }(),
                  onTap: () => context.go(AppRoutes.reminders),
                ),
              ],
            ),

            // ---- Reading ----
            const SettingsSectionTitle('Reading'),
            SettingsGroup(
              children: <Widget>[
                SettingsTile(
                  icon: Icons.insights_rounded,
                  title: 'Your reading',
                  subtitle: 'Activity, milestones and where your time goes',
                  onTap: () => context.go(AppRoutes.stats),
                ),
                SettingsTile(
                  icon: Icons.dashboard_customize_outlined,
                  title: 'Personalise',
                  subtitle: () {
                    final AppSettings s = ref.watch(settingsProvider);
                    final int hidden = s.hiddenHomeSections.length;
                    if (s.favouriteDeityId == null && hidden == 0) {
                      return 'Choose your deity and Home layout';
                    }
                    final List<String> parts = <String>[
                      if (s.favouriteDeityId != null) 'deity set',
                      if (hidden > 0) '$hidden section${hidden == 1 ? '' : 's'} hidden',
                    ];
                    return parts.join(' · ');
                  }(),
                  onTap: () => context.go(AppRoutes.personalise),
                ),
                SettingsTile(
                  icon: Icons.record_voice_over_outlined,
                  title: strings.readAloudSettings,
                  subtitle: strings.readAloudSettingsSubtitle,
                  onTap: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (BuildContext context) => const SpeechSheet(),
                  ),
                ),
                SettingsTile(
                  icon: Icons.translate_rounded,
                  title: 'Preferred meaning',
                  subtitle:
                      '${settings.preferredLanguage.nativeLabel} · used on cards and quotes',
                  onTap: () => _showLanguagePicker(context, ref, settings.preferredLanguage),
                ),
                SettingsSwitchTile(
                  icon: Icons.abc_rounded,
                  title: 'Show transliteration',
                  subtitle: 'Roman spelling under the Sanskrit',
                  value: settings.showTransliteration,
                  onChanged: (bool value) =>
                      notifier.setShowTransliteration(value: value),
                ),
              ],
            ),

            // ---- Admin ----
            //
            // Present only for accounts carrying the admin custom claim, which
            // is a handful of people and nobody else. It is a section rather
            // than a row inside another one so that it reads as what it is —
            // a different kind of thing from theme and text size.
            if (ref.watch(isAdminProvider)) ...<Widget>[
              const SettingsSectionTitle('Library management'),
              SettingsGroup(
                children: <Widget>[
                  SettingsTile(
                    icon: Icons.edit_note_rounded,
                    title: 'Content admin',
                    subtitle: 'Edit the live library — shlokas, categories, festivals',
                    onTap: () => context.go(AppRoutes.admin),
                  ),
                ],
              ),
            ],

            // ---- About ----
            const SettingsSectionTitle('About'),
            SettingsGroup(
              children: <Widget>[
                SettingsTile(
                  icon: Icons.info_outline_rounded,
                  title: 'About ${AppConstants.appName}',
                  onTap: () => context.go(AppRoutes.about),
                ),
                SettingsTile(
                  icon: Icons.star_outline_rounded,
                  title: 'Rate this app',
                  onTap: () => _openUrl(
                    context,
                    Theme.of(context).platform == TargetPlatform.iOS
                        ? 'https://apps.apple.com/app/id${AppConstants.iosAppId}'
                        : 'https://play.google.com/store/apps/details?id=${AppConstants.androidPackageId}',
                  ),
                ),
                SettingsTile(
                  icon: Icons.ios_share_rounded,
                  title: 'Share ${AppConstants.appName}',
                  onTap: _shareApp,
                ),
                SettingsTile(
                  icon: Icons.mail_outline_rounded,
                  title: 'Contact us',
                  subtitle: AppConstants.supportEmail,
                  onTap: () => _openUrl(
                    context,
                    'mailto:${AppConstants.supportEmail}'
                    '?subject=${Uri.encodeComponent('${AppConstants.appName} feedback')}',
                  ),
                ),
              ],
            ),

            // ---- Legal ----
            const SettingsSectionTitle('Legal'),
            SettingsGroup(
              children: <Widget>[
                SettingsTile(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy policy',
                  onTap: () => _openUrl(context, AppConstants.privacyPolicyUrl),
                ),
                SettingsTile(
                  icon: Icons.description_outlined,
                  title: 'Terms of use',
                  onTap: () => _openUrl(context, AppConstants.termsUrl),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.xxxl),
            Center(
              child: Text('🕉', style: context.text.headlineMedium),
            ),
            const SizedBox(height: AppSpacing.sm),
            Center(
              child: Text(
                '${AppConstants.appName} · ${AppConstants.appTagline}',
                style: context.text.labelSmall,
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------
  // Pickers
  // -------------------------------------------------------------------

  /// The app-language picker.
  ///
  /// Every option is written in its own script and nothing else — no English
  /// gloss beside it. Someone who needs this screen cannot read the gloss, and
  /// "ગુજરાતી" is the only label that identifies Gujarati to a Gujarati reader.
  Future<void> _showAppLanguagePicker(
    BuildContext context,
    WidgetRef ref,
    UiLanguage current,
  ) =>
      showModalBottomSheet<void>(
        context: context,
        builder: (BuildContext context) => SettingsOptionSheet<UiLanguage>(
          title: ref.read(stringsProvider).appLanguage,
          subtitle: ref.read(stringsProvider).appLanguageSubtitle,
          current: current,
          options: <SettingsOption<UiLanguage>>[
            for (final UiLanguage language in UiLanguage.values)
              SettingsOption<UiLanguage>(
                value: language,
                label: language.nativeLabel,
              ),
          ],
          onSelected: (UiLanguage language) =>
              ref.read(settingsProvider.notifier).setInterfaceLanguage(language),
        ),
      );

  Future<void> _showThemePicker(
    BuildContext context,
    WidgetRef ref,
    ThemeMode current,
  ) =>
      showModalBottomSheet<void>(
        context: context,
        builder: (BuildContext context) => SettingsOptionSheet<ThemeMode>(
          title: 'Theme',
          current: current,
          options: const <SettingsOption<ThemeMode>>[
            SettingsOption<ThemeMode>(
              value: ThemeMode.system,
              label: 'Follow system',
              icon: Icons.brightness_auto_rounded,
            ),
            SettingsOption<ThemeMode>(
              value: ThemeMode.light,
              label: 'Light',
              icon: Icons.light_mode_rounded,
            ),
            SettingsOption<ThemeMode>(
              value: ThemeMode.dark,
              label: 'Dark',
              icon: Icons.dark_mode_rounded,
            ),
          ],
          onSelected: (ThemeMode mode) =>
              ref.read(settingsProvider.notifier).setThemeMode(mode),
        ),
      );

  Future<void> _showLanguagePicker(
    BuildContext context,
    WidgetRef ref,
    AppLanguage current,
  ) =>
      showModalBottomSheet<void>(
        context: context,
        builder: (BuildContext context) => SettingsOptionSheet<AppLanguage>(
          title: 'Preferred meaning',
          subtitle:
              'The Sanskrit is always shown. This chooses which meaning appears '
              'on home cards and daily quotes.',
          current: current,
          options: <SettingsOption<AppLanguage>>[
            for (final AppLanguage language in <AppLanguage>[
              AppLanguage.hindi,
              AppLanguage.gujarati,
            ])
              SettingsOption<AppLanguage>(
                value: language,
                label: '${language.nativeLabel}  ·  ${language.englishLabel}',
              ),
          ],
          onSelected: (AppLanguage language) =>
              ref.read(settingsProvider.notifier).setPreferredLanguage(language),
        ),
      );

  Future<void> _showFontSizeSheet(BuildContext context, WidgetRef ref) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (BuildContext context) => const FontSizeSheet(),
      );
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final String? photo = user.photoUrl;

    return Container(
      width: 48,
      height: 48,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[AppColors.saffron, AppColors.gold],
        ),
        shape: BoxShape.circle,
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: photo != null && photo.isNotEmpty
          ? Image.network(
              photo,
              fit: BoxFit.cover,
              width: 48,
              height: 48,
              // A failed avatar load must never leave a broken-image glyph in
              // the middle of Settings — fall back to the monogram.
              errorBuilder: (_, _, _) => _Initials(user: user),
            )
          : _Initials(user: user),
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) => Text(
        user.initials,
        style: AppTypography.ui(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      );
}
