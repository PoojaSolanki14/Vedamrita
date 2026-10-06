import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/constants/app_constants.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/providers/content_providers.dart';

/// Resolves the version string from the platform bundle rather than hard-coding
/// it, so it can never drift from what the stores actually shipped.
final FutureProvider<PackageInfo> packageInfoProvider =
    FutureProvider<PackageInfo>((Ref ref) => PackageInfo.fromPlatform());

class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<PackageInfo> info = ref.watch(packageInfoProvider);
    final int categoryCount = ref.watch(categoriesProvider).value?.length ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: SafeArea(
        top: false,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageH,
            AppSpacing.xl,
            AppSpacing.pageH,
            AppSpacing.huge,
          ),
          children: <Widget>[
            Center(
              child: Column(
                children: <Widget>[
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: <Color>[AppColors.saffron, AppColors.gold],
                      ),
                      borderRadius: BorderRadius.circular(26),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'ॐ',
                      style: TextStyle(fontSize: 40, color: Colors.white, height: 1.25),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    AppConstants.appName,
                    style: AppTypography.display(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      color: context.colors.onSurface,
                    ),
                  ),
                  Text(AppConstants.appTagline, style: context.text.bodySmall),
                  const SizedBox(height: AppSpacing.sm),
                  info.maybeWhen(
                    orElse: () => const SizedBox.shrink(),
                    data: (PackageInfo value) => Text(
                      'Version ${value.version} (${value.buildNumber})',
                      style: context.text.labelSmall,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xxxl),

            AppCard(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('What Vedamrita means', style: context.text.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'वेद (Veda, "knowledge") + अमृत (Amrita, "nectar") — '
                    'the divine essence of the Vedas.',
                    style: context.text.bodyMedium?.copyWith(height: 1.65),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.md),

            AppCard(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('About this app', style: context.text.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Vedamrita gathers Hindu mantras, shlokas and stotras with '
                    'their original Sanskrit and clear meanings in Hindi and '
                    'Gujarati. Everything is stored on your device, so it opens '
                    'instantly and works without a connection.',
                    style: context.text.bodyMedium?.copyWith(height: 1.65),
                  ),
                  if (categoryCount > 0) ...<Widget>[
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      children: <Widget>[
                        CountBadge(label: '$categoryCount categories'),
                        const SizedBox(width: AppSpacing.sm),
                        const CountBadge(label: 'Offline first', color: AppColors.success),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.md),

            AppCard(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('On accuracy', style: context.text.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Sanskrit texts are reproduced from traditional sources. The '
                    'Hindi and Gujarati meanings are plain-language explanations '
                    'meant to convey the sense of a verse, not literal '
                    'word-by-word translations. Different traditions read some '
                    'verses differently.\n\n'
                    'If you find an error in any text, please write to us — '
                    'corrections reach every reader without an app update.',
                    style: context.text.bodyMedium?.copyWith(height: 1.65),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    AppConstants.supportEmail,
                    style: context.text.bodyMedium?.copyWith(
                      color: AppColors.saffronDeep,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xxxl),

            Center(
              child: Text(
                'ॐ सर्वे भवन्तु सुखिनः',
                style: AppTypography.sanskrit(
                  scale: 1,
                  baseSize: 17,
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Center(
              child: Text(
                'May all beings be happy',
                style: context.text.labelSmall?.copyWith(fontStyle: FontStyle.italic),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
