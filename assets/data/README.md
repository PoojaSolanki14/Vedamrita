# Content authoring guide

This folder is the app's scripture. It is plain JSON — you can add a shloka
without touching a line of Dart.

```
assets/data/
├── categories.json        The 13 Library categories
├── collections.json       Curated sets grouped by occasion
├── festivals.json         The festival calendar — see "Festival dates" below
├── daily_quotes.json      Short verses for the Home "Thought for today" card
├── content/
│   ├── bhagavad_gita.json
│   ├── shiva.json
│   └── …                  One file per category
└── scripture/             Complete texts — see "Adding a scripture chapter"
    ├── index.json         Works and chapter summaries
    ├── bhagavad_gita/
    │   └── 01.json        One file per chapter
    └── isha_upanishad/
        └── 01.json
```

> **`content/` and `scripture/` are two different datasets.** `content/` holds
> curated shlokas grouped by deity, parsed in full on first access. `scripture/`
> holds complete works read in order, and loads one chapter at a time. A verse
> of the Gita in `scripture/` is not the same record as the Gita shlokas in
> `content/bhagavad_gita.json`, and they do not share ids.

> **The one file with an expiry date is `festivals.json`.** Everything else here
> is true indefinitely. Festival dates are authored per year and currently run
> to **2027** — read [Festival dates](#festival-dates) before that becomes a
> problem.

---

## Adding a shloka

Append an object to the right file in `content/`:

```jsonc
{
  "id": "shiva_bilvashtakam",     // globally unique, snake_case, never reused
  "categoryId": "shiva",          // must match an id in categories.json
  "title": "Bilvashtakam",        // English/transliterated name
  "subtitle": "The Offering of the Bael Leaf",
  "order": 6,                     // position within its category
  "isDaily": false,               // eligible for "Today's Shloka"
  "isPopular": false,             // shown in Home → "Most Loved"
  "isFeatured": false,            // surfaced in search suggestions
  "tags": ["bilva", "shivratri"], // extra search terms, lowercase
  "audioUrl": null,               // Storage URL; omit or null if none yet
  "translations": {
    "sanskrit": "…",              // required — Devanagari, \n between lines
    "transliteration": "…",       // optional — IAST
    "hindiMeaning": "…",          // required
    "gujaratiMeaning": "…"        // required
  }
}
```

### Rules the tests enforce

`flutter test` fails the build if any of these are violated, so run it after
editing:

- `id` is unique across **every** file in `content/`.
- `categoryId` matches a real category.
- `title` and `translations.sanskrit` are non-empty.
- **Both** `hindiMeaning` and `gujaratiMeaning` are present. Three-script
  coverage is the app's core promise; a missing meaning renders as a silently
  absent section, which reads to the user as a bug rather than as missing data.
- Every category has at least one content item.
- Category `order` values are unique and ascending.

### After editing

Bump `seedVersion` in `lib/shared/repositories/seed_data_source.dart`:

```dart
static const int seedVersion = 2;   // was 1
```

The cache layer compares this against the value stored on device and clears the
content cache when it differs. Without the bump, existing installs keep serving
the old cached copy and never see your change.

If you add a **new category file**, also register it in `_contentFiles` in the
same file. That list is explicit on purpose — a half-added file then fails
loudly at review time instead of silently disappearing from the Library.

---

## Formatting conventions

**Line breaks.** Use `\n` inside `sanskrit` to break verse lines. The reader
preserves them exactly. A blank line (`\n\n`) separates verses within a longer
stotra.

**Dandas.** Keep the traditional `।` (single) and `॥` (double) terminators.

**Meanings.** Write plain, modern language — this is an explanation, not a
word-by-word gloss. Where a verse carries a point worth drawing out, end with a
`भाव:` / `ભાવાર્થ:` paragraph. That pattern is used throughout the existing
content and is what makes the app teach rather than merely display.

**Verse numbering.** For long works like the Hanuman Chalisa, number the
meaning paragraphs (`१.`, `२.`, …) so a reader can align them to the Sanskrit.

---

## Adding a category

1. Append to `categories.json` with a unique `id` and the next `order`.
2. Create `content/<id>.json` with at least one item.
3. Register the id in `_contentFiles` in `seed_data_source.dart`.
4. Add a two-stop gradient for it in `AppColors.deityGradients`
   (`lib/core/theme/app_colors.dart`). Without one it falls back to the generic
   saffron gradient and loses its visual identity in the Library grid.
5. Bump `seedVersion`.
6. `flutter test`.

---

## Adding a scripture chapter

A work is a complete text — the Gita, an Upanishad — read in order. Adding one
chapter takes three steps and no Dart.

### 1. Write the chapter body

`scripture/<workId>/<NN>.json`, zero-padded to two digits, as a JSON **array**
of verses in order:

```jsonc
{
  "id": "bhagavad_gita_1_47",       // MUST be <workId>_<chapter>_<verse>
  "categoryId": "bhagavad_gita",
  "title": "He Sat Down in the Chariot",
  "subtitle": "Chapter 1, Verse 47",
  "order": 47,
  "position": {
    "workId": "bhagavad_gita",
    "chapter": 1,
    "verse": "47",
    "speaker": "Sanjaya"            // optional; shown above the verse
  },
  "tags": ["arjuna", "bow", "grief"],
  "translations": { /* same four fields as a curated shloka */ }
}
```

**The id format is load-bearing, not a convention.** It is what lets any verse
id resolve straight to the one file that could contain it, with no
id-to-chapter map to bundle or keep in sync. Deep links and saved bookmarks are
built on it. A test enforces it.

### 2. Add the chapter to `scripture/index.json`

```jsonc
{
  "number": 1,
  "title": "Arjuna's Despair",
  "sanskritTitle": "अर्जुनविषादयोग",
  "subtitle": "The Yoga of Arjuna's Grief",
  "summary": "…",                   // a paragraph, shown on the work screen
  "verseCount": 47                  // MUST equal the array length
}
```

`verseCount` is authored rather than derived precisely so the browsing UI can
show it without loading the body. That is also what lets it become a lie, so a
test asserts the two agree.

### 3. Bundle the directory

Flutter's asset globbing is one level deep, so **every work directory must be
listed by hand** in `pubspec.yaml`:

```yaml
    - assets/data/scripture/
    - assets/data/scripture/bhagavad_gita/
```

Forgetting this is invisible in debug, where the bundle is served off disk. It
shows up only as an empty scripture library in a release build. A test asserts
the list covers every work in the index, and that nothing is bundled that the
index does not use.

### Adding a whole work

Append to the top-level array in `index.json` with a unique `id`, the next
`order`, a `description`, and a `source` — the test requires a source line,
because a scripture app that will not say where its text came from is asking
for trust it has not earned.

Set `chapterNoun` when a division is not called a chapter: an Upanishad may
have a *khanda*, a *valli* or a *mundaka*, and calling those "Chapter 1" is a
small but real act of flattening.

If the text is not fully authored yet, set `isComplete: false` **and** declare
`authoredChapterCount` / `authoredVerseCount` — the real length of the finished
work, not what you have written. Those are the denominator of "1 of 18". Without
them a partial work reports itself as whole, which is the one way this feature
can be wrong that a reader has no way to catch. A test fails on a work flagged
incomplete that does not declare its length.

### On recensions

Verse numbering is a correctness question here, not a matter of taste, because
the numbers are the ids.

Gita chapter 1 has 47 numbered verses but 46 full shlokas — 1.37 is a
single-line half-verse in the Gita Press text. Collapsing it into its
neighbour, which reads naturally as one sentence, shifts every later verse one
below its printed number: `bhagavad_gita_1_47` then resolves to nothing, and
every other id in the chapter points at the wrong verse while looking entirely
correct. This corpus shipped that bug once.

So: **follow one printed edition, and follow its verse divisions even where they
look untidy.** State which one in the work's `source`. The tests catch a gap in
the numbering and a count that disagrees with the index; they cannot catch a
chapter that is internally consistent and numbered off a different edition than
its `source` claims.

A verse **0** is allowed and is the convention for a shanti mantra bundled with
an Upanishad — it keeps the mantra readable, favouritable and linkable without
displacing the numbering the reader knows.

### After editing

`seedVersion` does **not** apply here. Scripture is read straight from the
bundle on demand and is not cached through `SeedDataSource`, so there is nothing
to invalidate — a new chapter is live as soon as it ships. Run `flutter test`.

---

## Festival dates

`festivals.json` is the only file here that goes out of date on its own, and
it is the one to be most careful with. A wrong festival date is invisible: it
looks exactly like a right one until someone misses the day.

### Why there is a table and not a formula

Almost every festival here falls on a *tithi* in a lunisolar calendar.
Mahashivratri is Phalguna Krishna Chaturdashi, which lands somewhere between
mid-February and early March depending on the year. Computing that honestly
needs true lunar longitudes, sunrise at the observer's latitude, and a regional
convention for which day owns a tithi spanning two sunrises. Approximating it
produces dates that are wrong by a day — occasionally, unpredictably.

So dates are authored, one row per year:

```jsonc
{
  "id": "navratri",
  "lunarRule": "Ashwin · Shukla Pratipada to Navami",  // what stays true
  "durationDays": 9,                                    // inclusive of the start
  "dates": {
    "2026": "2026-10-11",    // the START date; the app derives the end
    "2027": "2027-09-30"
  }
}
```

### Extending the table

Once a year, take a panchang and add the next year to **every** festival:

1. Add one `"YYYY": "YYYY-MM-DD"` row per festival. All of them, not some —
   a test asserts every festival covers the same span, because a hub that
   splits into "dated" and "undated" halfway through the list is confusing.
2. Use the **start** date for multi-day festivals: Dhanteras for Diwali, the
   first Navratra, Ganesh Sthapana.
3. Bump `seedVersion`.
4. `flutter test`.

### Extending it without an app release

Since Phase 7 a festival can also be edited from **Settings → Content admin →
Festivals**, which writes to the `festivals` Firestore collection. A document
there replaces its bundled counterpart entirely and reaches existing installs
on their next refresh — no store submission, no user having to update.

That is for *reaching people already running the app*. It is not a substitute
for the steps above: a fresh install has only what is bundled, so a year that
lives solely in Firestore leaves a first launch in airplane mode with no
countdown. Author the year here, ship it, and use the panel for what it is good
at — getting the same table to everyone who already has yesterday's build.

The panel runs the same checks described below as you type, and shows the
year-on-year drift beside every row so a transposed digit reads as `−89 d` in a
column of `−11 d`.

### What the tests catch, and what they cannot

`flutter test` will fail on: a gap year, a festival covering different years
from the others, a date filed under the wrong year, a duration outside 1–16
days, and a year-on-year shift outside ±32 days. That last one is the useful
one — a lunisolar festival moves about **11 days earlier** each year, or about
**19 days later** when an adhika masa is inserted, so anything outside that band
is a typo rather than a calendar.

What no test can catch is a date that is plausible and still wrong. **Check
each new year against a published panchang before shipping it.**

### When the table runs out

Nothing breaks. A festival with no date for the year still appears with its
description, observances and verses; the countdown is replaced by its
`lunarRule` and a line pointing the reader at their own panchang. That is a
supported state, not a degraded one — see `FestivalModel.nextOccurrence`
returning null.

### On regional variation

Dates in this file follow the North Indian (Purnimanta) reckoning. Janmashtami
and Diwali routinely fall on different days in different parts of India in the
same year, and the app says so wherever it shows a date. Do not remove that
note to make the calendar look more authoritative than it is.

### Adding a festival

Append to `festivals.json` with a unique `id`, the next `order` (roughly
chronological through the festival year), a `lunarRule`, dates for every year
already covered, at least one observance, and `contentIds` pointing at real
shlokas. A `gradient` is optional — without one it falls back to the gradient
of its `categoryId`, which is usually the right answer anyway.

---

## Moving this into Firestore

The JSON here matches the Firestore schema exactly, so seeding is a straight
import into the `categories` and `content` collections using each object's `id`
as the document id.

Once a document exists in Firestore it **overrides** the bundled copy of the
same id. That is the intended correction path: a typo in a shipped verse can be
fixed server-side and reaches every reader without an app update.
