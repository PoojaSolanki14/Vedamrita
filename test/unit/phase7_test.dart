import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vedamrita/shared/models/admin_models.dart';
import 'package:vedamrita/shared/models/category_model.dart';
import 'package:vedamrita/shared/models/content_model.dart';
import 'package:vedamrita/shared/models/festival_model.dart';
import 'package:vedamrita/shared/repositories/seed_data_source.dart';

/// The admin panel, in the parts that can be wrong without anything throwing.
///
/// An admin panel has one failure mode that matters: it publishes data the app
/// cannot render, to every device, instantly. The validators are the only thing
/// standing in the way, and they run against records no test suite will ever
/// see — so what is tested here is the *rules*, not any particular record.
///
/// The organising claim of the whole feature is asserted at the bottom: **the
/// panel must not be able to author data the seed tests would reject.** Two
/// rule sets that drift apart would leave the bundled corpus checked and the
/// live corpus — the one nobody reviews before it ships — unchecked.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // -------------------------------------------------------------------
  // Fixtures
  // -------------------------------------------------------------------

  const Set<String> categories = <String>{'hanuman', 'shiva', 'bhagavad_gita'};
  const Set<String> contentIds = <String>{'hanuman_chalisa', 'shiva_tandava'};

  ContentModel content({
    String id = 'new_shloka',
    String categoryId = 'hanuman',
    String title = 'A title',
    String subtitle = 'A subtitle',
    String sanskrit = 'ॐ',
    String hindi = 'अर्थ',
    String gujarati = 'અર્થ',
    String? transliteration = 'om',
    int order = 1,
    String? audioUrl,
    List<String> tags = const <String>['tag'],
  }) =>
      ContentModel(
        id: id,
        categoryId: categoryId,
        title: title,
        subtitle: subtitle,
        translations: Translations(
          sanskrit: sanskrit,
          hindiMeaning: hindi,
          gujaratiMeaning: gujarati,
          transliteration: transliteration,
        ),
        order: order,
        audioUrl: audioUrl,
        tags: tags,
      );

  List<ValidationIssue> validate(ContentModel draft, {bool isNew = true}) =>
      ContentValidator.validate(
        draft,
        categoryIds: categories,
        contentIds: contentIds,
        isNew: isNew,
      );

  // ===================================================================
  // Content
  // ===================================================================

  group('a shloka cannot be published half-translated', () {
    test('a valid draft passes with no errors', () {
      expect(validate(content()).hasErrors, isFalse);
    });

    test('a missing Gujarati meaning blocks the save', () {
      // The app's stated promise is three scripts. A missing meaning renders as
      // a silently absent section, which reads to the user as a broken screen
      // rather than as missing data — so this is fatal, exactly as the seed
      // test treats it.
      final List<ValidationIssue> issues = validate(content(gujarati: ''));
      expect(issues.hasErrors, isTrue);
      expect(issues.forField('gujaratiMeaning'), isNotNull);
    });

    test('a missing Hindi meaning blocks the save', () {
      expect(validate(content(hindi: '')).hasErrors, isTrue);
    });

    test('whitespace does not count as a translation', () {
      // The one that would slip through a `.isEmpty` check, and the one a
      // human actually produces by tabbing through a form.
      expect(validate(content(hindi: '   \n  ')).hasErrors, isTrue);
    });

    test('missing Sanskrit blocks the save', () {
      expect(validate(content(sanskrit: '')).hasErrors, isTrue);
    });

    test('a missing transliteration is a warning, not a blocker', () {
      // It costs readers who cannot read Devanagari their pronunciation line.
      // It does not leave a hole in the screen, and much of the corpus has
      // never had one.
      final List<ValidationIssue> issues = validate(content(transliteration: null));
      expect(issues.hasErrors, isFalse);
      expect(issues.warnings, isNotEmpty);
    });
  });

  group('a shloka must be reachable', () {
    test('an unknown category blocks the save', () {
      // An orphaned item appears in search and in nothing else — no category
      // screen lists it, so nobody browsing will ever meet it.
      final List<ValidationIssue> issues =
          validate(content(categoryId: 'not_a_deity'));
      expect(issues.hasErrors, isTrue);
      expect(issues.forField('categoryId'), contains('not_a_deity'));
    });

    test('an empty category blocks the save', () {
      expect(validate(content(categoryId: '')).hasErrors, isTrue);
    });

    test('a duplicate id is refused when creating', () {
      // Silently overwriting would replace a verse with a different one under
      // the id every existing bookmark already points at.
      expect(validate(content(id: 'hanuman_chalisa')).hasErrors, isTrue);
    });

    test('the same id is fine when editing that record', () {
      expect(
        validate(content(id: 'hanuman_chalisa'), isNew: false).hasErrors,
        isFalse,
      );
    });
  });

  group('ids stay usable as links and filenames', () {
    test('a space is refused', () {
      expect(validate(content(id: 'my shloka')).hasErrors, isTrue);
    });

    test('a slash is refused', () {
      // This one would break the Firestore path itself, not just the deep link.
      expect(validate(content(id: 'gita/2/47')).hasErrors, isTrue);
    });

    test('uppercase is refused', () {
      // Ids are compared exactly everywhere. Two ids differing only in case
      // would be two records the app treats as unrelated and a human reads as
      // one.
      expect(validate(content(id: 'Hanuman_Chalisa')).hasErrors, isTrue);
    });

    test('a leading underscore is refused', () {
      expect(validate(content(id: '_private')).hasErrors, isTrue);
    });

    test('the structural scripture id shape is accepted', () {
      // `workId_chapter_verse` is load-bearing: it is what lets any id resolve
      // straight to the one chapter file that could contain it.
      expect(validate(content(id: 'bhagavad_gita_1_47')).hasErrors, isFalse);
    });
  });

  group('audio is offered only when it can play', () {
    test('an empty audio url is fine', () {
      // The normal state of the whole corpus: no recordings exist yet, and
      // every play button checks before offering itself.
      expect(validate(content(audioUrl: '')).hasErrors, isFalse);
      expect(validate(content()).hasErrors, isFalse);
    });

    test('a full https url is fine', () {
      expect(
        validate(content(audioUrl: 'https://storage.example.com/a.mp3')).hasErrors,
        isFalse,
      );
    });

    test('a bare path is refused', () {
      // `hasAudio` would be true and the player would fail silently — a play
      // button that does nothing, with no way to tell why.
      expect(validate(content(audioUrl: '/audio/a.mp3')).hasErrors, isTrue);
    });

    test('a scheme with no host is refused', () {
      expect(validate(content(audioUrl: 'https://')).hasErrors, isTrue);
    });
  });

  group('tags', () {
    test('a duplicate tag is caught', () {
      expect(
        validate(content(tags: <String>['maruti', 'Maruti'])).hasErrors,
        isTrue,
      );
    });

    test('an empty tag is caught', () {
      expect(validate(content(tags: <String>['maruti', ''])).hasErrors, isTrue);
    });

    test('no tags at all is fine', () {
      expect(validate(content(tags: const <String>[])).hasErrors, isFalse);
    });
  });

  // ===================================================================
  // Publish state
  // ===================================================================

  group('where a record comes from decides what undo means', () {
    const Set<String> bundled = <String>{'a', 'b'};

    test('bundled and never edited', () {
      expect(
        publishStateFor(id: 'a', bundledIds: bundled, overriddenIds: const <String>{}),
        PublishState.bundled,
      );
    });

    test('bundled and overridden reads as edited', () {
      expect(
        publishStateFor(id: 'a', bundledIds: bundled, overriddenIds: const <String>{'a'}),
        PublishState.edited,
      );
    });

    test('overridden with no bundled counterpart reads as added', () {
      expect(
        publishStateFor(id: 'z', bundledIds: bundled, overriddenIds: const <String>{'z'}),
        PublishState.added,
      );
    });

    test('edited and added are never confused', () {
      // This is the distinction that decides whether the destructive button
      // restores the shipped text or destroys the only copy. Collapsing them —
      // by asking the *merged* corpus what is bundled, which answers
      // "everything" — would put an irreversible delete behind a confirmation
      // that says "your edits are undone".
      expect(PublishState.edited.revertConsequence,
          isNot(PublishState.added.revertConsequence));
      expect(PublishState.added.revertConsequence, contains('only copy'));
      expect(PublishState.edited.isOverridden, isTrue);
      expect(PublishState.bundled.isOverridden, isFalse);
    });
  });

  // ===================================================================
  // Festivals
  // ===================================================================

  group('festival dates', () {
    FestivalModel festival({
      Map<int, DateTime> dates = const <int, DateTime>{},
      String id = 'diwali',
      String title = 'Diwali',
      String lunarRule = 'Kartika · Amavasya',
      int durationDays = 1,
      List<String> contentIds = const <String>['hanuman_chalisa'],
      List<FestivalObservance> observances = const <FestivalObservance>[
        FestivalObservance(title: 'Light lamps', description: 'At dusk.'),
      ],
    }) =>
        FestivalModel(
          id: id,
          title: title,
          sanskritTitle: 'दीपावली',
          subtitle: 'The festival of lights',
          description: 'A description long enough to be real.',
          emoji: '🪔',
          order: 1,
          lunarRule: lunarRule,
          dates: dates,
          durationDays: durationDays,
          contentIds: contentIds,
          observances: observances,
        );

    List<ValidationIssue> dateIssues(
      Map<int, DateTime> dates, {
      Set<int> calendarYears = const <int>{},
    }) =>
        FestivalValidator.validateDates(
          festival(dates: dates),
          calendarYears: calendarYears,
        );

    test('a plausible run of years passes', () {
      // Diwali moving ~11 days earlier each year is exactly what a lunisolar
      // date does.
      expect(
        dateIssues(<int, DateTime>{
          2026: DateTime(2026, 11, 8),
          2027: DateTime(2027, 10, 29),
        }).hasErrors,
        isFalse,
      );
    });

    test('a gap year is caught', () {
      // The failure is invisible from inside the app: the countdown disappears
      // for one cycle and then comes back, which reads as a bug.
      final List<ValidationIssue> issues = dateIssues(<int, DateTime>{
        2026: DateTime(2026, 11, 8),
        2028: DateTime(2028, 10, 17),
      });
      expect(issues.hasErrors, isTrue);
      expect(issues.forField('dates'), contains('2026'));
    });

    test('an implausible year-on-year jump is caught', () {
      // A transposed digit — 11 August rather than 8 November. Both dates are
      // real, both are in the right year, and nothing downstream would ever
      // complain.
      final List<ValidationIssue> issues = dateIssues(<int, DateTime>{
        2026: DateTime(2026, 11, 8),
        2027: DateTime(2027, 8, 11),
      });
      expect(issues.hasErrors, isTrue);
    });

    test('an adhika masa shift is allowed', () {
      // ~19 days *later* is a real thing a lunisolar calendar does when a leap
      // month is inserted. Rejecting it would make the validator wrong about
      // roughly one year in three.
      expect(
        dateIssues(<int, DateTime>{
          2026: DateTime(2026, 11, 8),
          2027: DateTime(2027, 11, 27),
        }).hasErrors,
        isFalse,
      );
    });

    test('drift is measured across the year boundary, not by raw day count', () {
      // A festival in early January that moves to late December of the same
      // year has drifted forward ~19 days, not backward ~346. Getting this
      // wrong would reject every correct January date.
      final int drift = FestivalValidator.yearOnYearDrift(
        DateTime(2026, 1, 3),
        DateTime(2027, 1, 22),
      );
      expect(drift, 19);
    });

    test('a single year has nothing to compare against and passes', () {
      expect(
        dateIssues(<int, DateTime>{2026: DateTime(2026, 11, 8)}).hasErrors,
        isFalse,
      );
    });

    test('no dates at all is a warning, not an error', () {
      // A supported state, not an error path: the festival still shows its
      // description, its observances and its lunar rule.
      final List<ValidationIssue> issues = dateIssues(const <int, DateTime>{});
      expect(issues.hasErrors, isFalse);
      expect(issues.warnings, isNotEmpty);
    });

    test('extending one festival past the rest is a warning', () {
      // Not broken — but it splits the hub into dated and undated halves for
      // no reason a reader could understand. A warning rather than an error
      // because extending the table has to start somewhere.
      final List<ValidationIssue> issues = dateIssues(
        <int, DateTime>{
          2026: DateTime(2026, 11, 8),
          2027: DateTime(2027, 10, 29),
          2028: DateTime(2028, 10, 17),
        },
        calendarYears: <int>{2026, 2027},
      );
      expect(issues.hasErrors, isFalse);
      expect(issues.warnings.map((ValidationIssue i) => i.message).join(),
          contains('2028'));
    });

    test('lagging behind the rest of the calendar is a warning', () {
      final List<ValidationIssue> issues = dateIssues(
        <int, DateTime>{2026: DateTime(2026, 11, 8)},
        calendarYears: <int>{2026, 2027},
      );
      expect(issues.hasErrors, isFalse);
      expect(issues.warnings, isNotEmpty);
    });

    test('matching the calendar exactly raises nothing', () {
      final List<ValidationIssue> issues = dateIssues(
        <int, DateTime>{
          2026: DateTime(2026, 11, 8),
          2027: DateTime(2027, 10, 29),
        },
        calendarYears: <int>{2026, 2027},
      );
      expect(issues, isEmpty);
    });

    test('a festival with no lunar rule is refused', () {
      // The rule is what survives the date table running out. Without it, an
      // undated festival is a name and nothing else — and every festival's
      // table runs out eventually, by construction.
      final List<ValidationIssue> issues = FestivalValidator.validate(
        festival(lunarRule: ''),
        festivalIds: const <String>{},
        contentIds: contentIds,
        categoryIds: categories,
        calendarYears: const <int>{},
        isNew: true,
      );
      expect(issues.hasErrors, isTrue);
      expect(issues.forField('lunarRule'), isNotNull);
    });

    test('an implausible duration is refused', () {
      final List<ValidationIssue> issues = FestivalValidator.validate(
        festival(durationDays: 40),
        festivalIds: const <String>{},
        contentIds: contentIds,
        categoryIds: categories,
        calendarYears: const <int>{},
        isNew: true,
      );
      expect(issues.hasErrors, isTrue);
    });

    test('an unresolvable verse is a warning, not a blocker', () {
      // The detail screen renders its verse list as optional and skips ids it
      // cannot resolve, so this is cosmetic — but a typo'd id looks exactly
      // like a deliberately short reading list, which is why it is said out
      // loud.
      final List<ValidationIssue> issues = FestivalValidator.validate(
        festival(contentIds: const <String>['no_such_verse']),
        festivalIds: const <String>{},
        contentIds: contentIds,
        categoryIds: categories,
        calendarYears: const <int>{},
        isNew: true,
      );
      expect(issues.hasErrors, isFalse);
      expect(issues.forField('contentIds'), contains('no_such_verse'));
    });

    test('an observance missing its description is refused', () {
      final List<ValidationIssue> issues = FestivalValidator.validate(
        festival(
          observances: const <FestivalObservance>[
            FestivalObservance(title: 'Light lamps', description: ''),
          ],
        ),
        festivalIds: const <String>{},
        contentIds: contentIds,
        categoryIds: categories,
        calendarYears: const <int>{},
        isNew: true,
      );
      expect(issues.hasErrors, isTrue);
    });
  });

  // ===================================================================
  // Round-tripping
  // ===================================================================

  group('a festival survives being saved and read back', () {
    test('the date table round-trips', () {
      // Festivals only became serialisable-and-reloadable in Phase 7. Before
      // the override layer they were read from the bundle and never written,
      // so nothing exercised toJson at all.
      final FestivalModel original = FestivalModel(
        id: 'diwali',
        title: 'Diwali',
        sanskritTitle: 'दीपावली',
        subtitle: 'Lights',
        description: 'A description.',
        emoji: '🪔',
        order: 3,
        lunarRule: 'Kartika · Amavasya',
        dates: <int, DateTime>{
          2026: DateTime(2026, 11, 8),
          2027: DateTime(2027, 10, 29),
        },
        durationDays: 5,
        contentIds: const <String>['a', 'b'],
        observances: const <FestivalObservance>[
          FestivalObservance(title: 'Lamps', description: 'At dusk.'),
        ],
      );

      final FestivalModel restored = FestivalModel.fromJson(original.toJson());

      expect(restored.dates, original.dates);
      expect(restored.durationDays, 5);
      expect(restored.contentIds, original.contentIds);
      expect(restored.observances.first.title, 'Lamps');
      expect(restored.lunarRule, original.lunarRule);
    });

    test('the gradient round-trips', () {
      // The bug this catches: `toJson` used to drop `gradient` entirely, which
      // was harmless while festivals were read-only and would have silently
      // reset a festival's colours the first time one was saved — a change
      // nobody asked for and nobody would connect to the edit that caused it.
      const FestivalModel original = FestivalModel(
        id: 'holi',
        title: 'Holi',
        sanskritTitle: 'होली',
        subtitle: '',
        description: '',
        emoji: '🎨',
        order: 1,
        lunarRule: 'Phalguna · Purnima',
        dates: <int, DateTime>{},
        gradient: <Color>[Color(0xFFFF9933), Color(0xFF3E9C6B)],
      );

      final FestivalModel restored = FestivalModel.fromJson(original.toJson());
      expect(restored.gradient, original.gradient);
    });

    test('a festival with no gradient stays without one', () {
      // An empty list must not come back as two black stops — `colors` falls
      // back to the category gradient precisely when this is empty.
      const FestivalModel original = FestivalModel(
        id: 'x',
        title: 'X',
        sanskritTitle: '',
        subtitle: '',
        description: '',
        emoji: '🪔',
        order: 1,
        lunarRule: 'rule',
        dates: <int, DateTime>{},
      );
      expect(FestivalModel.fromJson(original.toJson()).gradient, isEmpty);
    });
  });

  group('a category draft round-trips through the editor', () {
    test('every field survives', () {
      const CategoryModel original = CategoryModel(
        id: 'hanuman',
        title: 'Hanuman',
        subtitle: 'The devoted one',
        description: 'A longer description.',
        emoji: '🐒',
        order: 3,
        isFeatured: true,
        tags: <String>['bajrangbali', 'maruti'],
      );

      final CategoryModel restored =
          CategoryModelDraft.from(original).toModel();

      expect(restored.title, original.title);
      expect(restored.subtitle, original.subtitle);
      expect(restored.description, original.description);
      expect(restored.emoji, original.emoji);
      expect(restored.order, original.order);
      expect(restored.isFeatured, isTrue);
      expect(restored.tags, original.tags);
    });

    test('contentCount is not carried through the editor', () {
      // It is recomputed from the merged corpus on every read, so a stored
      // count could only ever disagree with what the reader can actually open —
      // which is the single most visible way the Library can be wrong.
      const CategoryModel original = CategoryModel(
        id: 'hanuman',
        title: 'Hanuman',
        subtitle: 'x',
        description: '',
        emoji: '🐒',
        order: 1,
        contentCount: 99,
      );

      expect(CategoryModelDraft.from(original).toModel().contentCount, 0);
    });
  });

  // ===================================================================
  // Categories
  // ===================================================================

  group('categories', () {
    CategoryModelDraft draft({
      String id = 'ganga',
      String title = 'Ganga',
      String subtitle = 'The river',
      String emoji = '🌊',
      int order = 1,
    }) =>
        CategoryModelDraft(
          id: id,
          title: title,
          subtitle: subtitle,
          description: 'desc',
          emoji: emoji,
          order: order,
        );

    List<ValidationIssue> check(
      CategoryModelDraft value, {
      bool isNew = true,
      Map<String, int> counts = const <String, int>{'ganga': 3},
    }) =>
        CategoryValidator.validate(
          value,
          categoryIds: categories,
          contentCounts: counts,
          isNew: isNew,
        );

    test('a valid draft passes', () {
      expect(check(draft()).hasErrors, isFalse);
    });

    test('a category with no emoji is refused', () {
      // The emoji stands in for artwork the app does not ship. Without one the
      // Library card is a blank gradient.
      expect(check(draft(emoji: '')).hasErrors, isTrue);
    });

    test('a category with no subtitle is refused', () {
      expect(check(draft(subtitle: '')).hasErrors, isTrue);
    });

    test('an empty category is a warning, not a blocker', () {
      // Creating the category necessarily comes before filling it, so this
      // cannot be fatal — but a card opening onto an empty screen is the most
      // visible way the dataset can be wrong, so it is said clearly.
      final List<ValidationIssue> issues =
          check(draft(), counts: const <String, int>{});
      expect(issues.hasErrors, isFalse);
      expect(issues.warnings, isNotEmpty);
    });

    test('a negative order is refused', () {
      expect(check(draft(order: -1)).hasErrors, isTrue);
    });

    test('a duplicate id is refused when creating', () {
      expect(check(draft(id: 'shiva')).hasErrors, isTrue);
    });
  });

  // ===================================================================
  // The gate
  // ===================================================================

  group('the admin gate', () {
    test('only a granted claim is admin', () {
      expect(const AdminSession.denied(AdminGate.noClaim).isAdmin, isFalse);
      expect(const AdminSession.denied(AdminGate.signedOut).isAdmin, isFalse);
      expect(const AdminSession.denied(AdminGate.noFirebase).isAdmin, isFalse);
      expect(const AdminSession.denied(AdminGate.unknown).isAdmin, isFalse);
      expect(const AdminSession(gate: AdminGate.granted).isAdmin, isTrue);
    });

    test('every refusal says something different', () {
      // "You are not an admin" and "this build has no Firebase project" are
      // both a denial, and telling someone the first when the truth is the
      // second sends them to check the wrong thing for an hour.
      final Set<String> explanations =
          AdminGate.values.map((AdminGate g) => g.explanation).toSet();
      expect(explanations.length, AdminGate.values.length);
    });

    test('being offline is not reported as a revoked claim', () {
      // The claim is read from the ID token, which needs the network to
      // refresh. Reporting that as "you are not an admin" would tell someone
      // their access had been taken away because they walked into a lift.
      expect(AdminGate.unknown.explanation.toLowerCase(), contains('offline'));
      expect(AdminGate.unknown, isNot(AdminGate.noClaim));
    });

    test('the stale-token trap is spelled out where it happens', () {
      // A claim granted a minute ago is invisible until the token rotates —
      // up to an hour. Without this said on screen, being granted admin looks
      // exactly like being refused it.
      expect(AdminGate.noClaim.explanation.toLowerCase(), contains('token'));
    });
  });

  group('the audit log', () {
    test('an entry round-trips', () {
      final AuditEntry original = AuditEntry(
        id: 'x',
        action: AuditAction.reverted,
        collection: 'content',
        documentId: 'hanuman_chalisa',
        at: DateTime(2026, 8, 2, 14, 30),
        actorUid: 'uid123',
        actorEmail: 'editor@example.com',
        summary: 'Hanuman Chalisa',
      );

      final AuditEntry restored = AuditEntry.fromJson('x', original.toJson());

      expect(restored.action, AuditAction.reverted);
      expect(restored.documentId, 'hanuman_chalisa');
      expect(restored.at, original.at);
      expect(restored.actorEmail, 'editor@example.com');
    });

    test('an unrecognised action does not throw', () {
      // A log written by a newer build must still render in an older one.
      // Losing the whole screen because one row says "archived" would be a
      // worse outcome than showing that row as an edit.
      final AuditEntry entry = AuditEntry.fromJson('x', <String, dynamic>{
        'action': 'teleported',
        'collection': 'content',
        'documentId': 'a',
        'at': '2026-08-02T00:00:00.000',
      });
      expect(entry.action, AuditAction.updated);
    });

    test('an entry with no actor still reads', () {
      final AuditEntry entry = AuditEntry.fromJson('x', const <String, dynamic>{
        'collection': 'content',
        'documentId': 'a',
        'at': '2026-08-02T00:00:00.000',
      });
      expect(entry.actor, 'unknown');
    });
  });

  group('the seed import', () {
    test('an import that wrote nothing is not reported as work done', () {
      const ImportReport report =
          ImportReport(categories: 0, content: 0, festivals: 0, skipped: 74);
      expect(report.written, 0);
      expect(report.isEmpty, isFalse, reason: 'it did look at 74 documents');
    });

    test('written is the sum across collections', () {
      const ImportReport report =
          ImportReport(categories: 13, content: 60, festivals: 17, skipped: 0);
      expect(report.written, 90);
    });
  });

  // ===================================================================
  // The load-bearing claim
  // ===================================================================

  group('the panel cannot author data the seed tests would reject', () {
    late List<CategoryModel> seedCategories;
    late List<ContentModel> seedContent;
    late List<FestivalModel> seedFestivals;

    setUpAll(() async {
      final SeedDataSource seed = SeedDataSource();
      seedCategories = await seed.loadCategories();
      seedContent = await seed.loadContent();
      seedFestivals = await seed.loadFestivals();
    });

    test('every bundled shloka passes the editor validator', () {
      // Run the other way round: if the validator rejects something that
      // already ships and is known good, the validator is wrong. This is what
      // stops the rules being tightened into something nobody can actually
      // author against.
      final Set<String> categoryIds =
          seedCategories.map((CategoryModel c) => c.id).toSet();
      final Set<String> ids = seedContent.map((ContentModel c) => c.id).toSet();

      for (final ContentModel item in seedContent) {
        final List<ValidationIssue> issues = ContentValidator.validate(
          item,
          categoryIds: categoryIds,
          contentIds: ids,
          isNew: false,
        );
        expect(
          issues.errors,
          isEmpty,
          reason: '${item.id} ships in the app but the editor would reject it: '
              '${issues.errors.join('; ')}',
        );
      }
    });

    test('every bundled category passes the editor validator', () {
      final Set<String> ids =
          seedCategories.map((CategoryModel c) => c.id).toSet();
      final Map<String, int> counts = <String, int>{
        for (final CategoryModel c in seedCategories) c.id: c.contentCount,
      };

      for (final CategoryModel category in seedCategories) {
        final List<ValidationIssue> issues = CategoryValidator.validate(
          CategoryModelDraft.from(category),
          categoryIds: ids,
          contentCounts: counts,
          isNew: false,
        );
        expect(
          issues.errors,
          isEmpty,
          reason: '${category.id}: ${issues.errors.join('; ')}',
        );
      }
    });

    test('every bundled festival passes the editor validator', () {
      final Set<String> festivalIds =
          seedFestivals.map((FestivalModel f) => f.id).toSet();
      final Set<String> contentIdSet =
          seedContent.map((ContentModel c) => c.id).toSet();
      final Set<String> categoryIds =
          seedCategories.map((CategoryModel c) => c.id).toSet();

      // The calendar the bundled festivals agree on — phase4_test asserts they
      // all cover the same years, so any of them will do.
      final Set<int> calendarYears = seedFestivals.first.knownYears.toSet();

      for (final FestivalModel festival in seedFestivals) {
        final List<ValidationIssue> issues = FestivalValidator.validate(
          festival,
          festivalIds: festivalIds,
          contentIds: contentIdSet,
          categoryIds: categoryIds,
          calendarYears: calendarYears,
          isNew: false,
        );
        expect(
          issues.errors,
          isEmpty,
          reason: '${festival.id}: ${issues.errors.join('; ')}',
        );
      }
    });

    test('the drift band matches the one the festival tests enforce', () {
      // phase4_test asserts ±32 days on the bundled table. If these two ever
      // disagree, the panel could publish a date the tests would reject on the
      // next import — or refuse one the corpus already contains.
      expect(FestivalValidator.maxYearOnYearDriftDays, 32);
    });
  });
}
