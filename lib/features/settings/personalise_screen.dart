import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/app_settings.dart';
import '../../shared/models/category_model.dart';
import '../../shared/providers/content_providers.dart';
import '../../shared/providers/settings_providers.dart';
import 'settings_widgets.dart';

/// Home screen personalisation.
///
/// Two controls: a favourite deity shown first among the deities on Home, and
/// per-section visibility. Sections cannot be reordered — Home is a fixed
/// composition, and its order is what gives the page its shape.
///
/// Both default to something sensible, so a reader who never opens this screen
/// loses nothing — personalisation is an option, not a setup step.
class PersonaliseScreen extends ConsumerWidget {
  const PersonaliseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings settings = ref.watch(settingsProvider);
    final SettingsNotifier notifier = ref.read(settingsProvider.notifier);
    final AsyncValue<List<CategoryModel>> categories = ref.watch(categoriesProvider);

    const List<HomeSection> allSections = HomeSection.layout;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Personalise'),
        actions: <Widget>[
          TextButton(
            onPressed: notifier.resetHomeLayout,
            child: const Text('Reset'),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.only(bottom: AppSpacing.huge),
          children: <Widget>[
            // ---- Favourite deity ----
            const SettingsSectionTitle('Your deity'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
              child: Text(
                'Shown first among the deities on Home. Leave it unset if you '
                'read across the whole tradition — that is just as valid.',
                style: context.text.bodySmall?.copyWith(height: 1.55),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            categories.maybeWhen(
              orElse: () => const SizedBox.shrink(),
              data: (List<CategoryModel> list) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: <Widget>[
                    AppChip(
                      label: 'No preference',
                      selected: settings.favouriteDeityId == null,
                      onTap: () => notifier.setFavouriteDeity(null),
                    ),
                    for (final CategoryModel category in list)
                      AppChip(
                        label: category.title,
                        selected: settings.favouriteDeityId == category.id,
                        onTap: () => notifier.setFavouriteDeity(
                          settings.favouriteDeityId == category.id ? null : category.id,
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // ---- Home sections ----
            const SettingsSectionTitle('Home screen'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
              child: Text(
                'Choose what appears on Home.',
                style: context.text.bodySmall,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
              child: AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: <Widget>[
                    for (int i = 0; i < allSections.length; i++) ...<Widget>[
                      _SectionRow(
                        section: allSections[i],
                        visible: settings.isSectionVisible(allSections[i]),
                        onToggle: (bool value) => notifier.setSectionVisible(
                          allSections[i],
                          visible: value,
                        ),
                      ),
                      if (i < allSections.length - 1)
                        Divider(
                          height: 1,
                          indent: AppSpacing.lg,
                          color: context.colors.outline.withValues(alpha: 0.6),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionRow extends StatelessWidget {
  const _SectionRow({
    required this.section,
    required this.visible,
    required this.onToggle,
  });

  final HomeSection section;
  final bool visible;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Opacity(
              opacity: visible ? 1 : 0.5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(section.label, style: context.text.titleSmall),
                  Text(
                    section.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          Switch(value: visible, onChanged: onToggle),
        ],
      ),
    );
  }
}
