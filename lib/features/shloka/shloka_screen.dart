import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/app_constants.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/router/app_router.dart';
import '../../core/router/app_routes.dart';
import '../../core/services/firebase_service.dart';
import '../../core/services/speech_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_states.dart';
import '../../core/widgets/common_widgets.dart';
import '../../shared/models/content_model.dart';
import '../../shared/providers/content_providers.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/favorites_providers.dart';
import '../../shared/providers/scripture_providers.dart';
import '../../shared/providers/settings_providers.dart';
import '../learn/learning_sections.dart';
import 'shloka_audio_bar.dart';
import 'speak_button.dart';
import 'spoken_text.dart';
import 'video_section.dart';

/// The reader.
///
/// This is the screen the app exists for, so it earns the most deliberate
/// decisions:
///
/// * **The Sanskrit is always visible**, at the top, largest. The Hindi and
///   Gujarati meanings sit below it as separate, clearly-headed sections. There
///   is no language *switch* that hides the original — a reader who wants the
///   meaning still wants the verse.
/// * **Everything is selectable.** [SelectableText] throughout, so a user can
///   copy a single line to send to someone, not just the whole shloka.
/// * **Reading is measured, not assumed.** Scroll position feeds
///   `recordProgress`, and dwell time is credited on dispose — but only past
///   [AppConstants.minReadSeconds], so a bounce does not inflate the stats.
class ShlokaScreen extends ConsumerStatefulWidget {
  const ShlokaScreen({required this.contentId, super.key});

  final String contentId;

  @override
  ConsumerState<ShlokaScreen> createState() => _ShlokaScreenState();
}

class _ShlokaScreenState extends ConsumerState<ShlokaScreen> {
  final ScrollController _scrollController = ScrollController();

  /// When the reader opened, used to credit reading time on the way out.
  final Stopwatch _dwell = Stopwatch()..start();

  double _progress = 0;
  bool _recordedOpen = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _dwell.stop();

    // Speech is tied to this screen. Leaving it while a verse is being read
    // aloud would leave audio playing with no control anywhere to stop it.
    unawaited(SpeechService.instance.stop());

    // Fire-and-forget: the widget is going away, and a write to Hive must not
    // block the pop animation. `ref` is still valid inside dispose for `read`.
    unawaited(
      ref.read(historyControllerProvider).recordProgress(
            widget.contentId,
            progress: _progress,
            secondsSpent: _dwell.elapsed.inSeconds,
          ),
    );

    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;

    final double max = _scrollController.position.maxScrollExtent;
    // A verse short enough not to scroll is fully read the moment it is opened.
    final double next = max <= 0 ? 1.0 : (_scrollController.offset / max).clamp(0.0, 1.0);

    if (next > _progress) _progress = next;
  }

  Future<void> _share(ContentModel content) async {
    final StringBuffer buffer = StringBuffer()
      ..writeln(content.title)
      ..writeln(content.subtitle)
      ..writeln()
      ..writeln(content.translations.sanskrit);

    if (content.translations.hindiMeaning.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('हिंदी अर्थ:')
        ..writeln(content.translations.hindiMeaning);
    }

    buffer
      ..writeln()
      ..writeln('— ${AppConstants.appName}, ${AppConstants.appTagline}');

    await SharePlus.instance.share(
      ShareParams(text: buffer.toString(), subject: content.title),
    );

    await ref.read(firebaseServiceProvider).logEvent(
      AnalyticsEvents.shareContent,
      parameters: <String, Object>{'content_id': content.id},
    );
  }

  Future<void> _copy(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    await HapticFeedback.lightImpact();
    if (!mounted) return;
    context.showSnack('$label copied', icon: Icons.check_circle_outline_rounded);

    await ref.read(firebaseServiceProvider).logEvent(AnalyticsEvents.copyContent);
  }

  Future<void> _toggleFavorite(ContentModel content) async {
    final bool added = await ref.read(favoritesControllerProvider).toggle(content);
    if (!mounted) return;
    context.showSnack(
      added ? 'Added to favorites' : 'Removed from favorites',
      icon: added ? Icons.favorite_rounded : Icons.favorite_border_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<ContentModel?> content = ref.watch(contentByIdProvider(widget.contentId));

    return content.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (Object error, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorState(
          message: 'This shloka could not be opened.',
          onRetry: () => ref.invalidate(contentByIdProvider(widget.contentId)),
        ),
      ),
      data: (ContentModel? value) {
        if (value == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              emoji: '🔍',
              title: 'Not found',
              message: 'This shloka is no longer available.',
            ),
          );
        }

        // Record the open once, after the first successful build.
        //
        // `recordRead` is called unconditionally — it no-ops for anything that
        // is not a verse, which is what lets the reader stay ignorant of
        // whether it is showing a stotra or the Gita.
        if (!_recordedOpen) {
          _recordedOpen = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            unawaited(ref.read(historyControllerProvider).recordOpen(value));
            unawaited(ref.read(scriptureControllerProvider).recordRead(value));
          });
        }

        return _ReaderBody(
          content: value,
          scrollController: _scrollController,
          onShare: () => _share(value),
          onCopy: _copy,
          onToggleFavorite: () => _toggleFavorite(value),
        );
      },
    );
  }
}

class _ReaderBody extends ConsumerWidget {
  const _ReaderBody({
    required this.content,
    required this.scrollController,
    required this.onShare,
    required this.onCopy,
    required this.onToggleFavorite,
  });

  final ContentModel content;
  final ScrollController scrollController;
  final VoidCallback onShare;
  final Future<void> Function(String text, String label) onCopy;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final double scale = ref.watch(fontScaleProvider);
    final bool showTransliteration =
        ref.watch(settingsProvider.select((s) => s.showTransliteration));
    final bool isFavorite = ref.watch(isFavoriteProvider(content.id));
    final List<Color> gradient = AppColors.gradientFor(content.categoryId);

    final Translations t = content.translations;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          content.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.titleMedium,
        ),
        actions: <Widget>[
          FavoriteButton(isFavorite: isFavorite, onTap: onToggleFavorite),
          IconButton(
            onPressed: onShare,
            tooltip: 'Share',
            icon: const Icon(Icons.ios_share_rounded, size: 21),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          controller: scrollController,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.only(bottom: AppSpacing.huge),
          child: ReadingWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _ReaderHeader(content: content, gradient: gradient),

                if (content.hasAudio) ShlokaAudioBar(content: content),

                // Media for this verse sits together, above the text. Videos
                // were originally below the Gujarati meaning, which on a
                // forty-verse Chalisa put them a dozen screens down — reachable
                // only by someone who already knew to look. Collapsed they are
                // a single slim row, so the Sanskrit still starts near the top.
                VideoSection(contentId: content.id),

                // --- The original ---
                //
                // Headed and set by what the text actually *is*, not by the
                // assumption the app started with. The Hanuman Chalisa is
                // Awadhi and a Khodiyar aarti is Gujarati; both sat under an
                // "Original Sanskrit" heading before this.
                _Section(
                  label: content.originalLanguage.nativeLabel,
                  englishLabel: content.originalLanguage.sectionLabel,
                  accent: AppColors.saffron,
                  onCopy: () => onCopy(
                    t.sanskrit,
                    content.originalLanguage.englishLabel,
                  ),
                  speak: SpeakButton(
                    text: t.sanskrit,
                    language: content.originalLanguage,
                    target: SpeechTarget(
                      contentId: content.id,
                      section: SpeechSection.original,
                    ),
                  ),
                  caveat: SpeechCaveat(language: content.originalLanguage),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SpokenText(
                        text: t.sanskrit,
                        target: SpeechTarget(
                          contentId: content.id,
                          section: SpeechSection.original,
                        ),
                        // Gujarati set in a Devanagari face is not a styling
                        // nit — it is missing glyphs.
                        style: content.originalLanguage.script == SourceScript.gujarati
                            ? AppTypography.gujarati(
                                scale: scale,
                                baseSize: 22,
                                color: context.colors.onSurface,
                              )
                            : AppTypography.sanskrit(
                                scale: scale,
                                color: context.colors.onSurface,
                              ),
                      ),
                      if (showTransliteration && (t.transliteration?.isNotEmpty ?? false)) ...[
                        const SizedBox(height: AppSpacing.lg),
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md + 2),
                          decoration: BoxDecoration(
                            color: context.colors.surfaceContainer,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: SelectableText(
                            t.transliteration!,
                            style: AppTypography.transliteration(
                              scale: scale,
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // --- Hindi ---
                if (t.hindiMeaning.isNotEmpty)
                  _Section(
                    label: 'हिंदी अर्थ',
                    englishLabel: 'Meaning in Hindi',
                    accent: AppColors.info,
                    onCopy: () => onCopy(t.hindiMeaning, 'Hindi meaning'),
                    speak: SpeakButton(
                      text: t.hindiMeaning,
                      language: SourceLanguage.hindi,
                      target: SpeechTarget(
                        contentId: content.id,
                        section: SpeechSection.hindi,
                      ),
                    ),
                    child: SpokenText(
                      text: t.hindiMeaning,
                      target: SpeechTarget(
                        contentId: content.id,
                        section: SpeechSection.hindi,
                      ),
                      style: AppTypography.hindi(
                        scale: scale,
                        color: context.colors.onSurface,
                      ),
                    ),
                  ),

                // --- Gujarati ---
                if (t.gujaratiMeaning.isNotEmpty)
                  _Section(
                    label: 'ગુજરાતી અર્થ',
                    englishLabel: 'Meaning in Gujarati',
                    accent: AppColors.success,
                    onCopy: () => onCopy(t.gujaratiMeaning, 'Gujarati meaning'),
                    speak: SpeakButton(
                      text: t.gujaratiMeaning,
                      language: SourceLanguage.gujarati,
                      target: SpeechTarget(
                        contentId: content.id,
                        section: SpeechSection.gujarati,
                      ),
                    ),
                    child: SpokenText(
                      text: t.gujaratiMeaning,
                      target: SpeechTarget(
                        contentId: content.id,
                        section: SpeechSection.gujarati,
                      ),
                      style: AppTypography.gujarati(
                        scale: scale,
                        color: context.colors.onSurface,
                      ),
                    ),
                  ),

                // --- The learning layer ---
                //
                // Both collapse by default, and both remove themselves when
                // there is nothing to show: word glosses exist for a dozen
                // verses, so a section that always rendered would be a dead
                // control on almost every screen in the app.
                WordByWordSection(contentId: content.id),
                PronunciationSection(content: content),

                const SizedBox(height: AppSpacing.lg),
                KidsPointer(contentId: content.id),

                const SizedBox(height: AppSpacing.xxl),
                _ReaderActions(
                  content: content,
                  isFavorite: isFavorite,
                  onShare: onShare,
                  onToggleFavorite: onToggleFavorite,
                  onCopyAll: () => onCopy(
                    '${content.title}\n\n${t.sanskrit}\n\n${t.hindiMeaning}',
                    'Shloka',
                  ),
                ),

                // Verse-to-verse movement, for scripture only. A standalone
                // stotra has no "next", and inventing one out of category order
                // would imply a sequence the text does not have.
                if (content.isScripture) _VerseNavigation(content: content),

                const SizedBox(height: AppSpacing.xxxl),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Gradient title block at the top of the reader.
class _ReaderHeader extends StatelessWidget {
  const _ReaderHeader({required this.content, required this.gradient});

  final ContentModel content;
  final List<Color> gradient;

  @override
  Widget build(BuildContext context) {
    final String? art = AppColors.artFor(content.categoryId);

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.pageH,
        AppSpacing.sm,
        AppSpacing.pageH,
        AppSpacing.lg,
      ),
      decoration: BoxDecoration(
        // The gradient stays beneath the artwork: it is what a category with
        // no picture uses, and what shows while the image decodes.
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradient,
        ),
        borderRadius: AppRadius.card,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: gradient.last.withValues(alpha: 0.30),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: <Widget>[
          if (art != null) ...<Widget>[
            Positioned.fill(
              child: Image.asset(
                art,
                fit: BoxFit.cover,
                // Favour the top of the source. Devotional art puts the face
                // in the upper half, and a centre crop of a tall image on a
                // short wide header lands on the middle of the body.
                alignment: Alignment.topCenter,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
            // Every string in this header is white, and they all sit at the
            // top — so the scrim is heaviest there. The bottom-weighted
            // [AppColors.artScrim] belongs to the Library card, where the text
            // is at the bottom instead.
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: AppColors.artScrimTop),
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // For a verse, the reference and speaker come *before* the title.
          // "2.47 · Krishna" is the load-bearing fact; the title is an editorial
          // label on top of it.
          if (content.position case final ScripturePosition position) ...<Widget>[
            Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.26),
                    borderRadius: AppRadius.chip,
                  ),
                  child: Text(
                    position.reference,
                    style: AppTypography.ui(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                if (position.speaker != null) ...<Widget>[
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      position.speaker!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.ui(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white.withValues(alpha: 0.92),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          Text(
            content.title,
            style: AppTypography.display(
              fontSize: 27,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              height: 1.2,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            content.subtitle,
            style: AppTypography.ui(
              fontSize: 12.5,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
          if (content.tags.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.lg),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                for (final String tag in content.tags.take(4))
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.20),
                      borderRadius: AppRadius.chip,
                    ),
                    child: Text(
                      tag,
                      style: AppTypography.ui(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 340.ms).slideY(begin: 0.05, end: 0);
  }
}

/// One labelled scripture section with its own copy button.
///
/// The per-section copy is the point: someone sharing a verse in a family group
/// usually wants the Sanskrit *or* the meaning, rarely all three at once.
class _Section extends StatelessWidget {
  const _Section({
    required this.label,
    required this.englishLabel,
    required this.accent,
    required this.child,
    required this.onCopy,
    this.speak,
    this.caveat,
  });

  final String label;
  final String englishLabel;
  final Color accent;
  final Widget child;
  final VoidCallback onCopy;

  /// The read-aloud control, or null on a section with nothing speakable.
  ///
  /// Passed in rather than built here so the section stays a dumb layout and
  /// the decision about *whether* a voice exists lives in one place.
  final Widget? speak;

  /// Shown under the card when the voice is borrowed from another language.
  final Widget? caveat;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageH,
        AppSpacing.lg,
        AppSpacing.pageH,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 3,
                height: 22,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      label,
                      style: AppTypography.ui(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.colors.onSurface,
                      ),
                    ),
                    Text(
                      englishLabel.toUpperCase(),
                      style: context.text.labelSmall?.copyWith(letterSpacing: 0.9),
                    ),
                  ],
                ),
              ),
              ?speak,
              IconButton(
                onPressed: onCopy,
                tooltip: 'Copy',
                          icon: Icon(
                  Icons.copy_rounded,
                  size: 17,
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: SizedBox(width: double.infinity, child: child),
          ),
          ?caveat,
        ],
      ),
    );
  }
}

/// The action row at the foot of the reader.
class _ReaderActions extends StatelessWidget {
  const _ReaderActions({
    required this.content,
    required this.isFavorite,
    required this.onShare,
    required this.onToggleFavorite,
    required this.onCopyAll,
  });

  final ContentModel content;
  final bool isFavorite;
  final VoidCallback onShare;
  final VoidCallback onToggleFavorite;
  final VoidCallback onCopyAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageH),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _Action(
              icon: isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              label: isFavorite ? 'Saved' : 'Save',
              color: isFavorite ? AppColors.favorite : null,
              onTap: onToggleFavorite,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: _Action(
              icon: Icons.ios_share_rounded,
              label: 'Share',
              onTap: onShare,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: _Action(
              icon: Icons.copy_all_rounded,
              label: 'Copy',
              onTap: onCopyAll,
            ),
          ),
        ],
      ),
    );
  }
}

/// Previous / next verse, and a way back up to the chapter.
///
/// The neighbours cross chapter boundaries — the end of Chapter 1 steps into
/// 2.1 rather than dead-ending — which is what makes eighteen chapters read as
/// one text instead of eighteen documents.
class _VerseNavigation extends ConsumerWidget {
  const _VerseNavigation({required this.content});

  final ContentModel content;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ScripturePosition? position = content.position;
    if (position == null) return const SizedBox.shrink();

    final ({ContentModel? previous, ContentModel? next})? neighbours =
        ref.watch(verseNeighboursProvider(content.id)).value;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageH,
        AppSpacing.lg,
        AppSpacing.pageH,
        0,
      ),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: _VerseStep(
                  verse: neighbours?.previous,
                  label: 'Previous',
                  icon: Icons.chevron_left_rounded,
                  alignEnd: false,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _VerseStep(
                  verse: neighbours?.next,
                  label: 'Next',
                  icon: Icons.chevron_right_rounded,
                  alignEnd: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextButton.icon(
            onPressed: () => context.push(
              AppRoutes.chapter(position.workId, position.chapter),
            ),
            icon: const Icon(Icons.list_rounded, size: 18),
            label: Text('All verses in chapter ${position.chapter}'),
          ),
        ],
      ),
    );
  }
}

class _VerseStep extends StatelessWidget {
  const _VerseStep({
    required this.verse,
    required this.label,
    required this.icon,
    required this.alignEnd,
  });

  final ContentModel? verse;
  final String label;
  final IconData icon;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final ContentModel? target = verse;

    // Rendered disabled rather than removed, so the two buttons keep their
    // positions and the reader's thumb does not have to hunt for "next" every
    // time they reach the start or end of a text.
    if (target == null) {
      return Opacity(
        opacity: 0.4,
        child: AppCard(
          padding: const EdgeInsets.all(AppSpacing.md + 2),
          child: Row(
            mainAxisAlignment:
                alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: <Widget>[
              Text(label.toUpperCase(), style: context.text.labelSmall),
            ],
          ),
        ),
      );
    }

    return AppCard(
      // Replace, never push: reading forward through a chapter must not build
      // a back stack the length of the chapter.
      onTap: () => context.openShloka(target.id),
      padding: const EdgeInsets.all(AppSpacing.md + 2),
      child: Row(
        children: <Widget>[
          if (!alignEnd) Icon(icon, size: 20, color: context.colors.onSurfaceVariant),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(label.toUpperCase(), style: context.text.labelSmall),
                const SizedBox(height: 2),
                Text(
                  target.position?.reference ?? target.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
              ],
            ),
          ),
          if (alignEnd) Icon(icon, size: 20, color: context.colors.onSurfaceVariant),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 20, color: color ?? context.colors.onSurfaceVariant),
            const SizedBox(height: AppSpacing.sm),
            Text(
              label,
              style: context.text.labelSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );
}
