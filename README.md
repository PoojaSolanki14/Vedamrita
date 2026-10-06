# 🕉 Vedamrita

**वेद (knowledge) + अमृत (nectar)** — The Divine Essence of the Vedas.

A Hindu spiritual learning app: read, understand, search, bookmark and listen to
mantras, shlokas and stotras — each in its original Sanskrit with plain-language
meanings in **Hindi** and **Gujarati**.

> **Status: all eight phases complete.**
> Analyzer clean, 283 tests passing, Android release build verified.

---

## Run it now

```bash
flutter pub get
flutter run
```

That is the whole setup. **No Firebase project is required to run the app.**
Vedamrita ships its entire library bundled in the binary and works fully
offline from first launch.

---

## What Phase 1 delivers

| Area | Included |
|---|---|
| **Onboarding** | Animated splash, 3-page intro, Google Sign-In, full-featured Guest mode |
| **Home** | Greeting, Today's Shloka, Continue Reading, category rail, Recently Viewed, Most Loved, Daily Quote |
| **Library** | 13 categories as deity-coloured cards; category screens with collapsing gradient headers |
| **Reader** | Sanskrit + Hindi + Gujarati sections, selectable text, per-section copy, share, bookmark, audio bar |
| **Search** | Instant, offline, diacritic-folded; searches title, deity, tags, Sanskrit; history + suggestions |
| **Favorites** | Unlimited bookmarks, swipe-to-remove with undo, cloud sync when signed in |
| **Settings** | Light/dark/system theme, 4 text sizes with live preview, preferred meaning language, about, legal |
| **Profile** | Reading statistics, account management, history controls |
| **Offline** | Bundled seed data + Hive cache + Firestore cache, three layers deep |

## What Phase 2 adds

| Area | Included |
|---|---|
| **Background audio** | Playback continues when backgrounded or screen-locked, with lock-screen and notification transport controls |
| **Queue** | Play a whole category, next/previous, repeat off/one/all |
| **Full player** | Draggable sheet with scrubbing, speed, repeat, and "read along" |
| **Sleep timer** | 5–60 min presets plus "end of verse"; pauses rather than stops |
| **Downloads** | Per-shloka and whole-category download, live progress, cancel, storage usage, delete |
| **Reminders** | Morning / evening / daily-shloka, user-set times, timezone-correct daily recurrence |

**Note:** the audio and download features are infrastructure ahead of the data
— no seed shloka has an `audioUrl` yet. Every entry point checks before
offering to play or download, so nothing renders a dead button in the meantime.
They light up per-shloka the moment recordings land in Storage.

## What Phase 3 adds

| Area | Included |
|---|---|
| **Statistics** | Per-day activity tracking, 7/14/30-day chart, category breakdown, milestones |
| **Advanced search** | Filter by category / favourites / has-audio / downloaded, three sort orders, active-count badge |
| **Collections** | 10 curated themed sets ("Before Study", "In Times of Loss", "One-Minute Verses"), Home rail, detail screens |
| **Personalisation** | Favourite deity pinned to Home, per-section visibility and reordering |

## What Phase 4 adds

| Area | Included |
|---|---|
| **Festival hub** | 17 festivals through the year — date, meaning, traditional observances, and the verses that belong to each |
| **Home** | A greeting banner on the morning of a festival, and a "coming up" rail for anything within two months |
| **Countdown** | "Today", "Day 3 of 9", "Tomorrow", "11–19 Oct" — never a bare day count for something happening now |
| **Reminders** | One switch for the whole calendar, with time and how many days ahead; taps land on the festival |
| **Search** | Festivals are their own result section, matched on English name, Devanagari name, description and lunar rule |

## What Phase 5 adds

| Area | Included |
|---|---|
| **Scripture library** | Complete texts as texts — a work, its chapters, and verses read in order, separate from the deity categories |
| **Lazy loading** | The index is bundled and always in memory; chapter bodies load on demand into a six-deep LRU cache |
| **Progress** | Distinct verses opened per work, where to resume, and tick marks on the verse list |
| **Reading through** | Next/previous crosses chapter boundaries, so a work reads as one document |
| **Search** | Works and chapters are their own result section; full-text search *within* one work is a deliberate, bounded act |
| **Partial texts** | A work still being added declares its real length, so the reader is told "1 of 18 chapters" rather than shown a whole. Nothing in the library is partial today; the machinery stays for what comes next |

### On what is actually in the library

**2 works · 719 verses.** The complete **Bhagavad Gita** — all eighteen
chapters, all 700 verses — and the complete **Isha Upanishad**, all eighteen
verses plus the shanti mantra that opens and closes them.

Both works are now flagged `isComplete: true` and neither declares an
`authoredChapterCount`, because there is nothing left to declare. The
machinery for partial works remains and is still enforced: a test asserts that
any work flagged incomplete must declare how much is missing, since without
the declared length a partial work quietly reports itself as whole — the one
failure mode this feature could have that a reader would never catch.

### On verse numbering

Verse ids are structural — `bhagavad_gita_1_47` — and that convention is load-
bearing. It is what lets any id resolve straight to the one file that could
contain it, with no id-to-chapter map to bundle or keep in sync, and it is what
every deep link and every saved bookmark is built on.

Which makes the recension a correctness question rather than a matter of taste.
Gita chapter 1 has 47 numbered verses but 46 full shlokas, because 1.37 is a
single-line half-verse in the Gita Press text. Collapsing it into its
neighbour — the obvious thing to do, since it reads as one sentence — silently
shifts every later verse one below its printed number, so `bhagavad_gita_1_47`
resolves to nothing and every other id in the chapter points at the wrong
verse while looking completely fine. The corpus had exactly that bug; the
contiguity and index-versus-body tests exist because of it.

## What Phase 6 adds

| Area | Included |
|---|---|
| **Sync engine** | One contract, one orchestrator, one honest status. Runs are serialised, and one collection failing never abandons the others |
| **Triggers** | Sign-in, regaining connectivity, returning to the app, and an explicit "Sync now" — where before it ran once per sign-in and never again |
| **What syncs** | Favourites, reading history, per-day reading stats, scripture progress, and the account half of preferences |
| **Cross-device profile** | An account document with identity, last-active time and preferences, so a new device arrives already knowing you |
| **Guest migration** | Signing in merges rather than replaces, so a session's reading done beforehand is adopted, not overwritten |
| **Honest status** | "3 waiting to sync" or "Last backed up · 2 hr ago" — derived from the queue, not asserted |

### On what does not sync

Theme, font size, keep-screen-awake and show-transliteration stay on the device.
They are properties of *this screen in this room* — a phone at night and a
tablet at a desk want different answers, and forcing them to agree is a
misfeature dressed as a feature.

Preferred meaning language, favourite deity, home layout and reminder times do
follow the account, because those are facts about the *person*. A new device
that does not know them is a new device that has to be set up again.

`AccountRepository._accountKeys` is that line written down, and a test asserts
the device-only keys stay off it. The two halves are one careless `copyWith`
apart, and the failure is silent in the worst direction: someone's phone quietly
switching to dark mode because their tablet did.

### On merging, which is where sync actually goes wrong

Sync failures are rarely crashes. They are a number that is quietly too low, or
a reassuring label over an empty queue. Each collection here gets the merge its
data actually needs, and the three are genuinely different:

**Favourites — union, with tombstones.** A favourite is a low-stakes, intended
addition, so keeping one the user removed elsewhere costs far less than silently
losing one they added. Removals are the exception and are always honoured, which
is why un-favouriting writes a tombstone rather than deleting the row.

**Scripture progress — pure union.** The one collection that cannot conflict: no
device can un-read a verse, so there is no removal to lose and no order to
disagree about. Only "where I left off" needs a tie-break, and getting that wrong
costs one tap on a chapter list.

**Reading stats — per-device attribution.** This is the one that looks easy and
is not. Twelve minutes on a phone and five on a tablet on the same day is
seventeen minutes, and last-write-wins gives you twelve. Taking the maximum —
the obvious fix — still loses the five, every single day, invisibly. Summing on
read is worse: a sync that runs twice counts the same minutes again.

So each day's document holds one entry **per device**, each written only by the
device that owns it, and the total is the sum across entries. That is correct
*and* idempotent — re-running a sync rewrites the same slot with the same number.
The cost is a second local box: `box_daily_activity` holds what this device read,
`box_remote_activity` holds everyone else's, and they are only ever added on
read. Merging them on write would make the local record unreportable, because
the device could no longer tell which of the seconds in it were its own.

Device ids are generated locally, never derived from hardware, and go nowhere
but the user's own account document. Regenerating one on reinstall costs a new
attribution bucket and nothing else.

### On saying "Synced"

The profile tile used to read *"Synced — favorites and reading progress are
backed up"* for anyone signed in. On a device that had been offline since
sign-in that was false, in the most damaging possible direction: it told someone
their data was safe while it sat in a queue.

`SyncState.isFullySynced` now requires a successful run to have happened *and*
an empty queue. Nothing pending is not the same as everything sent, and a test
holds the two apart. Being signed out or offline is not reported as a failure —
that is the app working as designed, and only a sync the user explicitly asked
for is allowed to surface an error.

## What Phase 7 adds

| Area | Included |
|---|---|
| **Admin panel** | Edit the live library from inside the app — shlokas, categories and festivals — behind an `admin` custom claim |
| **Validation** | The same invariants the seed tests assert, enforced at the point of authoring rather than at review time |
| **Festival overrides** | A Firestore layer under the bundled calendar, so a new year of dates ships without an app release |
| **Revert** | Bundled / Edited / Added, with a different undo for each and the consequence spelled out before it runs |
| **Seed import** | Push the bundled library into a fresh Firestore project. Skips what exists; never overwrites |
| **Change log** | Append-only record of who edited what, unwritable even by the person it records |

The panel lives at `/settings/admin` and appears in Settings only for accounts
carrying the claim. It is the same app, so it runs on a phone — but the
intended surface is the existing web target, where `flutter run -d chrome`
gives a desktop console with a real keyboard and no duplicated models to keep
in sync.

## What Phase 8 adds

| Area | Included |
|---|---|
| **Word by word** | Per-word Sanskrit glosses with sandhi split out, in Hindi and Gujarati, for twelve verses |
| **Pronunciation** | Every verse broken into its written units with romanisation — computed, so it works on all of them — plus a full guide to the script |
| **For children** | Twelve verses rewritten in plain words, with an occasion, one line to learn first, and the story behind it |
| **Home screen widget** | Today's shloka on the Android home screen, tapping through to the verse itself |
| **Bundled fonts** | All five families ship in the binary; `google_fonts` removed entirely |
| **Release readiness** | App icon and themed launch splash generated, release signing wired to a gitignored keystore |

### On the one rule the whole layer runs on

Word glosses exist for twelve verses. The children's selection points at twelve.
The corpus is hundreds. So **every entry point asks whether the data exists
before it offers itself** — the same pattern the audio stack has used since
Phase 2, now used three times and worth naming: *infrastructure ahead of data is
fine as long as the absence of data is never visible as a broken control.*

A reader opening a verse with no gloss sees no gloss section. Not an empty one,
not a "coming soon" — nothing. The alternative is a feature that is 95% dead
buttons.

### On aksharas, which are not syllables

The pronunciation breakdown is **computed from the Devanagari**, not authored.
That is the only reason it could ship at all: hand-authoring a breakdown for
sixty shlokas plus seven hundred Gita verses is a project, whereas deriving it
is a hundred lines that covers every verse the app will ever hold — including
ones added through the Phase 7 admin panel long after the code was written.

The unit is the **akshara**: one written cluster, with its conjuncts, vowel sign
and nasal marks. That is what the eye lands on and the right chunk for someone
learning to read.

It is emphatically not a phonetic syllable. `तत्सवितुर्वरेण्यं` is spoken
*tat-sa-vi-tur-va-re-ṇyaṁ*, but written `त · त्स · वि · तु · र्व · रे · ण्यं` —
the unit `त्स` spans the end of *tat* and the start of *sa*, because the `त्`
closing one syllable is written joined to the `स` opening the next. The counts
happen to agree for this verse and routinely do not.

So the UI says "written units" and never "syllables", and a test asserts the
boundary divergence so that anyone about to relabel it has to change the test
first.

### On the romanisation, and a standard not followed

Strict IAST writes च as `c`, श as `ś` and ष as `ṣ`. The generated
transliteration writes `ch`, `śh` and `ṣh` instead, because that is what the
bundled transliterations have always used — `kadāchana`, `paśhyantu`,
`viṣhṇuṁ`.

Consistency beat conformity here. The authored line and the computed one sit
inches apart on the same screen, and a reader who sees `prachodayāt` above and
`pra-co-da-yāt` below learns only that the app disagrees with itself. It is also
the friendlier answer for the audience: `c` is read as *k* or *s* by everyone who
has not been taught otherwise, and the whole point of the guide is to stop
someone guessing.

### On the pronunciation guide having no audio

The obvious way to teach pronunciation is a recording per letter. There are no
recordings — the audio stack has been built and wired since Phase 2 and no
`audioUrl` is populated yet — so a guide built on audio would have shipped as
fifty silent buttons.

Describing the sound turned out not to be a compromise. *"The tongue curls back
and its underside touches the ridge behind the teeth"* is a thing a reader can
**do**, and doing it is what fixes ट versus त. A recording lets someone hear the
difference; an instruction lets them make it. When recordings land they go
beside this, not instead of it.

### On the children's section being written rather than filtered

The cheap version of this feature is a "short verses" filter, and it would have
been useless. What makes a shloka work for a seven-year old is not its length —
it is that somebody wrote the meaning in words a seven-year old uses and gave it
an occasion. `त्वमेव माता च पिता त्वमेव` under its adult gloss is not a
children's verse; the same Sanskrit under *"you are my mother and my father
too"* is.

So every card is hand-written and the section is exactly as large as the writing
that has been done. There is also **no kids mode** — no PIN, no restricted
build, no locked library. It is a doorway into the same corpus with the same
bookmarks, and every card opens the real shloka. An app about scripture has no
business deciding a child may not read the rest of it.

### On the widget, and what it is allowed to be wrong about

A home screen widget is drawn by the launcher, in the launcher's process, at
moments the app has no say over — a reboot, a resize, a wallpaper change. No
Flutter engine is running then, and starting one to draw a card would be slow
and, on modern Android, blocked from the background anyway.

So the app writes the verse into shared preferences and the widget only ever
reads. The consequence is stated rather than hidden: **a device that has not
opened the app since midnight shows yesterday's verse.** The alternative is a
widget that is blank until something launches the app, which is worse. The app
pushes an update on launch and on every resume, and skips the write when the
verse has not changed — otherwise every foreground would make some launchers
visibly flicker.

`updatePeriodMillis` is deliberately `0`. Android clamps anything under thirty
minutes to thirty minutes, and polling a value that can only change when the app
runs is battery spent for nothing.

**iOS has the Dart half and not the native half.** A WidgetKit extension has to
be added as a target in Xcode, which cannot be scripted and cannot be built or
verified on Windows. Every call is a safe no-op there until it is added; see
*Before you ship*.

### On dropping google_fonts

The fonts are bundled — all five families, every weight the app asks for, 1.6 MB
total — and `google_fonts` is gone rather than merely configured not to fetch.

Its runtime fetching is disabled by a flag, and a flag is something a later
change flips back without anyone remembering that a first launch in airplane
mode is a case this app has to handle. For Latin text a fallback face is a
slightly different look. For Devanagari and Gujarati it is missing or
wrongly-shaped glyphs on every screen. A test asserts that every family named in
`AppFonts` is declared in `pubspec.yaml`, that every declared file exists, and
that every weight used in code is bundled — because a missing weight does not
throw, it silently substitutes the nearest one.

### On the claim, and what actually protects the library

`AdminSession` reads `admin` from the ID token's custom claims. That is a **UI
gate and nothing more.** A claim is trivially readable and, on a patched client,
trivially assertable. What stops an arbitrary client rewriting scripture for
every reader is `firestore.rules`, which checks the same claim server-side on
every write.

The distinction decides where a bug is fatal. If the session check wrongly
returns granted, an admin sees an editor whose saves are rejected — annoying.
If the rules were wrong, anyone could rewrite the Gita for everyone.

Custom claims are baked into the token at issue time, which produces the one
genuinely confusing failure here: an account granted admin a minute ago keeps
reporting *no claim* until its token rotates, up to an hour later. Being granted
access and being refused it look identical. So the screen names that explicitly,
shows when the token was last read, and offers a forced refresh. Each refusal —
no Firebase project, signed out, no claim, could not check — says a different
thing, because sending someone to check the rules when the real answer is "you
are in a lift" costs an afternoon.

### On saving being publishing

There is no draft state. A save is live to every reader on their next refresh.

That is a real trade, and it was made rather than defaulted into. A
draft/publish flow would catch a bad edit before anyone saw it — but it needs a
second collection that the read path has to merge, which means two sources of
truth for what a verse says, and the merge is the part that goes wrong. Against
that: the honest undo already exists in every binary. Anything that shipped in
the app can be restored with one tap, and that restore cannot itself fail.

So the panel says *Publish* on the button and states plainly at the top of the
hub that there is no safety net. An editor that implies one it does not have is
worse than one that admits it.

### On the three kinds of undo

Every record is one of three things, and the difference is the whole reason the
list labels them:

**Bundled** — shipped in the binary, never overridden. Nothing to undo.
**Edited** — shipped *and* overridden. Reverting deletes the override and every
device goes back to the version in the app.
**Added** — exists only in Firestore. There is no bundled copy, so "reverting"
destroys the only one, and anyone who bookmarked it is left with a bookmark that
resolves to nothing.

Edited and Added are the same Firestore delete and completely different acts.
The state is computed against the **seed** ids rather than the merged corpus —
asking the merged view what is bundled answers "everything", which collapses
Added into Edited and puts an irreversible delete behind a dialog reading *your
edits are undone*. A test holds the two apart.

### On what the validators are for

The seed tests catch a hand-edited JSON file with a missing Gujarati meaning
before it ships. Nothing caught the same mistake made through an admin form,
and the admin form is the worse case: the bundled corpus is reviewed by a human
before release, and a Firestore write is not reviewed by anyone.

So `ContentValidator`, `CategoryValidator` and `FestivalValidator` mirror those
assertions at the point of authoring. Errors block the save; warnings do not.
The split is by consequence, not by confidence: a missing Gujarati meaning
renders as a silently absent section and is fatal, while a missing
transliteration costs a pronunciation line and is not. An empty category is a
warning only because creating one has to precede filling it.

The rule that keeps the two sets honest is asserted directly: **every bundled
record is run through the editor's own validator**, and any error is a test
failure. Run in that direction, a validator tightened into something nobody can
author against fails immediately rather than at 2am against a live corpus.

The id pattern is enforced rather than merely preferred, because ids are
load-bearing well past the database — deep links, saved bookmarks, download
filenames on disk, and for scripture the chapter the verse resolves back to. An
id with a space in it breaks a different one of those on every platform.

### On editing festivals, and why they got a Firestore layer

`assets/data/festivals.json` carries 2026 and 2027. Past that the countdown
stops — correctly, by design — and the only way to add 2028 was an app release
every user had to install, for one line of JSON per festival.

Festivals now merge the same way content does: a document in `festivals/`
replaces its bundled counterpart entirely. The editor loads the live version
rather than the bundled one, so a second edit builds on the first.

The date table gets its own editor, and it shows the **year-on-year drift beside
every row**. A list of dates tells you nothing about whether they are right. A
list that reads `−11 d` down the column makes a transposed digit — 11 August for
8 November — jump out as `−89 d` without anyone checking anything. The ±32 day
band is the same one `phase4_test.dart` enforces on the bundled table, and a
test asserts the two constants agree; if they drifted, the panel could publish a
date the tests would reject on the next import.

None of this makes a date *correct*. A plausible wrong date is still
indistinguishable from a right one, and the answer to that remains a published
panchang. See `assets/data/README.md`.

### On the audit log

It records who, what and when — not the before and after. Full document
snapshots would make it the largest collection in the project and turn content
management into a bad version-control system. The question actually asked when
something looks wrong on a reader's screen is *who touched this*, and that is
what it answers.

`update` and `delete` are denied to everyone in the rules, admins included. A
log its own subject can rewrite answers no question worth asking; a bad entry is
corrected by writing another one. The actor is taken from the token rather than
trusted from the request body, so an entry cannot be filed under someone else's
name.

### On what the panel cannot edit

Scripture works — the Gita's 700 verses, the Upanishads — stay bulk-authored as
JSON under `assets/data/scripture/`. Seven hundred verses is not a form, and the
tests that guard that corpus check the index against the chapter bodies, which a
per-verse editor would have to reimplement to stay safe. Collections and daily
quotes are likewise still bundled: neither expires, so neither pays for a
Firestore layer.

### On festival dates

This is the part of the app most able to be quietly wrong, so it is worth being
explicit about how it works.

Almost every festival here falls on a *tithi* in a lunisolar calendar —
Mahashivratri is Phalguna Krishna Chaturdashi, somewhere between mid-February
and early March. Computing that honestly needs true lunar longitudes, sunrise at
the observer's latitude, and a regional convention for which day owns a tithi
spanning two sunrises. Approximating it yields dates that are wrong by a day,
occasionally and unpredictably — which is the worst possible failure here,
because a wrong date is indistinguishable from a right one until someone misses
the festival.

So dates are **authored per year** in `assets/data/festivals.json`, currently
through 2027, and the whole feature is built around that table being finite.
Past the last authored year a festival still appears with its description, its
observances and its verses; the countdown is replaced by its rule in the
traditional calendar and a line pointing the reader at their own panchang.
`FestivalModel.nextOccurrence` returning null is a supported state, not an
error path.

The tests catch a gap year, a date filed under the wrong year, a festival
covering different years from the others, and a year-on-year shift outside
±32 days — a lunisolar festival moves ~11 days earlier each year, or ~19 later
across an adhika masa, so anything outside that band is a typo. What they cannot
catch is a date that is plausible and wrong, which is why
`assets/data/README.md` says to check each new year against a published panchang.

The app also says, wherever it shows a date, that regional traditions place some
festivals a day either side — Janmashtami and Diwali routinely differ across
India in the same year. Presenting one date as *the* date would be a claim the
app cannot support.

### On the charts

The obvious move was to reuse the deity gradients for the category breakdown.
Running them through the palette validator showed four of them are near-identical
navies — ΔE 8.5 for normal vision, well under the 15 floor. Fine as large
separated cards, unusable as adjacent chart marks.

So the charts encode magnitude with a **single validated hue** and let text
labels carry identity. `#C96A15` (light) and `#C98336` (dark) both pass contrast,
lightness-band and chroma checks against their surfaces. See `ChartColors` in
`lib/core/widgets/activity_chart.dart`.

### On statistics framing

There is **no streak**, and there never will be. Every number on the dashboard
can only go up, unreached milestones are dimmed rather than crossed out, and the
per-period average is computed over *active* days — so someone who reads deeply
twice a week sees an honest number rather than one that looks like failure. An
app about scripture has no business making anyone feel they have failed at
devotion because they missed a Tuesday.

### Bundled content

**13 categories · 60+ shlokas · every one in three scripts.**

Bhagavad Gita (10 verses) · Shiva (7) · Hanuman (5, including the complete
40-verse Chalisa) · Krishna (5) · Rama (4) · Vishnu (3) · Ganesha (4) ·
Lakshmi (4) · Saraswati (3) · Devi & Shakti (5) · Gayatri (3) · Navagraha (3) ·
Daily Prayers (9).

Plus **17 festivals** with dates, observances and reading lists, and **2 complete-text
works** in the separate scripture corpus (see [Phase 5](#what-phase-5-adds)).

The Phase 8 layer adds **12 word-by-word glosses**, **12 children's cards** and
the pronunciation guide — 11 vowels, 6 articulation groups and 7 rules. The
per-verse pronunciation breakdown is not in this count because it is computed
rather than authored, and so covers all 719 verses and every shloka.

Content lives in `assets/data/` as plain JSON — you can add a shloka without
touching a line of Dart. Bump `SeedDataSource.seedVersion` when you do, so
existing installs re-seed their cache. See `assets/data/README.md` for the
authoring rules, and in particular for how to extend the festival date table.

---

## Architecture

Clean Architecture with a strict dependency direction — presentation depends on
providers, providers on repositories, repositories on services. Nothing points
back up.

```
lib/
├── main.dart                  Bootstrap: Hive → connectivity → Firebase → runApp
├── app.dart                   MaterialApp.router, theme wiring
├── core/
│   ├── constants/             App constants, Firestore paths, Hive box names
│   ├── theme/                 Colours, typography, dimensions, ThemeData
│   ├── router/                GoRouter + route constants + navigation extensions
│   ├── services/              Firebase, Hive, connectivity, audio
│   ├── helpers/               Logger, formatters, greeting
│   ├── extensions/            BuildContext and String extensions
│   └── widgets/               Cards, states, skeletons, tiles
├── shared/
│   ├── models/                Immutable value types with JSON round-trips
│   ├── repositories/          Offline-first data access
│   ├── providers/             Riverpod graph (DI root)
│   └── utils/                 Result, Debouncer
└── features/                  One folder per screen area
```

### Three design decisions worth knowing

**1. Firebase is optional at runtime.**
`FirebaseService.isAvailable` gates every network path. With no Firebase
project the app runs local-only, and every feature except cloud sync works
identically. This is not just developer convenience — it is what lets someone
who has never had a stable connection open the app and read.

**2. Reads never block on the network.**
`ContentRepository` merges three layers in order: bundled seed → Hive cache →
Firestore. A read resolves from the first two instantly and refreshes the third
in the background. Firestore content overrides seed content of the same id, so
a typo in a bundled verse can be corrected server-side without an app update.

**3. Writes are local-first with explicit sync bookkeeping, and every
repository that syncs implements one contract.**
`Syncable` gives the engine a `syncPending` (flush what is queued) and a
`syncAll` (reconcile both ways), and `SyncService` iterates whatever is
registered. A new synced collection is registered once and every trigger picks
it up — before this, sync was two hard-coded calls in the sign-in handler.
Favouriting writes to Hive and returns immediately; the Firestore write is
fire-and-forget with a `pendingSync` flag for retry. Un-favouriting offline
writes a *tombstone* rather than deleting the row — otherwise the next sync
would see "missing locally, present remotely" and helpfully restore the
bookmark the user just removed.

---

## Enabling Firebase (optional)

Everything below is optional. The app is fully functional without it.

```bash
dart pub global activate flutterfire_cli
flutterfire configure --project=<your-project-id>
```

Then pass the generated options in `lib/main.dart`:

```dart
import 'firebase_options.dart';
...
FirebaseService.instance.init(options: DefaultFirebaseOptions.currentPlatform),
```

Then in the Firebase console:

1. **Authentication** → enable the **Google** provider.
2. **Firestore** → create a database.
3. Deploy the included rules:
   ```bash
   firebase deploy --only firestore:rules,storage
   ```

### Android extras for Google Sign-In

Add your debug and release SHA-1 fingerprints to the Firebase Android app, or
sign-in fails with `ApiException: 10`:

```bash
cd android && ./gradlew signingReport
```

### Firestore shape

```
categories/{categoryId}     → id, title, subtitle, description, emoji, order, tags
content/{contentId}         → categoryId, title, subtitle, order, audioUrl, tags,
                              isFeatured, isPopular, isDaily,
                              translations: { sanskrit, transliteration,
                                              hindiMeaning, gujaratiMeaning }
festivals/{festivalId}      → title, sanskritTitle, subtitle, description, emoji,
                              order, lunarRule, durationDays, categoryId,
                              contentIds[], observances[], greeting, gradient[],
                              dates: { "2028": "2028-10-17", … }
admin_audit/{entryId}       → action, collection, documentId, at,
                              actorUid, actorEmail, summary   (append-only)
users/{uid}                          → displayName, email, photoUrl, createdAt,
                                       lastActiveAt, lastDeviceId,
                                       preferences, preferencesUpdatedAt
users/{uid}/bookmarks/{contentId}
users/{uid}/reading_history/{contentId}
users/{uid}/activity/{yyyy-MM-dd}    → devices: { deviceId: { seconds, opens,
                                       completions } }, updatedAt
users/{uid}/scripture_progress/{workId}
                                     → verseIds[], lastChapter, lastVerseId,
                                       updatedAt
```

Everything under `users/{uid}` is owner-only, field-validated and size-capped in
`firestore.rules` — the validation matters even though only the owner can write,
because it is what stops a modified client turning a profile document into
storage you pay for.

The JSON in `assets/data/` matches this schema exactly, so seeding Firestore is
a straight import — which is what **Content admin → Import bundled data** does.

### Granting admin access

Content, category and festival writes require an `admin` custom claim. Set it
once per editor with the Admin SDK:

```js
await admin.auth().setCustomUserClaims(uid, { admin: true });
```

The claim rides in the ID token, so it does not appear in the app until that
token is reissued — up to an hour. **Settings → Content admin → Refresh my
access** forces it immediately. Until the claim lands the admin section is
absent from Settings entirely, which is the intended state for every account
that will never have it.

---

## Before you ship

Done in Phase 8:

- [x] **Fonts are bundled.** All five families ship in `assets/fonts/` and
      `google_fonts` has been removed, so nothing is fetched at runtime.
- [x] **App icon and launch splash.** Generated from `assets/icon/` via
      `flutter_launcher_icons`, with a themed launch background that matches the
      Flutter splash so a cold start does not flash. Re-run
      `dart run flutter_launcher_icons` after changing the source art.
- [x] **Release signing is wired.** `android/app/build.gradle.kts` reads
      `android/key.properties`, which is gitignored. See below.

These are the real remaining items, and none of them is something the code can
do for you:

- [ ] **Create the upload keystore.** Signing is wired but there is no key. Run:
      ```bash
      keytool -genkey -v -keystore ~/vedamrita-upload.jks \
        -keyalg RSA -keysize 2048 -validity 10000 -alias upload
      ```
      then create `android/key.properties`:
      ```properties
      storePassword=…
      keyPassword=…
      keyAlias=upload
      storeFile=/absolute/path/to/vedamrita-upload.jks
      ```
      Until that file exists, release builds fall back to the debug key and
      print a warning saying so. **Back the keystore up somewhere you will still
      have it in five years** — losing it means losing the ability to update the
      app at all.
- [ ] **Real URLs.** `AppConstants` points at placeholder privacy/terms URLs and
      a placeholder iOS App ID.
- [ ] **Ship an App Bundle, not the APK.** `flutter build apk --release`
      produces a 74 MB universal binary, and roughly 62 MB of that is the
      Flutter engine and compiled Dart for three ABIs that no single device
      needs. `flutter build appbundle --release` lets Play deliver one, which
      takes the download to well under a third of that. The fonts added in
      Phase 8 account for 1.3 MB of the total. Build the store upload
      obfuscated, and keep the symbols so Crashlytics stack traces stay
      readable:
      ```bash
      flutter build appbundle --release --obfuscate --split-debug-info=build/symbols
      ```
      Archive `build/symbols` per release (it is not committed) and upload it
      with `firebase crashlytics:symbols:upload --app=<appId> build/symbols`.
- [ ] **The iOS widget extension.** The Dart side is done and the Android widget
      works. iOS needs a WidgetKit target added in Xcode — File → New → Target →
      Widget Extension — sharing the app group `group.com.vedamrita.vedamrita`
      already set in `WidgetService`. It cannot be scripted, and it cannot be
      built or verified on a Windows machine. Until it exists the widget calls
      are harmless no-ops on iOS.
- [ ] **Audio recordings.** No `audioUrl` is populated yet. The whole audio
      stack — background playback, queue, sleep timer, downloads — is built and
      wired, and appears per-shloka as soon as recordings are uploaded to
      Storage and the `audioUrl` field is set.
- [ ] **Verify the festival dates against a panchang.** `assets/data/festivals.json`
      carries 2026 and 2027 for 17 festivals. They are internally consistent as
      a lunisolar calendar — the tithi intervals between them check out — but
      they have not been checked against a published panchang, and that is a
      release blocker rather than a nice-to-have. Extend the table a year at a
      time from the same source; `assets/data/README.md` has the procedure.
      Since Phase 7 this can also be done from the admin panel and reaches
      existing installs without an update — but *authoring* a new year still
      belongs in the bundled JSON, so a fresh install has it offline on day one.
- [ ] **Proofread the Gita against a printed copy.** All eighteen chapters and
      700 verses are authored — this item used to say one chapter of eighteen
      and was left stale when Phase 5 finished the text. What remains is
      proofreading: the Sanskrit follows the Gita Press recension and was
      transcribed for this app rather than imported from a machine-readable
      source. The tests enforce structural integrity — contiguous numbering,
      index-versus-body counts, id resolution — and cannot catch a wrong
      syllable.
- [ ] **Extend the word-by-word glosses.** Twelve verses have one. The machinery
      handles absence correctly, so this is a content backlog rather than a
      blocker; `assets/data/word_by_word.json` has the format and the tests
      check that every gloss points at a real verse and carries both meanings.
- [ ] **Test reminders on a real device.** Xiaomi, Oppo, Vivo, OnePlus and
      Samsung all kill background alarms aggressively. The Reminders screen has
      a "send a test notification" action for exactly this; verify on the
      hardware your users actually have.

---

## Testing

```bash
flutter analyze     # clean
flutter test        # 283 passing
```

The seed tests are the ones worth keeping green: they assert every category has
content, every content item points at a real category, ids are unique across
files, and **every shloka has both a Hindi and a Gujarati meaning**. Those are
the mistakes a human makes editing JSON by hand, and each one ships a visibly
broken screen while the surrounding code stays perfectly correct.

The scripture tests guard a different shape of mistake. That corpus is split
across two places that have to agree and never check each other at runtime: the
index declares how many verses a chapter has, and the chapter file contains
them. The index is what the browsing UI trusts, and it is read without the
bodies ever being parsed — so a chapter claiming 72 verses and shipping 36 draws
a plausible, completely wrong progress bar and never throws. The tests assert
the two agree, that verse ids follow `workId_chapter_verse` and resolve back to
their own chapter, that numbering within a chapter has no gap, and that
`pubspec.yaml` bundles a directory for every indexed work — that last one being
invisible in debug, where the bundle is served off disk, and showing up only as
an empty library in a release build.

The sync tests target the third shape: things that are wrong without anything
throwing. The merge rules are pure static functions — `DailyActivity
.sumAcrossDevices` and `ScriptureRepository.mergeProgress` — specifically so the
arithmetic can be tested without a Firestore project. The network plumbing
around them is thin and boring; the arithmetic is where reading gets lost. The
tests assert that two devices on one day add up, that merging twice does not
double, that the verse union never shrinks against an empty remote, that
changing the theme leaves the account fingerprint untouched, and that an empty
queue before the first sync does not report itself as backed up.

The festival tests are the same idea applied to a dataset that expires. They
assert the date table has no gap year, that every festival covers the same
years, that no date is filed under the wrong year, and that each festival moves
by a plausible lunar interval year over year. They cannot tell you a date is
wrong — only that it is not obviously wrong. A panchang can.

The Phase 8 tests split along the line between computed and authored. The script
mechanics are code, so they are wrong the way code is wrong — a conjunct that
splits in the wrong place is wrong for every verse in the corpus at once — and
they are tested against verses with a known correct answer: `कृष्ण` is two
units, `त्र्यम्बकं` is three, `ज्ञ` and `क्ष` are one each, and a whole line
romanises with its spaces intact. The datasets are authored, so they fail
silently: every gloss and every children's card is checked to point at a verse
that still exists, to carry both meanings, and — the one worth having — the line
a child is told to learn first is checked to actually occur in the verse.

The admin tests are those same invariants pointed at the thing that can now
create records without review. They assert that a half-translated shloka cannot
be published, that an id with a space or a slash in it is refused, that an
orphaned category id is fatal while a missing transliteration is not, and that
reverting an *added* record is never described as undoing an edit. The last
group runs the whole bundled corpus back through the editor's own validator and
fails on any error — so a rule tightened past what the real data satisfies
breaks the build rather than the next Firestore write.

---

## Roadmap

Phases 1–6 are complete. Later phases, in the order recommended:

- ~~**Phase 5** — Complete scripture library~~ **done.** The Bhagavad Gita is
  whole: eighteen chapters, 700 verses. Adding further Upanishads remains a
  matter of dropping JSON into `assets/data/scripture/`, adding a row to the
  index and a line to `pubspec.yaml` — no Dart involved.
- ~~**Phase 6** — Full cloud sync and cross-device profiles~~ **done**
- ~~**Phase 7** — Admin panel for content management~~ **done.** Shlokas,
  categories and festivals are editable from inside the app behind an `admin`
  custom claim. Scripture works stay bulk-authored.
- ~~**Phase 8** — Word-by-word meanings, pronunciation guides, kids section,
  widgets~~ **done.** The pronunciation breakdown is computed and therefore
  covers the whole corpus; the glosses and the children's selection are authored
  and cover twelve verses each, with every entry point checking first.

**The roadmap is finished.** What is left is content and the four items under
[Before you ship](#before-you-ship) — a keystore, real URLs, an Xcode target,
and proofreading. None of them is code this repository can write.

**On the Gita text:** the Sanskrit follows the Gita Press recension and was
transcribed for this app rather than imported from a machine-readable source.
It should be proofread against a printed copy before release — the tests
enforce structural integrity (contiguous numbering, index-versus-body counts,
id resolution) but cannot catch a wrong syllable.

---

## A note on the texts

Sanskrit is reproduced from traditional sources. The Hindi and Gujarati
meanings are plain-language explanations conveying the sense of each verse, not
literal word-by-word translations — different traditions read some verses
differently. Corrections are welcome and, once Firestore is connected, reach
every reader without an app update.

```
ॐ सर्वे भवन्तु सुखिनः
May all beings be happy
```
