import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/widgets/app_states.dart';
import '../../shared/models/scripture_model.dart';
import '../../shared/providers/scripture_providers.dart';
import '../shell/app_shell.dart';
import 'scripture_widgets.dart';

/// The complete-texts library.
///
/// The third axis of the Library, next to categories and collections. A
/// category answers "which deity"; a collection answers "what is this for"; a
/// work answers neither — it is a single composition read in its own order,
/// and the reason it needs its own screen is that a text with a beginning and
/// an end cannot be represented as a bag of shlokas without losing the thing
/// that makes it a text.
class ScriptureScreen extends ConsumerWidget {
  const ScriptureScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ScriptureWork>> works = ref.watch(scriptureWorksProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Complete Texts')),
      body: works.when(
        loading: () => const ContentListSkeleton(),
        error: (Object error, _) => ErrorState(
          message: 'The scripture library could not be loaded.',
          onRetry: () => ref.invalidate(scriptureWorksProvider),
        ),
        data: (List<ScriptureWork> list) {
          if (list.isEmpty) {
            return const EmptyState(
              emoji: '📜',
              title: 'No texts yet',
              message: 'Complete scriptures will appear here as they are prepared.',
            );
          }

          return ListView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.only(bottom: shellScrollPadding(context).bottom),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageH,
                  AppSpacing.lg,
                  AppSpacing.pageH,
                  AppSpacing.xl,
                ),
                child: Text(
                  'Whole scriptures, read in their own order — with each verse '
                  'in Sanskrit, Hindi and Gujarati, and your place kept.',
                  style: context.text.bodyMedium?.copyWith(height: 1.65),
                ),
              ),
              for (int i = 0; i < list.length; i++)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pageH,
                    0,
                    AppSpacing.pageH,
                    AppSpacing.lg,
                  ),
                  child: _WorkCardWithProgress(work: list[i])
                      .animate(delay: Duration(milliseconds: 60 * (i < 6 ? i : 6)))
                      .fadeIn(duration: 340.ms)
                      .slideY(begin: 0.08, end: 0),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// A work card that fills in its own progress bar.
///
/// Split out so a slow Hive read on one work cannot hold up the whole list —
/// each card resolves independently and the bar simply appears when it does.
class _WorkCardWithProgress extends ConsumerWidget {
  const _WorkCardWithProgress({required this.work});

  final ScriptureWork work;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<WorkProgress> progress = ref.watch(workProgressProvider(work.id));

    return WorkCard(
      work: work,
      progress: progress.value,
      onTap: () => context.push(AppRoutes.work(work.id)),
    );
  }
}

