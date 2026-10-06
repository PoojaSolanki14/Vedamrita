import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_router.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/content_model.dart';
import '../../shared/models/learning_model.dart';
import '../../shared/providers/learning_providers.dart';

/// The children's selection.
///
/// ## What makes this a section rather than a filter
///
/// The cheap version of this feature is a "short verses" filter. It would have
/// been useless. What makes a shloka work for a seven-year old is not its
/// length — it is that somebody wrote the meaning in words a seven-year old
/// uses, and gave it an occasion. `त्वमेव माता च पिता त्वमेव` with its adult
/// gloss is not a children's verse; the same Sanskrit under *"you are my mother
/// and my father too"* is.
///
/// So every card here is hand-written, and the section is exactly as large as
/// the writing that has been done — twelve verses, not sixty.
///
/// ## Nothing is hidden and nothing is locked
///
/// There is no kids *mode*, no PIN, no restricted build. This is a doorway into
/// the same library, with the same bookmarks and the same audio. An app about
/// scripture has no business deciding a child may not read the rest of it.
class KidsScreen extends ConsumerWidget {
  const KidsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<KidsCard>> cards = ref.watch(kidsCardsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('For children')),
      body: cards.when(
        loading: () => const ContentListSkeleton(),
        error: (Object error, StackTrace stack) =>
            const ErrorState(message: 'This section could not be loaded.'),
        data: (List<KidsCard> list) {
          if (list.isEmpty) {
            return const EmptyState(
              emoji: '🧒',
              title: 'Nothing here yet',
              message: 'The children\'s selection is missing from this build.',
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageH,
              AppSpacing.lg,
              AppSpacing.pageH,
              AppSpacing.huge,
            ),
            itemCount: list.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (BuildContext context, int index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Text(
                    'Short verses with a plain meaning and one line to learn '
                    'first. Every one of them opens the real shloka too.',
                    style: context.text.bodyMedium,
                  ),
                );
              }

              final KidsCard card = list[index - 1];
              return _KidsTile(card: card, index: index - 1);
            },
          );
        },
      ),
    );
  }
}

class _KidsTile extends StatelessWidget {
  const _KidsTile({required this.card, required this.index});

  final KidsCard card;
  final int index;

  @override
  Widget build(BuildContext context) {
    final KidsEntry entry = card.entry;

    return AppCard(
      onTap: () => context.push(AppRoutes.kidsVerse(entry.contentId)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: context.isDark ? 0.16 : 0.10),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            alignment: Alignment.center,
            child: Text(entry.emoji, style: const TextStyle(fontSize: 26)),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(entry.title, style: context.text.titleMedium),
                const SizedBox(height: 2),
                Text(
                  entry.whenToSay,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  entry.line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.sanskrit(
                    scale: 1,
                    baseSize: 15,
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    )
        .animate()
        .fadeIn(delay: Duration(milliseconds: 40 * (index < 8 ? index : 8)), duration: 260.ms)
        .slideY(begin: 0.05, end: 0, curve: Curves.easeOut);
  }
}

// ---------------------------------------------------------------------------
// Detail
// ---------------------------------------------------------------------------

/// One verse, told to a child.
///
/// Type is larger than anywhere else in the app and the Sanskrit is broken into
/// its written units, because a child who cannot yet read Devanagari fluently
/// needs the chunks marked. The full verse is one tap away and deliberately
/// present — this is a way in, not a walled garden.
class KidsVerseScreen extends ConsumerWidget {
  const KidsVerseScreen({required this.contentId, super.key});

  final String contentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<KidsCard>> cards = ref.watch(kidsCardsProvider);

    return cards.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (Object error, StackTrace stack) => Scaffold(
        appBar: AppBar(),
        body: const ErrorState(message: 'This could not be loaded.'),
      ),
      data: (List<KidsCard> list) {
        KidsCard? found;
        for (final KidsCard card in list) {
          if (card.entry.contentId == contentId) found = card;
        }

        if (found == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              emoji: '🔎',
              title: 'Not found',
              message: 'This verse is not in the children\'s selection.',
            ),
          );
        }

        return _KidsVerseBody(card: found);
      },
    );
  }
}

class _KidsVerseBody extends ConsumerWidget {
  const _KidsVerseBody({required this.card});

  final KidsCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final KidsEntry entry = card.entry;
    final ContentModel content = card.content;
    final VerseBreakdown breakdown =
        ref.watch(verseBreakdownProvider(entry.line));

    return Scaffold(
      appBar: AppBar(title: Text(entry.title)),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.only(bottom: AppSpacing.huge),
          child: ReadingWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _Header(entry: entry),

                _Block(
                  emoji: '💬',
                  title: 'What it means',
                  child: Text(
                    entry.simpleMeaning,
                    // Larger than the app's body text everywhere else. This is
                    // the one screen where the reader may be learning to read
                    // at the same time as learning the verse.
                    style: context.text.bodyLarge?.copyWith(fontSize: 18, height: 1.6),
                  ),
                ),

                _Block(
                  emoji: '🕐',
                  title: 'When to say it',
                  child: Text(
                    entry.whenToSay,
                    style: context.text.bodyLarge?.copyWith(fontSize: 17, height: 1.6),
                  ),
                ),

                _Block(
                  emoji: '🎯',
                  title: 'Learn this line first',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        entry.line,
                        style: AppTypography.sanskrit(
                          scale: 1,
                          baseSize: 26,
                          color: context.colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // Broken into written units so a child can sound it out
                      // one piece at a time rather than facing a whole line.
                      for (final BreakdownLine line in breakdown.lines)
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: <Widget>[
                            for (final BreakdownUnit unit in line.units)
                              _BigUnit(unit: unit),
                          ],
                        ),
                    ],
                  ),
                ),

                if (entry.story != null)
                  _Block(
                    emoji: '📖',
                    title: 'Why we say it',
                    child: Text(
                      entry.story!,
                      style: context.text.bodyLarge?.copyWith(fontSize: 17, height: 1.6),
                    ),
                  ),

                Padding(
                  padding: const EdgeInsets.all(AppSpacing.pageH),
                  child: Column(
                    children: <Widget>[
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => context.openShloka(content.id),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          icon: const Icon(Icons.menu_book_rounded),
                          label: const Text('Read the whole shloka'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'The full verse, with the meaning in Hindi and Gujarati.',
                        textAlign: TextAlign.center,
                        style: context.text.labelSmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.entry});

  final KidsEntry entry;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.xl,
          AppSpacing.pageH,
          AppSpacing.xxl,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              AppColors.success.withValues(alpha: context.isDark ? 0.22 : 0.14),
              AppColors.gold.withValues(alpha: context.isDark ? 0.16 : 0.10),
            ],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(entry.emoji, style: const TextStyle(fontSize: 48)),
            const SizedBox(height: AppSpacing.md),
            Text(
              entry.title,
              style: AppTypography.display(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: context.colors.onSurface,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            // Advisory, never a gate. Nothing here is withheld from anyone.
            Text('Good from about age ${entry.ageFrom}', style: context.text.labelSmall),
          ],
        ),
      );
}

class _Block extends StatelessWidget {
  const _Block({required this.emoji, required this.title, required this.child});

  final String emoji;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.xl,
          AppSpacing.pageH,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(emoji, style: const TextStyle(fontSize: 18)),
                const SizedBox(width: AppSpacing.sm),
                Text(title, style: context.text.titleMedium),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            child,
          ],
        ),
      );
}

class _BigUnit extends StatelessWidget {
  const _BigUnit({required this.unit});

  final BreakdownUnit unit;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md + 2,
          vertical: AppSpacing.sm + 2,
        ),
        decoration: BoxDecoration(
          color: context.colors.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(color: context.colors.outline),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              unit.akshara,
              style: AppTypography.sanskrit(
                scale: 1,
                baseSize: 24,
                color: context.colors.onSurface,
              ),
            ),
            Text(
              unit.roman,
              style: AppTypography.transliteration(
                scale: 1,
                baseSize: 14,
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
}
