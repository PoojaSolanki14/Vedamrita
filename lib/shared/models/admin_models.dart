import 'package:flutter/foundation.dart';

import '../../core/extensions/string_extensions.dart';
import 'category_model.dart';
import 'content_model.dart';
import 'festival_model.dart';

/// Types and rules for the admin panel.
///
/// The interesting half of this file is the validators. Everything else in the
/// admin feature is a form or a Firestore write — boring, and boring in a way
/// that fails loudly. The validators are where an admin panel actually goes
/// wrong: they are the only thing standing between a typo and a broken screen
/// on every device in the field, and they run against data no test suite will
/// ever see.
///
/// So they are pure static functions over the models, mirroring the invariants
/// the seed tests already assert on the bundled JSON. That is the whole design
/// rule here: **the panel must not be able to author data that the seed tests
/// would reject.** Two sets of rules that drift apart would mean the bundled
/// corpus is checked and the live corpus is not, which is precisely backwards —
/// the bundled corpus is reviewed by a human before it ships.

// ---------------------------------------------------------------------------
// The gate
// ---------------------------------------------------------------------------

/// Why the admin panel is or is not available.
///
/// Separate values rather than one boolean because each needs a different thing
/// said to the person reading it. "You are not an admin" and "this build has no
/// Firebase project" are both `false`, and telling someone the first when the
/// truth is the second sends them looking in the wrong place.
enum AdminGate {
  /// The ID token carries `admin: true`.
  granted,

  /// No Firebase project is configured, so there is nothing to administer.
  noFirebase,

  /// Guest or signed out. Custom claims live on an account.
  signedOut,

  /// Signed in, but the token carries no admin claim.
  noClaim,

  /// The token could not be read — offline, or the refresh threw.
  unknown;

  bool get isGranted => this == AdminGate.granted;

  /// What to tell the person looking at the screen.
  String get explanation => switch (this) {
        AdminGate.granted => 'You can edit the live library.',
        AdminGate.noFirebase =>
          'This build has no Firebase project, so there is no live library to '
              'edit. The app is running entirely from its bundled content.',
        AdminGate.signedOut =>
          'Editing requires an account. Admin access is granted per user, and a '
              'guest session has no user to grant it to.',
        AdminGate.noClaim =>
          'This account does not have the admin claim. It is set server-side '
              'with the Firebase Admin SDK, and only appears here after the ID '
              'token refreshes.',
        AdminGate.unknown =>
          'Your access could not be confirmed. This usually means the device is '
              'offline — the claim is read from the ID token, which needs the '
              'network to refresh.',
      };
}

/// The result of checking the current user's admin claim.
///
/// ## This is a UI gate, not a security boundary
///
/// A custom claim in an ID token is trivially readable and, on a rooted device
/// with a patched client, trivially assertable. Nothing here stops a modified
/// client from *trying* to write to `content/`. What stops it is
/// `firestore.rules`, which checks the same claim server-side on every write.
///
/// The distinction matters because it decides where a bug is fatal. If this
/// class wrongly returns `granted`, an admin sees an editor whose saves fail —
/// annoying. If the rules were wrong, anyone could rewrite scripture for every
/// user of the app. The rules are the thing to get right; this is the thing
/// that keeps the panel out of the way of the 99.99% of users who will never
/// need it.
@immutable
class AdminSession {
  const AdminSession({
    required this.gate,
    this.email,
    this.checkedAt,
  });

  const AdminSession.denied(this.gate)
      : email = null,
        checkedAt = null;

  final AdminGate gate;

  /// Whose claim was checked, shown so an admin with two accounts can tell
  /// which one they are signed in as.
  final String? email;

  /// When the token was last read. A claim granted after this moment is not yet
  /// visible here — which is the single most confusing thing about custom
  /// claims, and why the screen shows this and offers a forced refresh.
  final DateTime? checkedAt;

  bool get isAdmin => gate.isGranted;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdminSession &&
          other.gate == gate &&
          other.email == email &&
          other.checkedAt == checkedAt;

  @override
  int get hashCode => Object.hash(gate, email, checkedAt);
}

// ---------------------------------------------------------------------------
// Validation
// ---------------------------------------------------------------------------

/// How much an issue matters.
enum IssueSeverity {
  /// Blocks the save. The data would be visibly wrong on a real screen.
  error,

  /// Worth saying, not worth blocking. The data is usable but thinner than it
  /// should be, or inconsistent with the rest of the corpus in a way a human
  /// may have intended.
  warning,
}

/// One thing wrong with a draft, tied to the field that caused it.
@immutable
class ValidationIssue {
  const ValidationIssue(
    this.field,
    this.message, {
    this.severity = IssueSeverity.error,
  });

  const ValidationIssue.warning(this.field, this.message)
      : severity = IssueSeverity.warning;

  /// Field key, matching the form control it belongs to so the editor can put
  /// the message under the offending input rather than in a list at the bottom.
  final String field;

  final String message;
  final IssueSeverity severity;

  bool get isError => severity == IssueSeverity.error;

  @override
  String toString() => '${severity.name}: $field — $message';
}

/// Convenience over a list of issues.
extension ValidationIssues on List<ValidationIssue> {
  List<ValidationIssue> get errors =>
      where((ValidationIssue i) => i.isError).toList(growable: false);

  List<ValidationIssue> get warnings =>
      where((ValidationIssue i) => !i.isError).toList(growable: false);

  bool get hasErrors => any((ValidationIssue i) => i.isError);

  /// The first message for [field], or null. Drives inline field errors.
  String? forField(String field) {
    for (final ValidationIssue issue in this) {
      if (issue.field == field) return issue.message;
    }
    return null;
  }
}

/// The id shape used everywhere in the corpus: lowercase, digits, underscores.
///
/// Enforced rather than merely preferred because ids are load-bearing well
/// beyond the database. They appear in deep links, in saved bookmarks, in
/// download filenames on disk, and — for scripture — they are parsed back into
/// a chapter number. An id with a space or a slash in it breaks a different one
/// of those on every platform.
final RegExp _idPattern = RegExp(r'^[a-z0-9][a-z0-9_]*$');

/// Rules for a single piece of content.
///
/// Mirrors `test/unit/seed_data_test.dart`, which asserts the same things about
/// the bundled JSON.
abstract final class ContentValidator {
  /// Validates [draft].
  ///
  /// [categoryIds] and [contentIds] describe the corpus the draft is landing
  /// in; [isNew] distinguishes creating an id from editing one, which is the
  /// only difference between "this id is taken" and "this id is mine".
  static List<ValidationIssue> validate(
    ContentModel draft, {
    required Set<String> categoryIds,
    required Set<String> contentIds,
    required bool isNew,
  }) {
    final List<ValidationIssue> issues = <ValidationIssue>[];

    // --- Identity ---
    if (draft.id.isEmpty) {
      issues.add(const ValidationIssue('id', 'An id is required.'));
    } else if (!_idPattern.hasMatch(draft.id)) {
      issues.add(
        const ValidationIssue(
          'id',
          'Use lowercase letters, digits and underscores only — this id becomes '
              'a deep link and a filename on disk.',
        ),
      );
    } else if (isNew && contentIds.contains(draft.id)) {
      // Silently overwriting would replace a verse with a different one under
      // the id every existing bookmark points at.
      issues.add(
        ValidationIssue('id', '"${draft.id}" already exists. Edit it instead.'),
      );
    }

    // --- Category ---
    if (draft.categoryId.isEmpty) {
      issues.add(const ValidationIssue('categoryId', 'Choose a category.'));
    } else if (!categoryIds.contains(draft.categoryId)) {
      // The seed test asserts exactly this. An orphaned item is unreachable:
      // it appears in search and in nothing else.
      issues.add(
        ValidationIssue(
          'categoryId',
          'No category with id "${draft.categoryId}". The shloka would be '
              'reachable from search and from nowhere else.',
        ),
      );
    }

    // --- Text ---
    if (draft.title.isBlank) {
      issues.add(const ValidationIssue('title', 'A title is required.'));
    }
    if (draft.translations.sanskrit.isBlank) {
      issues.add(
        const ValidationIssue('sanskrit', 'The Sanskrit text is required.'),
      );
    }

    // Three-script coverage is the app's stated promise, and a missing meaning
    // renders as an absent section — which reads as a bug rather than as
    // missing data. The seed test treats this as fatal; so does this.
    if (draft.translations.hindiMeaning.isBlank) {
      issues.add(
        const ValidationIssue(
          'hindiMeaning',
          'The Hindi meaning is required. A missing one renders as a silently '
              'absent section.',
        ),
      );
    }
    if (draft.translations.gujaratiMeaning.isBlank) {
      issues.add(
        const ValidationIssue(
          'gujaratiMeaning',
          'The Gujarati meaning is required. A missing one renders as a '
              'silently absent section.',
        ),
      );
    }

    if (draft.subtitle.isBlank) {
      issues.add(
        const ValidationIssue.warning(
          'subtitle',
          'No subtitle — list rows will show the title alone.',
        ),
      );
    }
    if ((draft.translations.transliteration ?? '').isBlank) {
      issues.add(
        const ValidationIssue.warning(
          'transliteration',
          'No transliteration — readers who cannot read Devanagari lose the '
              'pronunciation line.',
        ),
      );
    }

    // --- Ordering ---
    if (draft.order < 0) {
      issues.add(const ValidationIssue('order', 'Order cannot be negative.'));
    }

    // --- Audio ---
    final String audio = draft.audioUrl ?? '';
    if (audio.isNotBlank && !_isHttpUrl(audio)) {
      // Every audio entry point checks `hasAudio` and then trusts the URL. A
      // malformed one turns a working play button into a silent failure.
      issues.add(
        const ValidationIssue(
          'audioUrl',
          'Must be a full https:// URL, or empty. A malformed one shows a play '
              'button that does nothing.',
        ),
      );
    }

    // --- Tags ---
    issues.addAll(_tagIssues(draft.tags));

    return issues;
  }

  static List<ValidationIssue> _tagIssues(List<String> tags) {
    final List<ValidationIssue> issues = <ValidationIssue>[];

    if (tags.any((String t) => t.isBlank)) {
      issues.add(const ValidationIssue('tags', 'Remove the empty tag.'));
    }

    final Set<String> seen = <String>{};
    for (final String tag in tags) {
      if (!seen.add(tag.trim().toLowerCase()) && tag.isNotBlank) {
        issues.add(
          ValidationIssue('tags', 'Duplicate tag "${tag.trim()}".'),
        );
        break;
      }
    }
    return issues;
  }
}

/// Rules for a Library category.
abstract final class CategoryValidator {
  static List<ValidationIssue> validate(
    CategoryModelDraft draft, {
    required Set<String> categoryIds,
    required Map<String, int> contentCounts,
    required bool isNew,
  }) {
    final List<ValidationIssue> issues = <ValidationIssue>[];

    if (draft.id.isEmpty) {
      issues.add(const ValidationIssue('id', 'An id is required.'));
    } else if (!_idPattern.hasMatch(draft.id)) {
      issues.add(
        const ValidationIssue(
          'id',
          'Use lowercase letters, digits and underscores only.',
        ),
      );
    } else if (isNew && categoryIds.contains(draft.id)) {
      issues.add(
        ValidationIssue('id', '"${draft.id}" already exists. Edit it instead.'),
      );
    }

    if (draft.title.isBlank) {
      issues.add(const ValidationIssue('title', 'A title is required.'));
    }
    if (draft.subtitle.isBlank) {
      issues.add(
        const ValidationIssue('subtitle', 'A subtitle is required — it is the '
            'line under the title on every Library card.'),
      );
    }
    if (draft.emoji.isBlank) {
      issues.add(
        const ValidationIssue(
          'emoji',
          'An emoji is required. It stands in for artwork the app does not '
              'ship, so a category without one is a blank card.',
        ),
      );
    }
    if (draft.order < 0) {
      issues.add(const ValidationIssue('order', 'Order cannot be negative.'));
    }

    // A category card advertising its own emptiness, opening onto an empty
    // screen, is the most visible way this dataset can be wrong — the seed test
    // says exactly that. It is a warning rather than an error only because
    // creating the category has to come before filling it.
    final int count = contentCounts[draft.id] ?? 0;
    if (count == 0) {
      issues.add(
        const ValidationIssue.warning(
          'id',
          'No content in this category yet. Until something points at it, the '
              'card opens onto an empty screen.',
        ),
      );
    }

    return issues;
  }
}

/// A category being edited.
///
/// [CategoryModel] has no general `copyWith` — only a `contentCount` one — and
/// widening it would put a mutable-feeling API on a type the whole read path
/// treats as frozen. This is the editor's own mutable shape, converted to a
/// [CategoryModel] on save.
@immutable
class CategoryModelDraft {
  const CategoryModelDraft({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.emoji,
    required this.order,
    this.imageUrl,
    this.isFeatured = false,
    this.tags = const <String>[],
  });

  factory CategoryModelDraft.from(CategoryModel category) => CategoryModelDraft(
        id: category.id,
        title: category.title,
        subtitle: category.subtitle,
        description: category.description,
        emoji: category.emoji,
        order: category.order,
        imageUrl: category.imageUrl,
        isFeatured: category.isFeatured,
        tags: category.tags,
      );

  final String id;
  final String title;
  final String subtitle;
  final String description;
  final String emoji;
  final int order;
  final String? imageUrl;
  final bool isFeatured;
  final List<String> tags;

  CategoryModelDraft copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? description,
    String? emoji,
    int? order,
    String? imageUrl,
    bool? isFeatured,
    List<String>? tags,
  }) =>
      CategoryModelDraft(
        id: id ?? this.id,
        title: title ?? this.title,
        subtitle: subtitle ?? this.subtitle,
        description: description ?? this.description,
        emoji: emoji ?? this.emoji,
        order: order ?? this.order,
        imageUrl: imageUrl ?? this.imageUrl,
        isFeatured: isFeatured ?? this.isFeatured,
        tags: tags ?? this.tags,
      );

  /// [CategoryModel.contentCount] is deliberately not carried: the repository
  /// recomputes it from the merged corpus on every rebuild, so a stored count
  /// could only ever disagree with what the user can actually open.
  CategoryModel toModel() => CategoryModel(
        id: id,
        title: title.trim(),
        subtitle: subtitle.trim(),
        description: description.trim(),
        emoji: emoji.trim(),
        order: order,
        imageUrl: (imageUrl ?? '').isNotBlank ? imageUrl!.trim() : null,
        isFeatured: isFeatured,
        tags: tags,
      );
}

/// Rules for a festival.
///
/// Mirrors the date-table assertions in `test/unit/phase4_test.dart`. Those
/// tests exist because the festival dataset is the part of the app most able to
/// be quietly wrong: a date that is off by one is indistinguishable from a
/// correct one until somebody misses the festival.
abstract final class FestivalValidator {
  /// A lunisolar festival moves roughly 11 days earlier each year, or about 19
  /// days later when an adhika masa is inserted. Anything outside this band is
  /// a transcription error rather than a calendar.
  static const int maxYearOnYearDriftDays = 32;

  /// Validates [draft].
  ///
  /// [calendarYears] is the set of years the *rest* of the festival calendar
  /// covers, used to warn when one festival is being extended alone.
  static List<ValidationIssue> validate(
    FestivalModel draft, {
    required Set<String> festivalIds,
    required Set<String> contentIds,
    required Set<String> categoryIds,
    required Set<int> calendarYears,
    required bool isNew,
  }) {
    final List<ValidationIssue> issues = <ValidationIssue>[];

    // --- Identity ---
    if (draft.id.isEmpty) {
      issues.add(const ValidationIssue('id', 'An id is required.'));
    } else if (!_idPattern.hasMatch(draft.id)) {
      issues.add(
        const ValidationIssue(
          'id',
          'Use lowercase letters, digits and underscores only.',
        ),
      );
    } else if (isNew && festivalIds.contains(draft.id)) {
      issues.add(
        ValidationIssue('id', '"${draft.id}" already exists. Edit it instead.'),
      );
    }

    // --- Text ---
    if (draft.title.isBlank) {
      issues.add(const ValidationIssue('title', 'A title is required.'));
    }
    if (draft.description.isBlank) {
      issues.add(
        const ValidationIssue(
          'description',
          'A description is required. Past the last dated year it is most of '
              'what the screen has left to show.',
        ),
      );
    }

    // The rule in the traditional calendar is what stays true when the date
    // table runs out, and it is the thing a reader takes to their own panchang.
    // Without it, an undated festival is a name and nothing else.
    if (draft.lunarRule.isBlank) {
      issues.add(
        const ValidationIssue(
          'lunarRule',
          'The lunar rule is required — it is what the screen falls back to '
              'once the date table runs out.',
        ),
      );
    }

    if (draft.emoji.isBlank) {
      issues.add(const ValidationIssue('emoji', 'An emoji is required.'));
    }
    if (draft.sanskritTitle.isBlank) {
      issues.add(
        const ValidationIssue.warning(
          'sanskritTitle',
          'No Devanagari name — searching for it in its own script will not '
              'find it.',
        ),
      );
    }

    // --- Duration ---
    if (draft.durationDays < 1 || draft.durationDays > 16) {
      issues.add(
        const ValidationIssue(
          'durationDays',
          'Duration must be between 1 and 16 days.',
        ),
      );
    }

    // --- References ---
    if (draft.categoryId != null &&
        draft.categoryId!.isNotBlank &&
        !categoryIds.contains(draft.categoryId)) {
      issues.add(
        ValidationIssue(
          'categoryId',
          'No category with id "${draft.categoryId}".',
        ),
      );
    }

    final List<String> missing = draft.contentIds
        .where((String id) => id.isNotBlank && !contentIds.contains(id))
        .toList(growable: false);
    if (missing.isNotEmpty) {
      // Not fatal: the detail screen renders its verse list as optional and
      // skips ids it cannot resolve. Worth saying, because a typo'd id looks
      // identical to a deliberately short reading list.
      issues.add(
        ValidationIssue.warning(
          'contentIds',
          '${missing.length == 1 ? 'This verse does' : '${missing.length} verses do'} '
              'not exist and will be skipped: ${missing.take(3).join(', ')}'
              '${missing.length > 3 ? '…' : ''}',
        ),
      );
    }
    if (draft.contentIds.isEmpty) {
      issues.add(
        const ValidationIssue.warning(
          'contentIds',
          'No verses. The festival still shows its date and observances.',
        ),
      );
    }

    if (draft.observances.isEmpty) {
      issues.add(
        const ValidationIssue.warning(
          'observances',
          'No observances — the "what to do today" section will be absent.',
        ),
      );
    }
    for (final FestivalObservance observance in draft.observances) {
      if (observance.title.isBlank || observance.description.isBlank) {
        issues.add(
          const ValidationIssue(
            'observances',
            'Every observance needs both a title and a description.',
          ),
        );
        break;
      }
    }

    issues.addAll(validateDates(draft, calendarYears: calendarYears));
    return issues;
  }

  /// The date table on its own — the part most able to be quietly wrong.
  ///
  /// Split out from [validate] because the editor checks it live as dates are
  /// typed, before the rest of the form is complete.
  static List<ValidationIssue> validateDates(
    FestivalModel draft, {
    Set<int> calendarYears = const <int>{},
  }) {
    final List<ValidationIssue> issues = <ValidationIssue>[];
    final List<int> years = draft.knownYears;

    if (years.isEmpty) {
      issues.add(
        const ValidationIssue.warning(
          'dates',
          'No dates. The festival appears with its lunar rule and no countdown.',
        ),
      );
      return issues;
    }

    // A gap silently drops the countdown for one cycle and then brings it back,
    // which from the outside looks like a bug in the app.
    for (int i = 1; i < years.length; i++) {
      if (years[i] != years[i - 1] + 1) {
        issues.add(
          ValidationIssue(
            'dates',
            'Missing ${years[i] - years[i - 1] == 2 ? 'the year' : 'years'} '
                'between ${years[i - 1]} and ${years[i]}. A gap hides the '
                'countdown for that year and then brings it back.',
          ),
        );
        break;
      }
    }

    // The parser already drops a row filed under a year its date does not fall
    // in, so a mismatch reaches here as a *missing* year rather than a wrong
    // one. Checking anyway costs nothing and documents the invariant.
    for (final int year in years) {
      final DateTime date = draft.dates[year]!;
      if (date.year != year) {
        issues.add(
          ValidationIssue(
            'dates',
            'The $year entry falls in ${date.year}.',
          ),
        );
        break;
      }
    }

    // Year-on-year plausibility. This is the check that catches a transposed
    // digit — the failure a human reading the table would never notice.
    for (int i = 1; i < years.length; i++) {
      final int drift = yearOnYearDrift(
        draft.dates[years[i - 1]]!,
        draft.dates[years[i]]!,
      );
      if (drift.abs() > maxYearOnYearDriftDays) {
        issues.add(
          ValidationIssue(
            'dates',
            'The date moves $drift days between ${years[i - 1]} and '
                '${years[i]}. A lunisolar festival shifts about 11 days earlier '
                'each year, or ~19 later across an adhika masa — this looks '
                'like a typo.',
          ),
        );
        break;
      }
    }

    // Uneven coverage is not broken, but it splits the hub into dated and
    // undated halves for no reason a reader could understand. A warning rather
    // than an error because extending the table has to start somewhere.
    if (calendarYears.isNotEmpty) {
      final Set<int> mine = years.toSet();
      final Set<int> extra = mine.difference(calendarYears);
      final Set<int> absent = calendarYears.difference(mine);

      if (extra.isNotEmpty) {
        issues.add(
          ValidationIssue.warning(
            'dates',
            'Only this festival covers ${_yearList(extra)}. Until the others '
                'are extended too, the calendar is dated for some festivals and '
                'not others.',
          ),
        );
      } else if (absent.isNotEmpty) {
        issues.add(
          ValidationIssue.warning(
            'dates',
            'The rest of the calendar covers ${_yearList(absent)} and this does '
                'not, so it will be the only festival without a countdown.',
          ),
        );
      }
    }

    return issues;
  }

  /// Days between two consecutive occurrences, normalised across the year
  /// boundary — negative when the festival moves earlier, which is the normal
  /// direction for a lunisolar date.
  static int yearOnYearDrift(DateTime previous, DateTime current) => current
      .difference(DateTime(current.year, previous.month, previous.day))
      .inDays;

  static String _yearList(Set<int> years) {
    final List<int> sorted = years.toList()..sort();
    return sorted.join(', ');
  }
}

// ---------------------------------------------------------------------------
// Publish state
// ---------------------------------------------------------------------------

/// Where a record's live value comes from.
///
/// The three cases exist because "undo" means something different in each, and
/// conflating them would put a destructive action behind a button the admin
/// thinks is safe. Reverting a [bundled] record is a no-op; reverting an
/// [edited] one restores the shipped text; "reverting" an [added] one deletes
/// the only copy that exists.
enum PublishState {
  /// Shipped in the app binary, never overridden. Reverting does nothing.
  bundled,

  /// Shipped in the binary and overridden in Firestore. Reverting restores the
  /// bundled text on every device.
  edited,

  /// Exists only in Firestore. Deleting it removes it everywhere, with no
  /// bundled copy to fall back to.
  added;

  bool get isOverridden => this != PublishState.bundled;

  String get label => switch (this) {
        PublishState.bundled => 'Bundled',
        PublishState.edited => 'Edited',
        PublishState.added => 'Added',
      };

  /// What the destructive action does, spelled out. Shown on the confirmation
  /// so the difference is on screen at the moment it matters.
  String get revertConsequence => switch (this) {
        PublishState.bundled => 'Nothing to undo — this is the bundled version.',
        PublishState.edited =>
          'Your edits are deleted and every device goes back to the version '
              'shipped in the app. The bundled text is untouched by this.',
        PublishState.added =>
          'This is the only copy. Deleting it removes it from every device, and '
              'anyone who bookmarked it is left with a bookmark that resolves '
              'to nothing.',
      };
}

/// One row in a `content` / `categories` / `festivals` admin list.
@immutable
class AdminRecord<T> {
  const AdminRecord({
    required this.id,
    required this.value,
    required this.state,
  });

  final String id;
  final T value;
  final PublishState state;
}

/// Resolves [PublishState] for an id.
PublishState publishStateFor({
  required String id,
  required Set<String> bundledIds,
  required Set<String> overriddenIds,
}) {
  final bool bundled = bundledIds.contains(id);
  final bool overridden = overriddenIds.contains(id);

  if (!overridden) return PublishState.bundled;
  return bundled ? PublishState.edited : PublishState.added;
}

// ---------------------------------------------------------------------------
// Audit
// ---------------------------------------------------------------------------

/// What an admin write did.
enum AuditAction {
  created,
  updated,
  reverted,
  deleted,
  imported;

  static AuditAction fromName(String? name) => AuditAction.values.firstWhere(
        (AuditAction a) => a.name == name,
        orElse: () => AuditAction.updated,
      );

  String get label => switch (this) {
        AuditAction.created => 'Created',
        AuditAction.updated => 'Updated',
        AuditAction.reverted => 'Reverted to bundled',
        AuditAction.deleted => 'Deleted',
        AuditAction.imported => 'Imported seed data',
      };
}

/// One entry in the append-only audit log.
///
/// Records who, what and when — not the before-and-after. Storing full document
/// snapshots would make the log the largest collection in the project and turn
/// a content-management feature into a version-control system, badly. What this
/// answers is "who touched this and when", which is the question actually asked
/// when something looks wrong.
@immutable
class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.action,
    required this.collection,
    required this.documentId,
    required this.at,
    this.actorUid,
    this.actorEmail,
    this.summary,
  });

  final String id;
  final AuditAction action;
  final String collection;
  final String documentId;
  final DateTime at;
  final String? actorUid;
  final String? actorEmail;

  /// A short human line, e.g. `Diwali · 2028 added`.
  final String? summary;

  String get actor => actorEmail ?? actorUid ?? 'unknown';

  factory AuditEntry.fromJson(String id, Map<String, dynamic> json) => AuditEntry(
        id: id,
        action: AuditAction.fromName(json['action'] as String?),
        collection: json['collection'] as String? ?? '',
        documentId: json['documentId'] as String? ?? '',
        at: DateTime.tryParse(json['at'] as String? ?? '') ?? DateTime(1970),
        actorUid: json['actorUid'] as String?,
        actorEmail: json['actorEmail'] as String?,
        summary: json['summary'] as String?,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'action': action.name,
        'collection': collection,
        'documentId': documentId,
        'at': at.toIso8601String(),
        'actorUid': actorUid,
        'actorEmail': actorEmail,
        'summary': summary,
      };
}

/// The outcome of pushing the bundled seed into an empty Firestore project.
@immutable
class ImportReport {
  const ImportReport({
    required this.categories,
    required this.content,
    required this.festivals,
    required this.skipped,
  });

  const ImportReport.empty()
      : categories = 0,
        content = 0,
        festivals = 0,
        skipped = 0;

  final int categories;
  final int content;
  final int festivals;

  /// Documents left alone because they already existed. The import never
  /// overwrites: a fresh-project convenience must not be able to wipe live
  /// edits because somebody tapped it twice.
  final int skipped;

  int get written => categories + content + festivals;

  bool get isEmpty => written == 0 && skipped == 0;
}

bool _isHttpUrl(String value) {
  final Uri? uri = Uri.tryParse(value.trim());
  return uri != null &&
      uri.hasScheme &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty;
}
