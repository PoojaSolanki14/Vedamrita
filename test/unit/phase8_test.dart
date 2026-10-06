import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vedamrita/core/constants/app_constants.dart';
import 'package:vedamrita/core/helpers/devanagari.dart';
import 'package:vedamrita/core/l10n/app_strings.dart';
import 'package:vedamrita/core/services/speech_service.dart';
import 'package:vedamrita/core/theme/app_colors.dart';
import 'package:vedamrita/core/theme/app_typography.dart';
import 'package:vedamrita/shared/models/app_settings.dart';
import 'package:vedamrita/shared/models/category_model.dart';
import 'package:vedamrita/shared/models/content_model.dart';
import 'package:vedamrita/shared/models/learning_model.dart';
import 'package:vedamrita/shared/models/video_model.dart';
import 'package:vedamrita/shared/repositories/seed_data_source.dart';

/// The learning layer: script mechanics, and three datasets that point at
/// content by hand.
///
/// Two shapes of failure are covered here, and they are different.
///
/// The **script mechanics** are computed, so they are wrong in the way code is
/// wrong — a conjunct that splits in the wrong place is wrong for every verse
/// in the corpus at once, forever. Those tests use verses with a known correct
/// answer.
///
/// The **datasets** are authored, so they are wrong in the way JSON edited by
/// hand is wrong — an id that no longer resolves, a gloss with an empty field.
/// Those failures are silent: a kids card pointing at a deleted verse renders
/// perfectly and opens onto nothing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ===================================================================
  // Script mechanics
  // ===================================================================

  group('aksharas are the written unit, and bind correctly', () {
    test('a simple word splits one consonant at a time', () {
      expect(splitAksharas('नमः'), <String>['न', 'मः']);
    });

    test('a conjunct stays whole', () {
      // The whole point of the segmenter. Splitting ष्ण into ष and ण would put
      // a break where the script has none, and no reader's eye works that way.
      expect(splitAksharas('कृष्ण'), <String>['कृ', 'ष्ण']);
    });

    test('a three-consonant conjunct stays whole', () {
      expect(splitAksharas('त्र्यम्बकं'), <String>['त्र्य', 'म्ब', 'कं']);
    });

    test('ज्ञ and क्ष are single units', () {
      expect(splitAksharas('ज्ञानं'), <String>['ज्ञा', 'नं']);
      expect(splitAksharas('क्षमा'), <String>['क्ष', 'मा']);
    });

    test('a trailing halanta belongs to the unit it closes', () {
      // प्रचोदयात् ends on त्, not on a separate mark. A splitter that emitted
      // the virama alone would render a stray glyph at the end of half the
      // verses in the corpus.
      expect(splitAksharas('प्रचोदयात्').last, 'त्');
    });

    test('ॐ is indivisible', () {
      expect(splitAksharas('ॐ नमः'), <String>['ॐ', 'न', 'मः']);
    });

    test('avagraha is its own unit', () {
      // It marks a vowel elided from the *previous* word, so attaching it to
      // either neighbour would misstate which word lost the sound.
      expect(splitAksharas('सङ्गोऽस्तु'), <String>['स', 'ङ्गो', 'ऽ', 'स्तु']);
    });

    test('matras and nasal marks attach rather than standing alone', () {
      expect(splitAksharas('वरेण्यं'), <String>['व', 'रे', 'ण्यं']);
    });

    test('non-Devanagari is not counted as a unit', () {
      expect(splitAksharas('ॐ, नमः!').length, 3);
      expect(splitAksharas('hello'), isEmpty);
      expect(splitAksharas(''), isEmpty);
    });
  });

  group('aksharas are not metrical syllables', () {
    test('a written unit can straddle a spoken syllable boundary', () {
      // This is the claim the UI wording depends on, and it is about
      // *boundaries* rather than counts.
      //
      // तत्सवितुर्वरेण्यं is spoken tat-sa-vi-tur-va-re-ṇyaṁ. It is written
      // त · त्स · वि · तु · र्व · रे · ण्यं. The counts happen to agree, but
      // the second unit त्स spans the end of "tat" and the start of "sa", and
      // र्व spans "tur" and "va" — the divisions genuinely sit elsewhere.
      //
      // So the number must never be labelled "syllables" in the app. Anyone
      // about to do that has to change this test first.
      expect(
        splitAksharas('तत्सवितुर्वरेण्यं'),
        <String>['त', 'त्स', 'वि', 'तु', 'र्व', 'रे', 'ण्यं'],
      );
    });

    test('a halanted consonant only joins leftward when one follows', () {
      // र् binds to a following consonant as र्व, and stands alone when there
      // is nothing to bind to. Both are correct, and they give different unit
      // counts for what is the same sound — another reason not to call these
      // syllables.
      expect(splitAksharas('तुर्व'), <String>['तु', 'र्व']);
      expect(splitAksharas('तुर्'), <String>['तु', 'र्']);
    });
  });

  group('romanisation', () {
    test('a conjunct romanises with only the last consonant vocalised', () {
      expect(toIast('ण्य'), 'ṇya');
      expect(toIast('त्स'), 'tsa');
      expect(toIast('र्व'), 'rva');
    });

    test('a halanta suppresses the inherent vowel', () {
      expect(toIast('म्'), 'm');
      expect(toIast('त्'), 't');
    });

    test('matras displace the inherent vowel', () {
      expect(toIast('कृ'), 'kṛi');
      expect(toIast('धी'), 'dhī');
      expect(toIast('को'), 'ko');
    });

    test('anusvara and visarga carry through', () {
      expect(toIast('कं'), 'kaṁ');
      expect(toIast('नः'), 'naḥ');
      expect(toIast('स्वः'), 'svaḥ');
    });

    test('spaces and punctuation survive', () {
      // The bug this guards: dropping non-Devanagari while scanning turns a
      // whole line into one unbroken run of letters, which is unreadable and
      // looks like a rendering fault rather than a transliteration one.
      expect(toIast('सर्वे भवन्तु सुखिनः'), 'sarve bhavantu sukhinaḥ');
    });

    test('dandas become the pipes the bundled transliterations use', () {
      expect(toIast('नमः।'), 'namaḥ|');
      expect(toIast('नमः॥'), 'namaḥ||');
    });

    test('the generated form matches the convention the app already ships', () {
      // The bundled transliterations write ch for च, śh for श and ṣh for ष.
      // A computed line sitting beside an authored one that spells the same
      // sound differently teaches only that the app disagrees with itself.
      expect(toIast('प्रचोदयात्'), 'prachodayāt');
      expect(toIast('फलेषु'), 'phaleṣhu');
      expect(toIast('विष्णुं'), 'viṣhṇuṁ');
      expect(toIast('शान्तिः'), 'śhāntiḥ');
      expect(toIast('कदाचन'), 'kadāchana');
    });

    test('ॐ romanises as a word, not as its letters', () {
      expect(toIast('ॐ'), 'oṁ');
    });

    test('hasDevanagari gates the feature honestly', () {
      // The reader asks this before offering a pronunciation breakdown at all.
      expect(hasDevanagari('नमः'), isTrue);
      expect(hasDevanagari(''), isFalse);
      expect(hasDevanagari('namah'), isFalse);
      expect(hasDevanagari('।।'), isFalse, reason: 'punctuation alone is nothing to read');
    });

    test('lines split on dandas as well as newlines', () {
      expect(splitLines('ॐ असतो मा सद्गमय।\nतमसो मा ज्योतिर्गमय।').length, 2);
    });
  });

  // ===================================================================
  // The authored datasets
  // ===================================================================

  group('the learning datasets point at content that exists', () {
    late List<ContentModel> content;
    late Set<String> contentIds;
    late Map<String, WordByWord> glosses;
    late List<KidsEntry> kids;
    late PronunciationGuide guide;

    setUpAll(() async {
      final SeedDataSource seed = SeedDataSource();
      content = await seed.loadContent();
      contentIds = content.map((ContentModel c) => c.id).toSet();
      glosses = await seed.loadWordByWord();
      kids = await seed.loadKids();
      guide = await seed.loadPronunciation();
    });

    test('every word-by-word gloss points at a real verse', () {
      // The failure this catches is silent in the worst way: the reader simply
      // never shows the section, and nobody finds out the id was renamed.
      for (final String id in glosses.keys) {
        expect(contentIds, contains(id), reason: 'no content with id "$id"');
      }
    });

    test('every kids card points at a real verse', () {
      // Worse here than anywhere else in the app: a card a child taps that
      // opens onto "not found".
      for (final KidsEntry entry in kids) {
        expect(
          contentIds,
          contains(entry.contentId),
          reason: '"${entry.title}" points at missing content "${entry.contentId}"',
        );
      }
    });

    test('some glosses and some kids entries actually loaded', () {
      // Guards the whole chain — a renamed asset path, a JSON syntax error, a
      // missing pubspec entry — each of which fails to an empty list rather
      // than to an exception.
      expect(glosses, isNotEmpty);
      expect(kids, isNotEmpty);
      expect(guide.isEmpty, isFalse);
    });

    test('every gloss has both a Hindi and a Gujarati meaning', () {
      // The same three-script promise the seed tests enforce on the verses
      // themselves. A word row with an empty column renders as a blank cell.
      for (final MapEntry<String, WordByWord> entry in glosses.entries) {
        for (final WordGloss word in entry.value.words) {
          expect(word.devanagari, isNotEmpty, reason: '${entry.key} has a wordless row');
          expect(word.transliteration, isNotEmpty, reason: '${entry.key}/${word.devanagari}');
          expect(word.hindi, isNotEmpty, reason: '${entry.key}/${word.devanagari} has no Hindi');
          expect(
            word.gujarati,
            isNotEmpty,
            reason: '${entry.key}/${word.devanagari} has no Gujarati',
          );
        }
      }
    });

    test('every glossed word is actually Devanagari', () {
      // Catches a row pasted in from the transliteration column by mistake,
      // which reads as a plausible word and is in the wrong script.
      for (final MapEntry<String, WordByWord> entry in glosses.entries) {
        for (final WordGloss word in entry.value.words) {
          expect(
            hasDevanagari(word.devanagari),
            isTrue,
            reason: '${entry.key}: "${word.devanagari}" is not Devanagari',
          );
        }
      }
    });

    test('a gloss is never empty', () {
      // An empty list would open a section onto nothing. The loader drops
      // these; this asserts the loader is what enforces it.
      for (final WordByWord gloss in glosses.values) {
        expect(gloss.words, isNotEmpty, reason: '${gloss.contentId} glosses nothing');
      }
    });

    test('every kids entry has the line it asks a child to learn', () {
      for (final KidsEntry entry in kids) {
        expect(entry.simpleMeaning, isNotEmpty, reason: entry.contentId);
        expect(entry.whenToSay, isNotEmpty, reason: entry.contentId);
        expect(hasDevanagari(entry.line), isTrue, reason: '${entry.contentId} line');
      }
    });

    test('the line a child learns really occurs in the verse', () {
      // The one that catches a line typed from memory rather than copied. A
      // child taught a line that is not in the text will not find it when they
      // open the shloka.
      final Map<String, ContentModel> byId = <String, ContentModel>{
        for (final ContentModel c in content) c.id: c,
      };

      for (final KidsEntry entry in kids) {
        final ContentModel? verse = byId[entry.contentId];
        if (verse == null) continue;
        expect(
          verse.translations.sanskrit.contains(entry.line),
          isTrue,
          reason: '"${entry.line}" does not appear in ${entry.contentId}',
        );
      }
    });

    test('kids entries do not repeat a verse', () {
      final Set<String> ids = kids.map((KidsEntry e) => e.contentId).toSet();
      expect(ids.length, kids.length);
    });

    test('the pronunciation guide covers every articulation group', () {
      // Five places of articulation plus the semi-vowels. A missing row is a
      // whole class of sounds the guide silently never explains.
      final Set<String> ids =
          guide.groups.map((ArticulationGroup g) => g.id).toSet();
      for (final String required in <String>[
        'kanthya',
        'talavya',
        'murdhanya',
        'dantya',
        'oshthya',
      ]) {
        expect(ids, contains(required));
      }
    });

    test('every letter in the guide is a single written unit', () {
      // A row whose "letter" is two aksharas is a row that cannot be shown in
      // the letter grid without breaking the layout.
      for (final ArticulationGroup group in guide.groups) {
        for (final PronunciationLetter letter in group.letters) {
          expect(
            splitAksharas(letter.letter).length,
            1,
            reason: '${group.id}: "${letter.letter}" is not one unit',
          );
          expect(letter.sounds, isNotEmpty, reason: letter.letter);
        }
      }
      for (final PronunciationLetter vowel in guide.vowels) {
        expect(splitAksharas(vowel.letter).length, 1, reason: vowel.letter);
      }
    });

    test('the retroflex and dental rows are actually distinguished', () {
      // The single most important thing the guide has to teach, and the easiest
      // to leave as two identical descriptions.
      final ArticulationGroup retroflex =
          guide.groups.firstWhere((ArticulationGroup g) => g.id == 'murdhanya');
      final ArticulationGroup dental =
          guide.groups.firstWhere((ArticulationGroup g) => g.id == 'dantya');

      expect(retroflex.description, isNot(dental.description));
      expect(retroflex.letters.length, greaterThan(3));
      expect(dental.letters.length, greaterThan(3));
    });

    test('every rule carries a body, not just a heading', () {
      for (final PronunciationRule rule in guide.rules) {
        expect(rule.title, isNotEmpty);
        expect(rule.body.length, greaterThan(40), reason: rule.title);
      }
    });
  });

  group('the fonts are bundled, not fetched', () {
    late String pubspec;

    setUpAll(() async {
      pubspec = await File('pubspec.yaml').readAsString();
    });

    test('every family the code names is declared in pubspec', () {
      // A family name that does not match falls back to the platform default
      // without throwing. For the Latin faces that is a slightly different
      // look; for Devanagari and Gujarati it is missing or wrongly-shaped
      // glyphs on every screen in the app.
      for (final String family in AppFonts.all) {
        expect(
          pubspec,
          contains('family: $family'),
          reason: '$family is used in code but not declared in pubspec.yaml',
        );
      }
    });

    test('every declared font file actually exists', () {
      // A missing asset fails at build time on some platforms and silently at
      // runtime on others. Checking here means it fails in CI either way.
      final Iterable<RegExpMatch> assets =
          RegExp(r'asset: (assets/fonts/[^\s]+\.ttf)').allMatches(pubspec);

      expect(assets, isNotEmpty, reason: 'no font assets declared at all');
      for (final RegExpMatch match in assets) {
        final String path = match.group(1)!;
        expect(File(path).existsSync(), isTrue, reason: '$path is declared but missing');
      }
    });

    test('every weight the app asks for is bundled', () {
      // Flutter substitutes the nearest available weight without complaining,
      // so a missing 500 shows up as text that is subtly too light and nothing
      // else. These are the weights actually used across lib/.
      for (final int weight in <int>[400, 500, 600, 700, 800]) {
        expect(
          pubspec,
          contains('weight: $weight'),
          reason: 'weight $weight is used in code but not bundled',
        );
      }
    });

    test('google_fonts is not a dependency', () {
      // The point of bundling. Its runtime fetching is disabled by a flag, and
      // a flag is something a future change can flip back without anyone
      // noticing that a first launch in airplane mode is a case this app has
      // to handle.
      //
      // Matched as a dependency line rather than as a substring, so the comment
      // in pubspec explaining *why* it was dropped does not fail this.
      expect(
        RegExp(r'^\s+google_fonts:', multiLine: true).hasMatch(pubspec),
        isFalse,
      );
    });
  });

  group('a text knows what language it is in', () {
    test('everything defaults to Sanskrit', () {
      // The whole reason this could be added without touching thirteen content
      // files and seven hundred Gita verses.
      final ContentModel item = ContentModel.fromJson(const <String, dynamic>{
        'id': 'x',
        'translations': <String, dynamic>{'sanskrit': 'ॐ'},
      });
      expect(item.originalLanguage, SourceLanguage.sanskrit);
    });

    test('the default is not written back out', () {
      // Round-tripping the bundled corpus must not add a field to every record
      // that says what was already assumed.
      const ContentModel item = ContentModel(
        id: 'x',
        categoryId: 'c',
        title: 't',
        subtitle: 's',
        translations: Translations(sanskrit: 'ॐ', hindiMeaning: 'h', gujaratiMeaning: 'g'),
        order: 1,
      );
      expect(item.toJson().containsKey('originalLanguage'), isFalse);
    });

    test('a non-default language round-trips', () {
      const ContentModel item = ContentModel(
        id: 'x',
        categoryId: 'khodiyar',
        title: 't',
        subtitle: 's',
        translations: Translations(sanskrit: 'જય', hindiMeaning: 'h', gujaratiMeaning: 'g'),
        order: 1,
        originalLanguage: SourceLanguage.gujarati,
      );
      expect(
        ContentModel.fromJson(item.toJson()).originalLanguage,
        SourceLanguage.gujarati,
      );
    });

    test('an unknown language falls back rather than throwing', () {
      // A record written by a newer build must still open in an older one.
      expect(SourceLanguage.fromId('marathi'), SourceLanguage.sanskrit);
      expect(SourceLanguage.fromId(null), SourceLanguage.sanskrit);
    });

    test('each language names the script it needs', () {
      // Getting this wrong is missing glyphs, not a different look.
      expect(SourceLanguage.gujarati.script, SourceScript.gujarati);
      expect(SourceLanguage.sanskrit.script, SourceScript.devanagari);
      expect(SourceLanguage.awadhi.script, SourceScript.devanagari);
    });

    test('every language has a distinct heading', () {
      final Set<String> headings =
          SourceLanguage.values.map((SourceLanguage l) => l.sectionLabel).toSet();
      expect(headings.length, SourceLanguage.values.length);
    });
  });

  group('speech is honest about what it cannot say', () {
    test('Sanskrit and Awadhi are flagged as borrowed voices', () {
      // No engine speaks either. The reader is told rather than left to wonder
      // why the visarga softened.
      expect(SpeechService.isApproximate(SourceLanguage.sanskrit), isTrue);
      expect(SpeechService.isApproximate(SourceLanguage.awadhi), isTrue);
    });

    test('Hindi and Gujarati are not', () {
      expect(SpeechService.isApproximate(SourceLanguage.hindi), isFalse);
      expect(SpeechService.isApproximate(SourceLanguage.gujarati), isFalse);
    });

    test('the female-voice guess is a name heuristic, and only orders a list', () {
      // Android exposes no gender field. These identifiers come from Google's
      // own voice-pack naming and are a preference, never a claim.
      expect(
        const SpeechVoice(name: 'hi-in-x-hia-local', locale: 'hi-IN').looksFemale,
        isTrue,
      );
      expect(
        const SpeechVoice(name: 'gu-in-x-guf-local', locale: 'gu-IN').looksFemale,
        isTrue,
      );
      expect(
        const SpeechVoice(name: 'hi-in-x-hid-local', locale: 'hi-IN').looksFemale,
        isFalse,
      );
    });

    test('only the loaded section reports a state', () {
      // The bug this guards: reading "is something speaking" without checking
      // *what* leaves every speaker on the screen showing a pause icon while
      // one of them plays.
      const SpeechTarget playing =
          SpeechTarget(contentId: 'x', section: SpeechSection.original);
      const SpeechTarget other =
          SpeechTarget(contentId: 'x', section: SpeechSection.gujarati);

      const SpeechStatus status =
          SpeechStatus(target: playing, state: SpeechState.speaking);

      expect(status.stateOf(playing), SpeechState.speaking);
      expect(status.stateOf(other), SpeechState.idle);
    });

    test('paused is a state of its own, not a kind of idle', () {
      // Pause has to survive as a distinct state or the button cannot offer
      // "continue" — it would restart the verse from the top instead.
      const SpeechTarget t =
          SpeechTarget(contentId: 'x', section: SpeechSection.original);
      const SpeechStatus paused =
          SpeechStatus(target: t, state: SpeechState.paused);

      expect(paused.stateOf(t), SpeechState.paused);
      expect(paused.stateOf(t), isNot(SpeechState.idle));
      expect(const SpeechStatus.idle().stateOf(t), SpeechState.idle);
    });

    test('a speech target distinguishes the sections of one verse', () {
      // Otherwise tapping the Gujarati speaker lights up the Sanskrit one too.
      const SpeechTarget a =
          SpeechTarget(contentId: 'x', section: SpeechSection.original);
      const SpeechTarget b =
          SpeechTarget(contentId: 'x', section: SpeechSection.gujarati);
      expect(a, isNot(b));
      expect(
        a,
        const SpeechTarget(contentId: 'x', section: SpeechSection.original),
      );
    });
  });

  _videoTests();
  _artTests();
  _languageTests();
  _highlightTests();

  group('models degrade rather than throw', () {
    test('a gloss with missing fields parses to empties', () {
      final WordGloss gloss = WordGloss.fromJson(const <String, dynamic>{});
      expect(gloss.devanagari, isEmpty);
      expect(gloss.english, isNull);
    });

    test('a kids entry missing its essentials is not usable', () {
      // The loader drops these rather than rendering a card that says nothing.
      const KidsEntry blank = KidsEntry(
        contentId: '',
        title: '',
        emoji: '🌸',
        simpleMeaning: '',
        whenToSay: '',
        line: '',
      );
      expect(blank.isUsable, isFalse);
    });

    test('a word gloss answers in the reader\'s own language', () {
      const WordGloss gloss = WordGloss(
        devanagari: 'सर्वे',
        transliteration: 'sarve',
        hindi: 'सब',
        gujarati: 'સર્વ',
      );
      expect(gloss.forLanguage(AppLanguage.hindi), 'सब');
      expect(gloss.forLanguage(AppLanguage.gujarati), 'સર્વ');
    });
  });
}

/// Video attachment: URL parsing, and the data pointing at real verses.
///
/// The parser is the part that matters. Links are pasted by a human from a
/// browser in half a dozen shapes, and an id that parses *almost* right is a
/// player that renders black — which looks like a broken app rather than a
/// mistyped line in a JSON file.
void _videoTests() {
  group('a pasted YouTube link resolves to an id', () {
    test('the standard watch URL', () {
      expect(
        YoutubeVideo.parseId('https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
        'dQw4w9WgXcQ',
      );
    });

    test('a share link', () {
      expect(YoutubeVideo.parseId('https://youtu.be/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    });

    test('a link with a timestamp and tracking junk', () {
      // What actually comes off the share sheet.
      expect(
        YoutubeVideo.parseId(
          'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42s&si=abcdef',
        ),
        'dQw4w9WgXcQ',
      );
    });

    test('embed, shorts and live forms', () {
      for (final String url in <String>[
        'https://www.youtube.com/embed/dQw4w9WgXcQ',
        'https://www.youtube.com/shorts/dQw4w9WgXcQ',
        'https://www.youtube.com/live/dQw4w9WgXcQ',
      ]) {
        expect(YoutubeVideo.parseId(url), 'dQw4w9WgXcQ', reason: url);
      }
    });

    test('a bare id passes through', () {
      expect(YoutubeVideo.parseId('dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    });

    test('surrounding whitespace is tolerated', () {
      expect(YoutubeVideo.parseId('  https://youtu.be/dQw4w9WgXcQ  '), 'dQw4w9WgXcQ');
    });

    test('anything unparseable yields empty rather than a guess', () {
      // A half-right id is worse than none: it builds a player that fails at
      // runtime instead of a row the loader drops and this test catches.
      for (final String bad in <String>[
        '',
        'not a url',
        'https://vimeo.com/12345',
        'https://www.youtube.com/watch?v=tooshort',
        'https://www.youtube.com/',
      ]) {
        expect(YoutubeVideo.parseId(bad), isEmpty, reason: bad);
      }
    });

    test('a video without a usable id is not usable', () {
      const YoutubeVideo broken = YoutubeVideo(id: '', title: 'Something');
      expect(broken.isUsable, isFalse);

      const YoutubeVideo untitled = YoutubeVideo(id: 'dQw4w9WgXcQ', title: '');
      expect(untitled.isUsable, isFalse);
    });

    test('the thumbnail is derived from the id', () {
      const YoutubeVideo v = YoutubeVideo(id: 'dQw4w9WgXcQ', title: 'x');
      expect(v.thumbnailUrl, contains('dQw4w9WgXcQ'));
    });
  });

  group('the video file stays consistent with the corpus', () {
    late List<VideoAttachment> videos;
    late Set<String> contentIds;
    late Set<String> categoryIds;

    setUpAll(() async {
      final SeedDataSource seed = SeedDataSource();
      videos = await seed.loadVideos();
      contentIds = (await seed.loadContent()).map((ContentModel c) => c.id).toSet();
      categoryIds =
          (await seed.loadCategories()).map((CategoryModel c) => c.id).toSet();
    });

    test('every attachment names exactly one target', () {
      // Naming both, or neither, is ambiguous rather than merely wrong — the
      // loader drops those, and this asserts none were silently dropped.
      for (final VideoAttachment a in videos) {
        expect(
          (a.contentId == null) != (a.categoryId == null),
          isTrue,
          reason: 'attachment names ${a.contentId} and ${a.categoryId}',
        );
      }
    });

    test('every shloka attachment points at a real verse', () {
      for (final VideoAttachment a in videos) {
        if (a.contentId case final String id) {
          expect(contentIds, contains(id), reason: 'no shloka "$id"');
        }
      }
    });

    test('every category attachment points at a real category', () {
      // The failure this catches is silent: a typo'd category id produces a
      // group that never renders, and nobody notices the videos are missing.
      for (final VideoAttachment a in videos) {
        if (a.categoryId case final String id) {
          expect(categoryIds, contains(id), reason: 'no category "$id"');
        }
      }
    });

    test('no attached video has an unparseable id', () {
      // The loader drops these; this asserts none were silently dropped, which
      // is the difference between "no videos yet" and "your links were wrong".
      for (final VideoAttachment a in videos) {
        for (final YoutubeVideo v in a.videos) {
          expect(
            v.isUsable,
            isTrue,
            reason: '${a.contentId ?? a.categoryId}: "${v.title}"',
          );
        }
      }
    });

    test('no video is attached twice', () {
      // The same recording under two headings looks like a duplicate rather
      // than like two deliberate placements.
      final List<String> ids = <String>[
        for (final VideoAttachment a in videos)
          for (final YoutubeVideo v in a.videos) v.id,
      ];
      expect(ids.toSet().length, ids.length, reason: 'a video id repeats');
    });
  });
}

/// Deity artwork: the map must point at files that exist and are bundled.
void _artTests() {
  group('deity artwork', () {
    test('every art entry points at a file that exists', () {
      // A missing asset does not throw — the card falls back to its gradient —
      // so a typo'd path is invisible until someone notices one category looks
      // different from the rest.
      for (final MapEntry<String, String> e in AppColors.deityArt.entries) {
        expect(
          File(e.value).existsSync(),
          isTrue,
          reason: '${e.key} points at missing ${e.value}',
        );
      }
    });

    test('the images directory is declared in pubspec', () {
      // Invisible in debug, where assets are served off disk, and showing up
      // only as a Library of blank gradients in a release build — the same
      // failure mode the scripture directories have a test for.
      final String pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('assets/images/'));
    });

    test('artwork is optional and its absence is a supported answer', () {
      // The gradients are the fallback, not a placeholder waiting to be
      // replaced. Art arriving one deity at a time has to keep working.
      expect(AppColors.artFor('navagraha'), isNull);
      expect(AppColors.artFor('not_a_category'), isNull);
      expect(AppColors.artFor('shiva'), isNotNull);
    });

    test('every art key is a real category', () async {
      final Set<String> ids = (await SeedDataSource().loadCategories())
          .map((CategoryModel c) => c.id)
          .toSet();
      for (final String key in AppColors.deityArt.keys) {
        expect(ids, contains(key), reason: 'no category "$key"');
      }
    });
  });
}

/// The interface language: a setting, and a complete set of translations.
void _languageTests() {
  group('interface language', () {
    test('every language has a complete string set', () {
      // The compiler already guarantees this — an abstract class with getters
      // cannot be implemented halfway. The test is here to state the guarantee
      // out loud, and to fail loudly if someone converts it to a map.
      for (final UiLanguage language in UiLanguage.values) {
        final Strings s = Strings.of(language);
        expect(s.navHome, isNotEmpty, reason: language.id);
        expect(s.navLibrary, isNotEmpty, reason: language.id);
        expect(s.navWatch, isNotEmpty, reason: language.id);
        expect(s.navFavorites, isNotEmpty, reason: language.id);
        expect(s.navSettings, isNotEmpty, reason: language.id);
        expect(s.appLanguage, isNotEmpty, reason: language.id);
      }
    });

    test('no two languages share a translation', () {
      // Catches a copy-paste that left the English in a Gujarati class — which
      // compiles, renders, and is invisible to anyone reviewing in English.
      final Set<String> homes =
          UiLanguage.values.map((UiLanguage l) => Strings.of(l).navHome).toSet();
      expect(homes.length, UiLanguage.values.length);
    });

    test('each language names itself in its own script', () {
      // A picker offering "Gujarati" in Latin letters is unreadable by exactly
      // the person choosing Gujarati.
      expect(UiLanguage.gujarati.nativeLabel, 'ગુજરાતી');
      expect(UiLanguage.hindi.nativeLabel, 'हिंदी');
    });

    test('an unchosen language falls back to the meaning, never to English', () {
      // A fresh install must open in a language its reader can use. Defaulting
      // to English would greet most of this app's audience with a screen they
      // cannot read.
      expect(UiLanguage.from(AppLanguage.gujarati), UiLanguage.gujarati);
      expect(UiLanguage.from(AppLanguage.hindi), UiLanguage.hindi);
      expect(UiLanguage.from(AppLanguage.sanskrit), UiLanguage.hindi);
    });

    test('an unknown stored id resolves to null rather than a guess', () {
      // Null means "not chosen", which the provider turns into the meaning
      // language. Guessing English here would silently switch someone's app.
      expect(UiLanguage.fromId('marathi'), isNull);
      expect(UiLanguage.fromId(null), isNull);
      expect(UiLanguage.fromId('gujarati'), UiLanguage.gujarati);
    });

    test('choosing a language marks the account dirty', () {
      // Which language someone reads is a fact about the person, so it has to
      // reach their other devices — unlike theme, which is a fact about the
      // room they are in.
      const AppSettings base = AppSettings();
      expect(
        base.copyWith(interfaceLanguage: UiLanguage.gujarati).accountFingerprint,
        isNot(base.accountFingerprint),
      );
    });

    test('counts inflect rather than concatenating', () {
      // '$n ' + word gives "1 videos" in English and worse in Gujarati.
      for (final UiLanguage language in UiLanguage.values) {
        final Strings s = Strings.of(language);
        expect(s.videoCount(1), isNot(s.videoCount(2)), reason: language.id);
        expect(s.itemCount(1), isNot(s.itemCount(5)), reason: language.id);
      }
    });
  });
}

/// Follow-along highlighting: the range must belong to the right section.
void _highlightTests() {
  group('spoken-word highlighting', () {
    const SpeechTarget sanskrit =
        SpeechTarget(contentId: 'x', section: SpeechSection.original);
    const SpeechTarget hindi =
        SpeechTarget(contentId: 'x', section: SpeechSection.hindi);

    test('only the section being spoken gets a range', () {
      // The bug this guards: highlighting by position alone lights the same
      // offset in every section on the screen at once.
      const SpeechStatus status = SpeechStatus(
        target: sanskrit,
        state: SpeechState.speaking,
        wordStart: 4,
        wordEnd: 9,
      );

      expect(status.rangeFor(sanskrit), (4, 9));
      expect(status.rangeFor(hindi), isNull);
    });

    test('a paused verse has no highlight', () {
      // A word left lit while nothing is speaking reads as the voice being
      // stuck on it.
      const SpeechStatus paused = SpeechStatus(
        target: sanskrit,
        state: SpeechState.paused,
        wordStart: 4,
        wordEnd: 9,
      );
      expect(paused.rangeFor(sanskrit), isNull);
    });

    test('an engine that reports no position simply does not highlight', () {
      // onRangeStart needs API 26 and engine support. Where it is absent the
      // text renders plain — a guessed highlight would pull a reader following
      // along to the wrong line, which is worse than none.
      const SpeechStatus noRange =
          SpeechStatus(target: sanskrit, state: SpeechState.speaking);
      expect(noRange.rangeFor(sanskrit), isNull);
    });

    test('a degenerate range is rejected rather than rendered', () {
      // end <= start would produce an empty or reversed substring, and
      // substring throws inside build — taking the whole verse down to light
      // one word.
      const SpeechStatus bad = SpeechStatus(
        target: sanskrit,
        state: SpeechState.speaking,
        wordStart: 9,
        wordEnd: 9,
      );
      expect(bad.rangeFor(sanskrit), isNull);
    });

    test('idle reports nothing for anyone', () {
      expect(const SpeechStatus.idle().rangeFor(sanskrit), isNull);
    });
  });
}
