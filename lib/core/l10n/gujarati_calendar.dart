/// The Gujarati calendar's vocabulary — month, tithi, paksha, vaar, nakshatra
/// and ritu names, plus Gujarati numerals.
///
/// ## Why this is a lookup table and not a translation
///
/// The panchang API answers in Sanskrit-derived English: `Bhadrapada`,
/// `Shukla`, `Chaturdashi`. Gujarat does not use those words. The same day is
/// `ભાદરવો સુદ ચૌદશ` — a different month name (Bhadarvo, not Bhadrapada), a
/// different paksha word (Sud, not Shukla), and a tithi name from an entirely
/// separate series (Chaudas, not Chaturdashi). Someone who keeps a Gujarati
/// calendar does not recognise the Sanskrit forms, so passing the API's strings
/// through would defeat the point of the screen.
///
/// ## Why most lookups are by number, not by name
///
/// Tithis, nakshatras and ritus are resolved from the API's integer index
/// rather than by matching its name string. String matching would silently
/// degrade the day a provider spelled `Mrigashira` instead of `Mrigashirsha` —
/// and the failure would be a blank label on one day of the month, which is
/// exactly the kind of bug nobody reports. Months are the exception: the API
/// has no month index, so [gujaratiMonth] normalises aggressively and accepts
/// every spelling variant seen in the wild.
library;

/// Gujarati digits, indexed by their Latin value. U+0AE6–U+0AEF.
const List<String> _gujaratiDigits = <String>[
  '૦', '૧', '૨', '૩', '૪', '૫', '૬', '૭', '૮', '૯', //
];

/// `2082` → `૨૦૮૨`, `11` → `૧૧`.
///
/// Digit-by-digit rather than a locale-aware `NumberFormat`: the calendar
/// grid's Gregorian dates stay in Latin numerals while the tithi beneath them
/// is Gujarati, and a locale would convert both or neither.
String gujaratiNumerals(int value) {
  if (value < 0) return '-${gujaratiNumerals(-value)}';
  return value
      .toString()
      .split('')
      .map((String c) {
        final int? digit = int.tryParse(c);
        return digit == null ? c : _gujaratiDigits[digit];
      })
      .join();
}

/// A name in both scripts.
///
/// Every label on the calendar carries both, because the audience splits: many
/// Gujaratis who keep the calendar by heart do not read the script fluently,
/// and many who read the script want it unglossed. Showing one and hiding the
/// other would pick a side.
class GujaratiName {
  const GujaratiName(this.gujarati, this.latin);

  /// Gujarati script, e.g. `ભાદરવો`.
  final String gujarati;

  /// Romanised, e.g. `Bhadarvo`. Deliberately the *Gujarati* romanisation
  /// (Bhadarvo, Aatham) rather than the Sanskrit one (Bhadrapada, Ashtami).
  final String latin;

  @override
  String toString() => '$gujarati ($latin)';
}

// ---------------------------------------------------------------------------
// Months
// ---------------------------------------------------------------------------

/// The twelve Amanta months, in Gujarati calendar order — Kartak first.
///
/// Kartak leads because the Gujarati year does: Bestu Varas, the day after
/// Diwali, is Kartak Sud 1. This ordering is what makes "how far into the year
/// is this month" answerable, which the year-progress readout needs.
const List<GujaratiName> gujaratiMonthsInYearOrder = <GujaratiName>[
  GujaratiName('કારતક', 'Kartak'),
  GujaratiName('માગશર', 'Magshar'),
  GujaratiName('પોષ', 'Posh'),
  GujaratiName('મહા', 'Maha'),
  GujaratiName('ફાગણ', 'Fagan'),
  GujaratiName('ચૈત્ર', 'Chaitra'),
  GujaratiName('વૈશાખ', 'Vaishakh'),
  GujaratiName('જેઠ', 'Jeth'),
  GujaratiName('અષાઢ', 'Ashadh'),
  GujaratiName('શ્રાવણ', 'Shravan'),
  GujaratiName('ભાદરવો', 'Bhadarvo'),
  GujaratiName('આસો', 'Aso'),
];

/// Normalised Sanskrit month name → Gujarati name.
///
/// Keys are the output of [_normalise], so every spelling variant of a month
/// collapses onto one entry. The variants are not hypothetical — `Ashwina`,
/// `Ashvina` and `Ashwin` all appear across panchang sources, as do
/// `Margashirsha`, `Margashira` and the wholly different `Agrahayana` for the
/// same month.
const Map<String, GujaratiName> _monthsByNormalisedName = <String, GujaratiName>{
  'chaitra': GujaratiName('ચૈત્ર', 'Chaitra'),
  'chaithra': GujaratiName('ચૈત્ર', 'Chaitra'),
  'vaishakha': GujaratiName('વૈશાખ', 'Vaishakh'),
  'vaishakh': GujaratiName('વૈશાખ', 'Vaishakh'),
  'vaisakha': GujaratiName('વૈશાખ', 'Vaishakh'),
  'baisakha': GujaratiName('વૈશાખ', 'Vaishakh'),
  'jyeshtha': GujaratiName('જેઠ', 'Jeth'),
  'jyestha': GujaratiName('જેઠ', 'Jeth'),
  'jyaistha': GujaratiName('જેઠ', 'Jeth'),
  'jeth': GujaratiName('જેઠ', 'Jeth'),
  'ashadha': GujaratiName('અષાઢ', 'Ashadh'),
  'ashada': GujaratiName('અષાઢ', 'Ashadh'),
  'asadha': GujaratiName('અષાઢ', 'Ashadh'),
  'ashadh': GujaratiName('અષાઢ', 'Ashadh'),
  'shravana': GujaratiName('શ્રાવણ', 'Shravan'),
  'shravan': GujaratiName('શ્રાવણ', 'Shravan'),
  'sravana': GujaratiName('શ્રાવણ', 'Shravan'),
  'bhadrapada': GujaratiName('ભાદરવો', 'Bhadarvo'),
  'bhadrapad': GujaratiName('ભાદરવો', 'Bhadarvo'),
  'bhadra': GujaratiName('ભાદરવો', 'Bhadarvo'),
  'bhadon': GujaratiName('ભાદરવો', 'Bhadarvo'),
  'ashwina': GujaratiName('આસો', 'Aso'),
  'ashvina': GujaratiName('આસો', 'Aso'),
  'ashwin': GujaratiName('આસો', 'Aso'),
  'ashvin': GujaratiName('આસો', 'Aso'),
  'asvina': GujaratiName('આસો', 'Aso'),
  'kartika': GujaratiName('કારતક', 'Kartak'),
  'karthika': GujaratiName('કારતક', 'Kartak'),
  'kartik': GujaratiName('કારતક', 'Kartak'),
  'margashirsha': GujaratiName('માગશર', 'Magshar'),
  'margashira': GujaratiName('માગશર', 'Magshar'),
  'margasirsa': GujaratiName('માગશર', 'Magshar'),
  'margashirsh': GujaratiName('માગશર', 'Magshar'),
  'agrahayana': GujaratiName('માગશર', 'Magshar'),
  'pausha': GujaratiName('પોષ', 'Posh'),
  'pausa': GujaratiName('પોષ', 'Posh'),
  'paush': GujaratiName('પોષ', 'Posh'),
  'posh': GujaratiName('પોષ', 'Posh'),
  'magha': GujaratiName('મહા', 'Maha'),
  'magh': GujaratiName('મહા', 'Maha'),
  'maagha': GujaratiName('મહા', 'Maha'),
  'phalguna': GujaratiName('ફાગણ', 'Fagan'),
  'phalgun': GujaratiName('ફાગણ', 'Fagan'),
  'falguna': GujaratiName('ફાગણ', 'Fagan'),
  'phaguna': GujaratiName('ફાગણ', 'Fagan'),
};

/// Lowercases and strips everything that is not a letter.
///
/// Leading `Adhika ` / `Adhik ` is removed too, so a leap month resolves to its
/// base month here and the adhika-ness is carried separately by the model —
/// which is what lets the UI say "અધિક શ્રાવણ" rather than losing either half.
String _normalise(String raw) {
  final String letters = raw.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  for (final String prefix in const <String>['adhika', 'adhik', 'nija', 'nij']) {
    if (letters.startsWith(prefix) && letters.length > prefix.length) {
      return letters.substring(prefix.length);
    }
  }
  return letters;
}

/// The Gujarati name for a Sanskrit Amanta month, or null when unrecognised.
///
/// Null is a real answer the caller must handle. It means a provider returned a
/// month spelling this table has never seen, and the honest response is to show
/// the API's own string rather than a wrong Gujarati month — a Gujarati reader
/// seeing the wrong month name would have no way to tell it was wrong.
GujaratiName? gujaratiMonth(String sanskritName) =>
    _monthsByNormalisedName[_normalise(sanskritName)];

/// True when [sanskritName] carries an `Adhika` / `Nija` qualifier.
bool isAdhikaMonthName(String sanskritName) {
  final String letters = sanskritName.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  return letters.startsWith('adhika') || letters.startsWith('adhik');
}

// ---------------------------------------------------------------------------
// Paksha
// ---------------------------------------------------------------------------

/// The bright fortnight — શુક્લ પક્ષ, universally called *Sud* in Gujarati.
const GujaratiName pakshaSud = GujaratiName('સુદ', 'Sud');

/// The dark fortnight — કૃષ્ણ પક્ષ, *Vad*.
const GujaratiName pakshaVad = GujaratiName('વદ', 'Vad');

// ---------------------------------------------------------------------------
// Tithis
// ---------------------------------------------------------------------------

/// Tithis 1–14, shared by both fortnights.
///
/// The fifteenth is deliberately absent: it is Poonam in the bright fortnight
/// and Amas in the dark one, and there is no single name for it. See
/// [gujaratiTithi], which is the only correct way to ask.
const List<GujaratiName> _tithis1to14 = <GujaratiName>[
  GujaratiName('પડવો', 'Padvo'),
  GujaratiName('બીજ', 'Bij'),
  GujaratiName('ત્રીજ', 'Trij'),
  GujaratiName('ચોથ', 'Choth'),
  GujaratiName('પાંચમ', 'Pancham'),
  GujaratiName('છઠ', 'Chhath'),
  GujaratiName('સાતમ', 'Satam'),
  GujaratiName('આઠમ', 'Aatham'),
  GujaratiName('નોમ', 'Nom'),
  GujaratiName('દશમ', 'Dasham'),
  GujaratiName('અગિયારસ', 'Agiyaras'),
  GujaratiName('બારસ', 'Baras'),
  GujaratiName('તેરસ', 'Teras'),
  GujaratiName('ચૌદશ', 'Chaudas'),
];

/// Full moon — the fifteenth of the bright fortnight.
const GujaratiName tithiPoonam = GujaratiName('પૂનમ', 'Poonam');

/// New moon — the fifteenth of the dark fortnight, and the last day of the
/// Amanta month.
const GujaratiName tithiAmas = GujaratiName('અમાસ', 'Amas');

/// The Gujarati name for a tithi.
///
/// [indexInPaksha] is 1–15 *within the fortnight*, which is not what every
/// panchang source gives — several number 1–30 across the whole lunar month, so
/// Krishna Pratipada arrives as 16 and Amavasya as 30. Converting before
/// calling here is the caller's job; [PanchangDay] does it.
///
/// Returns null for an out-of-range index rather than clamping, because a
/// clamped tithi is a wrong tithi presented as a right one.
GujaratiName? gujaratiTithi(int indexInPaksha, {required bool isSud}) {
  if (indexInPaksha >= 1 && indexInPaksha <= 14) {
    return _tithis1to14[indexInPaksha - 1];
  }
  if (indexInPaksha == 15) return isSud ? tithiPoonam : tithiAmas;
  return null;
}

// ---------------------------------------------------------------------------
// Weekdays
// ---------------------------------------------------------------------------

/// Weekday names indexed by [DateTime.weekday] — so index 0 is unused and
/// Monday is 1, matching Dart rather than the Gujarati week, which starts on
/// Sunday. The grid handles the week's start order itself.
const List<GujaratiName> _vaarByDartWeekday = <GujaratiName>[
  GujaratiName('', ''), // unused — DateTime.weekday is 1-based
  GujaratiName('સોમ', 'Som'),
  GujaratiName('મંગળ', 'Mangal'),
  GujaratiName('બુધ', 'Budh'),
  GujaratiName('ગુરુ', 'Guru'),
  GujaratiName('શુક્ર', 'Shukra'),
  GujaratiName('શનિ', 'Shani'),
  GujaratiName('રવિ', 'Ravi'),
];

/// The weekday name for a date. `DateTime.sunday` is 7 in Dart.
GujaratiName gujaratiVaar(DateTime date) => _vaarByDartWeekday[date.weekday];

/// The seven weekday headers for a grid whose weeks start on Sunday, which is
/// how every printed Gujarati panchang lays them out.
const List<GujaratiName> gujaratiWeekHeaders = <GujaratiName>[
  GujaratiName('રવિ', 'Su'),
  GujaratiName('સોમ', 'Mo'),
  GujaratiName('મંગળ', 'Tu'),
  GujaratiName('બુધ', 'We'),
  GujaratiName('ગુરુ', 'Th'),
  GujaratiName('શુક્ર', 'Fr'),
  GujaratiName('શનિ', 'Sa'),
];

// ---------------------------------------------------------------------------
// Nakshatras
// ---------------------------------------------------------------------------

/// The 27 nakshatras, indexed 1–27 by the panchang's own numbering.
const List<GujaratiName> _nakshatras = <GujaratiName>[
  GujaratiName('અશ્વિની', 'Ashwini'),
  GujaratiName('ભરણી', 'Bharani'),
  GujaratiName('કૃત્તિકા', 'Krittika'),
  GujaratiName('રોહિણી', 'Rohini'),
  GujaratiName('મૃગશીર્ષ', 'Mrigashirsha'),
  GujaratiName('આર્દ્રા', 'Ardra'),
  GujaratiName('પુનર્વસુ', 'Punarvasu'),
  GujaratiName('પુષ્ય', 'Pushya'),
  GujaratiName('આશ્લેષા', 'Ashlesha'),
  GujaratiName('મઘા', 'Magha'),
  GujaratiName('પૂર્વા ફાલ્ગુની', 'Purva Phalguni'),
  GujaratiName('ઉત્તરા ફાલ્ગુની', 'Uttara Phalguni'),
  GujaratiName('હસ્ત', 'Hasta'),
  GujaratiName('ચિત્રા', 'Chitra'),
  GujaratiName('સ્વાતિ', 'Swati'),
  GujaratiName('વિશાખા', 'Vishakha'),
  GujaratiName('અનુરાધા', 'Anuradha'),
  GujaratiName('જ્યેષ્ઠા', 'Jyeshtha'),
  GujaratiName('મૂળ', 'Mool'),
  GujaratiName('પૂર્વાષાઢા', 'Purva Ashadha'),
  GujaratiName('ઉત્તરાષાઢા', 'Uttara Ashadha'),
  GujaratiName('શ્રવણ', 'Shravan'),
  GujaratiName('ધનિષ્ઠા', 'Dhanishtha'),
  GujaratiName('શતભિષા', 'Shatabhisha'),
  GujaratiName('પૂર્વા ભાદ્રપદા', 'Purva Bhadrapada'),
  GujaratiName('ઉત્તરા ભાદ્રપદા', 'Uttara Bhadrapada'),
  GujaratiName('રેવતી', 'Revati'),
];

/// The nakshatra for a 1–27 index, or null when out of range.
GujaratiName? gujaratiNakshatra(int number) =>
    number >= 1 && number <= 27 ? _nakshatras[number - 1] : null;

// ---------------------------------------------------------------------------
// Ritu — the six seasons
// ---------------------------------------------------------------------------

const Map<String, GujaratiName> _ritusByNormalisedName = <String, GujaratiName>{
  'vasanta': GujaratiName('વસંત', 'Vasant'),
  'vasant': GujaratiName('વસંત', 'Vasant'),
  'grishma': GujaratiName('ગ્રીષ્મ', 'Grishma'),
  'greeshma': GujaratiName('ગ્રીષ્મ', 'Grishma'),
  'varsha': GujaratiName('વર્ષા', 'Varsha'),
  'sharad': GujaratiName('શરદ', 'Sharad'),
  'sarad': GujaratiName('શરદ', 'Sharad'),
  'hemanta': GujaratiName('હેમંત', 'Hemant'),
  'hemant': GujaratiName('હેમંત', 'Hemant'),
  'shishira': GujaratiName('શિશિર', 'Shishir'),
  'shishir': GujaratiName('શિશિર', 'Shishir'),
  'sisira': GujaratiName('શિશિર', 'Shishir'),
};

GujaratiName? gujaratiRitu(String sanskritName) =>
    _ritusByNormalisedName[_normalise(sanskritName)];
