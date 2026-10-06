import 'package:flutter/foundation.dart';

import '../../core/constants/app_constants.dart';
import '../../core/extensions/string_extensions.dart';

/// The Phase 8 learning layer: word glosses, pronunciation guidance, and the
/// children's selection.
///
/// These three share a file because they share one property that shapes all of
/// them: **coverage is partial and always will be.** A word-by-word gloss is
/// hand-authored Sanskrit scholarship, roughly an hour a verse done properly,
/// against a corpus of seven hundred Gita verses alone. Pretending otherwise —
/// by showing an empty "Word by word" section on every verse that lacks one —
/// would turn a genuine feature into 95% dead buttons.
///
/// So every entry point here checks before it offers itself, the same way the
/// audio stack does for `audioUrl`. That pattern is now used three times in
/// this codebase and is worth naming: *infrastructure ahead of data is fine as
/// long as the absence of data is never visible as a broken control.*

// ---------------------------------------------------------------------------
// Word by word
// ---------------------------------------------------------------------------

/// One Sanskrit word, split out of its verse and explained.
///
/// ## Why the split form is stored rather than derived
///
/// Sanskrit runs words together with sound changes at the joins — *sandhi*.
/// `कर्मण्येवाधिकारस्ते` is five words: *karmaṇi + eva + adhikāraḥ + te*, and
/// recovering them means undoing vowel coalescence and visarga assimilation.
/// That is not a parsing problem with a clean answer; it is a reading, and
/// competent scholars split some compounds differently.
///
/// So the split is authored, not computed. [devanagari] holds the word as it
/// stands after separation, which is what a learner needs to look it up — not
/// the surface form buried in the verse.
@immutable
class WordGloss {
  const WordGloss({
    required this.devanagari,
    required this.transliteration,
    required this.hindi,
    required this.gujarati,
    this.english,
    this.grammar,
  });

  /// The word in its separated form, e.g. `अधिकारः` out of `…वाधिकारस्ते`.
  final String devanagari;

  /// Authored rather than computed from [devanagari].
  ///
  /// The generated romanisation is right about the letters and cannot be right
  /// about the word: it does not know that `कर्मणि` carries the stress it does,
  /// and more importantly the authored form can mark the compound joins a
  /// reader needs to see.
  final String transliteration;

  final String hindi;
  final String gujarati;

  /// Optional English gloss. Present because a one- or two-word English
  /// equivalent is often the fastest thing to recognise even for a reader who
  /// wants the Hindi — and because it costs one short string.
  final String? english;

  /// Optional grammatical note, e.g. `locative singular` or `imperative`.
  ///
  /// Kept optional and terse. This is a devotional reading app, and a full
  /// morphological parse on every word would bury the meaning under apparatus
  /// nobody asked for.
  final String? grammar;

  String forLanguage(AppLanguage language) => switch (language) {
        AppLanguage.hindi => hindi,
        AppLanguage.gujarati => gujarati,
        AppLanguage.sanskrit => devanagari,
      };

  factory WordGloss.fromJson(Map<String, dynamic> json) => WordGloss(
        devanagari: json['word'] as String? ?? '',
        transliteration: json['translit'] as String? ?? '',
        hindi: json['hindi'] as String? ?? '',
        gujarati: json['gujarati'] as String? ?? '',
        english: json['english'] as String?,
        grammar: json['grammar'] as String?,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'word': devanagari,
        'translit': transliteration,
        'hindi': hindi,
        'gujarati': gujarati,
        if (english != null) 'english': english,
        if (grammar != null) 'grammar': grammar,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WordGloss &&
          other.devanagari == devanagari &&
          other.hindi == hindi &&
          other.gujarati == gujarati;

  @override
  int get hashCode => Object.hash(devanagari, hindi, gujarati);
}

/// Every gloss for one content item, in reading order.
@immutable
class WordByWord {
  const WordByWord({
    required this.contentId,
    required this.words,
    this.note,
  });

  final String contentId;
  final List<WordGloss> words;

  /// An optional line about the verse as a whole — a sandhi that is worth
  /// pointing at, or a compound that resolves in an unobvious way.
  final String? note;

  bool get isEmpty => words.isEmpty;

  factory WordByWord.fromJson(Map<String, dynamic> json) => WordByWord(
        contentId: json['contentId'] as String? ?? '',
        words: <WordGloss>[
          for (final dynamic entry in (json['words'] as List<dynamic>?) ?? const <dynamic>[])
            if (entry is Map<dynamic, dynamic>)
              WordGloss.fromJson(entry.cast<String, dynamic>()),
        ],
        note: json['note'] as String?,
      );
}

// ---------------------------------------------------------------------------
// Pronunciation
// ---------------------------------------------------------------------------

/// Where in the mouth a group of sounds is made.
///
/// The traditional classification is not decoration: it is the reason the
/// retroflex and dental rows exist as separate sounds at all, and naming the
/// place of articulation is the only explanation of ट versus त that actually
/// helps somebody produce the difference.
@immutable
class ArticulationGroup {
  const ArticulationGroup({
    required this.id,
    required this.sanskritName,
    required this.englishName,
    required this.description,
    required this.letters,
    this.tip,
  });

  final String id;

  /// e.g. `कण्ठ्य`.
  final String sanskritName;

  /// e.g. `Throat (guttural)`.
  final String englishName;

  final String description;
  final List<PronunciationLetter> letters;

  /// A concrete instruction for producing the sounds — where the tongue goes,
  /// what to do with the breath.
  final String? tip;

  factory ArticulationGroup.fromJson(Map<String, dynamic> json) => ArticulationGroup(
        id: json['id'] as String? ?? '',
        sanskritName: json['sanskritName'] as String? ?? '',
        englishName: json['englishName'] as String? ?? '',
        description: json['description'] as String? ?? '',
        tip: json['tip'] as String?,
        letters: <PronunciationLetter>[
          for (final dynamic e in (json['letters'] as List<dynamic>?) ?? const <dynamic>[])
            if (e is Map<dynamic, dynamic>)
              PronunciationLetter.fromJson(e.cast<String, dynamic>()),
        ],
      );
}

/// One letter, with how to say it and what people get wrong.
@immutable
class PronunciationLetter {
  const PronunciationLetter({
    required this.letter,
    required this.transliteration,
    required this.sounds,
    this.mistake,
  });

  final String letter;
  final String transliteration;

  /// An everyday word containing the sound, chosen so the reader can hear it
  /// without a recording. This is what makes the guide work with no audio,
  /// which matters because there is none.
  final String sounds;

  /// The mistake this letter actually attracts. Present only where there is a
  /// specific one — a note saying "be careful" on every row teaches nothing.
  final String? mistake;

  factory PronunciationLetter.fromJson(Map<String, dynamic> json) => PronunciationLetter(
        letter: json['letter'] as String? ?? '',
        transliteration: json['translit'] as String? ?? '',
        sounds: json['sounds'] as String? ?? '',
        mistake: json['mistake'] as String?,
      );
}

/// A rule that applies across the script rather than to one letter.
@immutable
class PronunciationRule {
  const PronunciationRule({
    required this.title,
    required this.body,
    this.example,
    this.exampleTransliteration,
  });

  final String title;
  final String body;
  final String? example;
  final String? exampleTransliteration;

  factory PronunciationRule.fromJson(Map<String, dynamic> json) => PronunciationRule(
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        example: json['example'] as String?,
        exampleTransliteration: json['exampleTranslit'] as String?,
      );
}

/// The whole pronunciation guide.
@immutable
class PronunciationGuide {
  const PronunciationGuide({
    required this.vowels,
    required this.groups,
    required this.rules,
  });

  const PronunciationGuide.empty()
      : vowels = const <PronunciationLetter>[],
        groups = const <ArticulationGroup>[],
        rules = const <PronunciationRule>[];

  final List<PronunciationLetter> vowels;
  final List<ArticulationGroup> groups;
  final List<PronunciationRule> rules;

  bool get isEmpty => vowels.isEmpty && groups.isEmpty && rules.isEmpty;

  factory PronunciationGuide.fromJson(Map<String, dynamic> json) => PronunciationGuide(
        vowels: <PronunciationLetter>[
          for (final dynamic e in (json['vowels'] as List<dynamic>?) ?? const <dynamic>[])
            if (e is Map<dynamic, dynamic>)
              PronunciationLetter.fromJson(e.cast<String, dynamic>()),
        ],
        groups: <ArticulationGroup>[
          for (final dynamic e in (json['groups'] as List<dynamic>?) ?? const <dynamic>[])
            if (e is Map<dynamic, dynamic>)
              ArticulationGroup.fromJson(e.cast<String, dynamic>()),
        ],
        rules: <PronunciationRule>[
          for (final dynamic e in (json['rules'] as List<dynamic>?) ?? const <dynamic>[])
            if (e is Map<dynamic, dynamic>)
              PronunciationRule.fromJson(e.cast<String, dynamic>()),
        ],
      );
}

// ---------------------------------------------------------------------------
// Kids
// ---------------------------------------------------------------------------

/// A shloka prepared for a child.
///
/// ## Why this is authored rather than filtered
///
/// The obvious implementation is a flag on [ContentModel] — "show this one to
/// children" — and it would be wrong. What makes a verse work for a seven-year
/// old is not that it is short: it is that somebody has written a meaning in
/// words a seven-year old uses, and given it a reason to matter. `त्वमेव माता
/// च पिता त्वमेव` with its adult Hindi gloss is not a children's verse. The
/// same Sanskrit with *"you are my mother and my father too"* is.
///
/// So a kids entry points at real content by id — the Sanskrit, the audio and
/// the bookmark all stay shared — and adds the layer that had to be written by
/// hand.
@immutable
class KidsEntry {
  const KidsEntry({
    required this.contentId,
    required this.title,
    required this.emoji,
    required this.simpleMeaning,
    required this.whenToSay,
    required this.line,
    this.story,
    this.ageFrom = 4,
  });

  /// The real shloka this stands in front of.
  final String contentId;

  /// A child-facing title, usually plainer than the content's own.
  final String title;

  final String emoji;

  /// The meaning in the simplest true words available. Not a summary of the
  /// scholarly gloss — a fresh, plain rendering.
  final String simpleMeaning;

  /// When you would actually say this: before eating, before sleeping, when
  /// you are frightened. A child learns an occasion far more readily than a
  /// category.
  final String whenToSay;

  /// The one line worth memorising first, in Devanagari. Learning a
  /// forty-verse Chalisa starts with being able to say one line of it.
  final String line;

  /// The story behind it, where there is one worth telling in three sentences.
  final String? story;

  /// Rough lower age. Advisory, and shown as "from 4" rather than as a gate —
  /// nothing here is withheld from anybody.
  final int ageFrom;

  factory KidsEntry.fromJson(Map<String, dynamic> json) => KidsEntry(
        contentId: json['contentId'] as String? ?? '',
        title: json['title'] as String? ?? '',
        emoji: json['emoji'] as String? ?? '🌸',
        simpleMeaning: json['simpleMeaning'] as String? ?? '',
        whenToSay: json['whenToSay'] as String? ?? '',
        line: json['line'] as String? ?? '',
        story: json['story'] as String?,
        ageFrom: (json['ageFrom'] as num?)?.toInt() ?? 4,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'contentId': contentId,
        'title': title,
        'emoji': emoji,
        'simpleMeaning': simpleMeaning,
        'whenToSay': whenToSay,
        'line': line,
        if (story != null) 'story': story,
        'ageFrom': ageFrom,
      };

  bool get isUsable =>
      contentId.isNotBlank &&
      title.isNotBlank &&
      simpleMeaning.isNotBlank &&
      line.isNotBlank;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is KidsEntry && other.contentId == contentId;

  @override
  int get hashCode => contentId.hashCode;
}
