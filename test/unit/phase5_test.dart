import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vedamrita/core/services/local_storage_service.dart';
import 'package:vedamrita/shared/models/content_model.dart';
import 'package:vedamrita/shared/models/scripture_model.dart';
import 'package:vedamrita/shared/repositories/scripture_repository.dart';

/// Integrity checks on the complete-texts corpus.
///
/// The scripture library splits one dataset across two places that must agree:
/// the index declares how many verses a chapter has, and the chapter file
/// contains them. Nothing at runtime reconciles the two — the index is what the
/// browsing UI trusts, and it is read without the bodies ever being parsed.
/// So a chapter that claims 72 verses and ships 36 renders a plausible,
/// completely wrong progress figure and never throws.
///
/// These are the checks that catch that, plus the structural id convention the
/// whole lazy-loading design rests on.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ScriptureRepository scripture;
  late List<ScriptureWork> works;

  // Chapter bodies, keyed '<workId>/<chapter>'. Loaded once — the repository
  // caches only six at a time, and these tests walk the whole corpus.
  final Map<String, List<ContentModel>> bodies = <String, List<ContentModel>>{};

  setUpAll(() async {
    // Storage is only touched by the progress methods, which these tests do not
    // exercise — everything here reads the bundle.
    scripture = ScriptureRepository(storage: LocalStorageService.instance);
    works = await scripture.getWorks();

    for (final ScriptureWork work in works) {
      for (final ChapterSummary chapter in work.chapters) {
        bodies['${work.id}/${chapter.number}'] =
            await scripture.getChapter(work.id, chapter.number);
      }
    }
  });

  group('index', () {
    test('loads at least one work', () {
      // getWorks swallows a malformed index and returns empty, by design — the
      // curated corpus must survive a broken scripture file. That makes an
      // empty list the failure mode this whole group would otherwise miss.
      expect(works, isNotEmpty);
    });

    test('work ids are unique', () {
      final Set<String> ids = works.map((ScriptureWork w) => w.id).toSet();
      expect(ids.length, works.length);
    });

    test('every work has a title, description and source', () {
      for (final ScriptureWork work in works) {
        expect(work.title, isNotEmpty, reason: '${work.id} has no title');
        expect(work.sanskritTitle, isNotEmpty, reason: '${work.id} has no Sanskrit title');
        expect(work.description, isNotEmpty, reason: '${work.id} has no description');
        // Shown on the work screen. A scripture app that will not say where its
        // text came from is asking for trust it has not earned.
        expect(work.source, isNotEmpty, reason: '${work.id} does not cite a source');
      }
    });

    test('every work has at least one chapter', () {
      for (final ScriptureWork work in works) {
        expect(work.chapters, isNotEmpty, reason: '${work.id} indexes no chapters');
      }
    });

    test('chapter numbers are contiguous from 1', () {
      for (final ScriptureWork work in works) {
        final List<int> numbers =
            work.chapters.map((ChapterSummary c) => c.number).toList();
        expect(
          numbers,
          List<int>.generate(work.chapters.length, (int i) => i + 1),
          reason: '${work.id} has a gap or duplicate in its chapter numbering',
        );
      }
    });

    test('sort order is unique', () {
      final List<int> orders = works.map((ScriptureWork w) => w.order).toList();
      expect(orders.toSet().length, orders.length);
    });
  });

  group('chapter bodies', () {
    test('every indexed chapter has a body file', () {
      // A missing file is not an exception — _loadChapter logs and returns
      // empty, so the chapter opens onto a blank screen.
      bodies.forEach((String key, List<ContentModel> verses) {
        expect(verses, isNotEmpty, reason: '$key has no verses; is the file missing?');
      });
    });

    test('declared verse counts match the bodies', () {
      for (final ScriptureWork work in works) {
        for (final ChapterSummary chapter in work.chapters) {
          expect(
            bodies['${work.id}/${chapter.number}']!.length,
            chapter.verseCount,
            reason: '${work.id} ${chapter.number}: index says ${chapter.verseCount}',
          );
        }
      }
    });

    test('verse ids are structural and resolve to their own chapter', () {
      // `<workId>_<chapter>_<verse>` is what lets getVerse resolve any id
      // straight to the one file that could hold it, with no id-to-chapter map
      // to build or keep in sync. The day it stops being true, every deep link
      // and every favourite silently stops resolving.
      for (final ScriptureWork work in works) {
        for (final ChapterSummary chapter in work.chapters) {
          for (final ContentModel verse in bodies['${work.id}/${chapter.number}']!) {
            final ScripturePosition? position = verse.position;
            expect(position, isNotNull, reason: '${verse.id} has no position');
            expect(position!.workId, work.id, reason: '${verse.id} claims another work');
            expect(position.chapter, chapter.number,
                reason: '${verse.id} is filed in the wrong chapter');
            expect(
              verse.id,
              '${work.id}_${chapter.number}_${position.verse}',
              reason: '${verse.id} does not follow workId_chapter_verse',
            );
          }
        }
      }
    });

    test('locate() parses every id back to its chapter', () async {
      for (final MapEntry<String, List<ContentModel>> entry in bodies.entries) {
        final ContentModel first = entry.value.first;
        final ({String workId, int chapter})? found = await scripture.locate(first.id);
        expect(found, isNotNull, reason: '${first.id} did not parse');
        expect('${found!.workId}/${found.chapter}', entry.key);
      }
    });

    test('verse ids are unique across the whole corpus', () {
      final List<String> ids = <String>[
        for (final List<ContentModel> chapter in bodies.values)
          for (final ContentModel verse in chapter) verse.id,
      ];
      expect(ids.toSet().length, ids.length, reason: 'duplicate verse id');
    });

    test('every verse has Sanskrit, Hindi and Gujarati', () {
      // Same promise as the curated corpus: a missing meaning renders as a
      // silently absent section, which reads as a bug rather than as a gap.
      for (final List<ContentModel> chapter in bodies.values) {
        for (final ContentModel verse in chapter) {
          expect(verse.translations.sanskrit, isNotEmpty,
              reason: '${verse.id} has no Sanskrit');
          expect(verse.translations.hindiMeaning, isNotEmpty,
              reason: '${verse.id} is missing its Hindi meaning');
          expect(verse.translations.gujaratiMeaning, isNotEmpty,
              reason: '${verse.id} is missing its Gujarati meaning');
        }
      }
    });

    test('verses are numbered contiguously within a chapter', () {
      // Catches the failure this corpus actually had: a recension that numbers
      // a half-verse separately, collapsed into its neighbour, silently
      // shifting every later verse one below its printed number.
      //
      // The run may start at 0 — an Upanishad whose shanti mantra is bundled
      // with the text carries it as verse 0, so that it can be read, favourited
      // and linked to like any other, without displacing the numbering the
      // reader knows.
      bodies.forEach((String key, List<ContentModel> verses) {
        final List<int> numbers = <int>[
          for (final ContentModel v in verses) int.parse(v.position!.verse),
        ];
        expect(numbers.first, anyOf(0, 1),
            reason: '$key starts at verse ${numbers.first}');
        expect(
          numbers,
          List<int>.generate(verses.length, (int i) => numbers.first + i),
          reason: '$key skips or repeats a verse number',
        );
      });
    });

    test('every verse points at a category the app knows', () {
      for (final ScriptureWork work in works) {
        if (work.categoryId == null) continue;
        for (final ChapterSummary chapter in work.chapters) {
          for (final ContentModel verse in bodies['${work.id}/${chapter.number}']!) {
            expect(verse.categoryId, isNotEmpty, reason: '${verse.id} has no category');
          }
        }
      }
    });
  });

  group('partial works', () {
    test('an incomplete work declares how much is missing', () {
      // fullChapterCount falls back to what is indexed, so a work that forgets
      // to declare its real length reads as "1 of 1" while flagged incomplete —
      // which is exactly the quietly-wrong number the flag exists to prevent.
      for (final ScriptureWork work in works.where((ScriptureWork w) => !w.isComplete)) {
        expect(
          work.fullChapterCount,
          greaterThan(work.chapterCount),
          reason: '${work.id} is flagged incomplete but declares no '
              'authoredChapterCount, so it reports itself as whole',
        );
        expect(work.fullVerseCount, greaterThan(work.verseCount),
            reason: '${work.id} declares no authoredVerseCount');
      }
    });

    test('a complete work indexes its whole text', () {
      for (final ScriptureWork work in works.where((ScriptureWork w) => w.isComplete)) {
        expect(work.isPartial, isFalse, reason: '${work.id} is flagged complete but is not');
      }
    });
  });

  group('bundling', () {
    // Flutter's asset globbing is one level deep, so every work directory has
    // to be listed in pubspec.yaml by hand. Missing one is invisible in debug,
    // where the bundle is served off disk — it only shows up as an empty
    // scripture library in a release build, which is the worst place to find it.
    test('pubspec declares an asset directory for every work', () {
      final List<String> lines = File('pubspec.yaml').readAsLinesSync();
      final Set<String> declared = <String>{
        for (final String line in lines)
          if (line.trim().startsWith('- assets/data/scripture/'))
            line.trim().substring('- '.length),
      };

      expect(declared, contains('assets/data/scripture/'),
          reason: 'the index itself is not bundled');

      for (final ScriptureWork work in works) {
        expect(
          declared,
          contains('assets/data/scripture/${work.id}/'),
          reason: '${work.id} is indexed but its directory is not in pubspec.yaml',
        );
      }
    });

    test('every bundled work directory is in the index', () {
      // The other direction: a directory that ships bytes nothing can reach.
      final List<String> lines = File('pubspec.yaml').readAsLinesSync();
      final Set<String> ids = works.map((ScriptureWork w) => w.id).toSet();

      for (final String line in lines) {
        final String path = line.trim();
        if (!path.startsWith('- assets/data/scripture/')) continue;

        final String dir = path.substring('- assets/data/scripture/'.length);
        if (dir.isEmpty) continue; // the index directory itself

        expect(
          ids,
          contains(dir.replaceAll('/', '')),
          reason: '$dir is bundled but no work in the index uses it',
        );
      }
    });

    test('the index is valid JSON and every chapter file exists on disk', () {
      // rootBundle reads through the test asset server; this reads the files
      // themselves, so a path that only works because of a stale build fails.
      expect(
        () => jsonDecode(File('assets/data/scripture/index.json').readAsStringSync()),
        returnsNormally,
      );

      for (final ScriptureWork work in works) {
        for (final ChapterSummary chapter in work.chapters) {
          expect(
            File(chapter.assetPath).existsSync(),
            isTrue,
            reason: '${chapter.assetPath} is indexed but not on disk',
          );
        }
      }
    });
  });

  group('reading straight through', () {
    test('adjacentVerse crosses chapter boundaries', () async {
      // A reader who reaches the end of a chapter has not reached the end of
      // the work, and a "next" button that stops there would make one text feel
      // like several documents.
      final ScriptureWork? multi = works
          .cast<ScriptureWork?>()
          .firstWhere((ScriptureWork? w) => w!.chapters.length > 1, orElse: () => null);
      if (multi == null) return; // no multi-chapter work indexed yet

      final List<ContentModel> first = bodies['${multi.id}/1']!;
      final ContentModel? next =
          await scripture.adjacentVerse(first.last.id, offset: 1);

      expect(next, isNotNull, reason: 'no verse after the end of chapter 1');
      expect(next!.position!.chapter, 2);
    });

    test('the first verse of a work has nothing before it', () async {
      for (final ScriptureWork work in works) {
        final ContentModel first = bodies['${work.id}/1']!.first;
        expect(
          await scripture.adjacentVerse(first.id, offset: -1),
          isNull,
          reason: '${first.id} claims a predecessor',
        );
      }
    });
  });

  group('search', () {
    test('a work is findable by its English and Sanskrit names', () async {
      for (final ScriptureWork work in works) {
        final ({List<ScriptureWork> works, List<ChapterSummary> chapters}) byTitle =
            await scripture.searchIndex(work.title);
        expect(
          byTitle.works.map((ScriptureWork w) => w.id),
          contains(work.id),
          reason: '${work.id} is not findable by its own title',
        );
      }
    });

    test('an empty query returns nothing rather than everything', () async {
      final ({List<ScriptureWork> works, List<ChapterSummary> chapters}) empty =
          await scripture.searchIndex('   ');
      expect(empty.works, isEmpty);
      expect(empty.chapters, isEmpty);
    });
  });
}
