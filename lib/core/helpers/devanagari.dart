/// Devanagari script mechanics: splitting a verse into written units, and
/// romanising each one.
///
/// This is computed rather than authored, and that is the whole reason the
/// pronunciation feature could ship at all. Hand-authoring a syllable
/// breakdown for sixty shlokas plus seven hundred Gita verses is a project;
/// deriving it from the Devanagari is a hundred lines and covers every verse
/// the app will ever hold, including ones added through the admin panel after
/// this code is written.
///
/// ## Aksharas, not syllables
///
/// The unit here is the **akshara** — one written cluster: a consonant with
/// whatever conjuncts, vowel sign and nasal marks attach to it. That is what a
/// reader's eye actually lands on, and it is the right chunk for someone
/// learning to read the script.
///
/// It is *not* a phonetic syllable, and the two genuinely differ. `तत्सवितुर्`
/// splits into `त · त्स · वि · तुर्` — four written units — but it is spoken
/// *tat-sa-vi-tur*, four syllables divided in a different place, because the
/// `त्` closing "tat" is written joined to the `स` opening "sa". So this must
/// never be presented as a metrical count: the Gayatri is famously 24 syllables
/// in Gayatri chandas, and counting its aksharas does not give 24. The UI says
/// "written units", and [aksharaCount] is documented as what it is.
library;

/// One piece of a scanned string: either a written unit, or the text between.
class DevanagariToken {
  const DevanagariToken(this.text, {required this.isAkshara});

  final String text;

  /// False for spaces, dandas, Latin and punctuation, which are carried through
  /// untouched rather than dropped — dropping them is how a transliterator
  /// silently runs four words into one.
  final bool isAkshara;
}

/// Scans [text] into aksharas and the separators between them, losing nothing.
///
/// Every other function here is built on this, so there is exactly one
/// implementation of the segmentation rules to get wrong.
List<DevanagariToken> scan(String text) {
  final List<DevanagariToken> out = <DevanagariToken>[];
  final List<int> code = text.runes.toList(growable: false);
  int i = 0;
  int literalStart = -1;

  void flushLiteral(int end) {
    if (literalStart < 0) return;
    out.add(
      DevanagariToken(
        String.fromCharCodes(code.sublist(literalStart, end)),
        isAkshara: false,
      ),
    );
    literalStart = -1;
  }

  while (i < code.length) {
    final int c = code[i];

    // ॐ is a single indivisible sign, not a consonant that could take a matra.
    // Avagraha marks an elided vowel and is written as its own glyph, so it is
    // its own unit — attaching it either way would misrepresent which word lost
    // the vowel.
    if (c == _om || c == _avagraha) {
      flushLiteral(i);
      out.add(DevanagariToken(String.fromCharCode(c), isAkshara: true));
      i++;
      continue;
    }

    if (!_isConsonant(c) && !_isIndependentVowel(c)) {
      if (literalStart < 0) literalStart = i;
      i++;
      continue;
    }

    flushLiteral(i);
    final int start = i;
    i++;

    if (_isConsonant(c)) {
      while (i < code.length && code[i] == _nukta) {
        i++;
      }

      // Conjunct chain: a virama binds this consonant to the next. A virama
      // with no consonant after it is a halanta — it belongs to this akshara
      // and ends it.
      while (i < code.length && code[i] == _virama) {
        if (i + 1 < code.length && _isConsonant(code[i + 1])) {
          i += 2;
          while (i < code.length && code[i] == _nukta) {
            i++;
          }
        } else {
          i++;
          break;
        }
      }
    }

    while (i < code.length && _isVowelSign(code[i])) {
      i++;
    }
    while (i < code.length && (_isModifier(code[i]) || _isAccent(code[i]))) {
      i++;
    }

    out.add(
      DevanagariToken(String.fromCharCodes(code.sublist(start, i)), isAkshara: true),
    );
  }

  flushLiteral(code.length);
  return out;
}

/// The written units of [text], with spaces and punctuation dropped.
List<String> splitAksharas(String text) => <String>[
      for (final DevanagariToken token in scan(text))
        if (token.isAkshara) token.text,
    ];

/// How many written units a verse has.
///
/// Deliberately named for what it counts. This is **not** a metrical syllable
/// count and must not be labelled one — see the note at the top of this file.
int aksharaCount(String text) => splitAksharas(text).length;

/// Splits on line breaks and dandas, keeping the verse's own phrasing.
///
/// A danda ends a line whether or not the author also broke it, because a
/// pronunciation aid that runs two padas together loses the pause a reciter
/// actually takes.
List<String> splitLines(String text) => text
    .split(RegExp(r'[\n।॥]'))
    .map((String line) => line.trim())
    .where((String line) => line.isNotEmpty)
    .toList(growable: false);

/// Romanises one akshara, or any short run of Devanagari.
///
/// ## On which romanisation
///
/// Strict IAST writes च as `c`, श as `ś` and ष as `ṣ`. This returns `ch`, `śh`
/// and `ṣh` instead, which is the convention the bundled transliterations
/// already use throughout — `kadāchana`, `paśhyantu`, `viṣhṇuṁ`.
///
/// That is a deliberate choice of consistency over conformity. The verse
/// transliteration and the per-akshara guide sit inches apart on the same
/// screen, and a reader who sees `prachodayāt` above and `pra-co-da-yāt` below
/// learns only that the app disagrees with itself. It is also the friendlier
/// answer for the audience: `c` is read as *k* or *s* by everyone who has not
/// been taught otherwise, and the entire point of the guide is to stop someone
/// guessing.
/// Spaces and punctuation are preserved, so a whole line romanises into
/// readable words rather than one unbroken run of letters.
String toIast(String devanagari) {
  final StringBuffer out = StringBuffer();

  for (final DevanagariToken token in scan(devanagari)) {
    out.write(
      token.isAkshara
          ? _aksharaToIast(token.text)
          // Dandas become the pipe the bundled transliterations already use, so
          // a computed line and an authored one punctuate the same way.
          : token.text.replaceAll('॥', '||').replaceAll('।', '|'),
    );
  }
  return out.toString();
}

String _aksharaToIast(String akshara) {
  final List<int> code = akshara.runes.toList(growable: false);
  if (code.isEmpty) return '';

  if (code.first == _om) return 'oṁ';
  if (code.first == _avagraha) return "'";

  final StringBuffer out = StringBuffer();

  // Independent vowel: it carries its own sound and takes no consonant base.
  if (_isIndependentVowel(code.first)) {
    out.write(_independentVowels[code.first] ?? '');
    for (int i = 1; i < code.length; i++) {
      out.write(_modifiers[code[i]] ?? '');
    }
    return out.toString();
  }

  final List<int> consonants = <int>[];
  String vowel = 'a'; // The inherent vowel, unless something displaces it.
  bool halanta = false;
  final StringBuffer trailing = StringBuffer();

  for (int i = 0; i < code.length; i++) {
    final int c = code[i];

    if (_isConsonant(c)) {
      consonants.add(c);
    } else if (c == _virama) {
      // A virama at the very end kills the inherent vowel; one in the middle
      // just joins two consonants and changes nothing about the vowel.
      if (i == code.length - 1) halanta = true;
    } else if (_isVowelSign(c)) {
      vowel = _vowelSigns[c] ?? '';
    } else if (_isModifier(c)) {
      trailing.write(_modifiers[c] ?? '');
    }
    // Nukta is folded into the consonant lookup; accents carry no segment.
  }

  if (consonants.isEmpty) return trailing.toString();

  for (int i = 0; i < consonants.length; i++) {
    out.write(_consonants[consonants[i]] ?? '');
    // Only the last consonant in a conjunct carries the vowel; the ones before
    // it are bare, which is exactly what the conjunct is for.
    if (i == consonants.length - 1 && !halanta) out.write(vowel);
  }

  out.write(trailing);
  return out.toString();
}

// ---------------------------------------------------------------------------
// Character classes
// ---------------------------------------------------------------------------

const int _om = 0x0950;
const int _avagraha = 0x093D;
const int _virama = 0x094D;
const int _nukta = 0x093C;

bool _isConsonant(int c) =>
    (c >= 0x0915 && c <= 0x0939) || // क–ह
    (c >= 0x0958 && c <= 0x095F) || // precomposed nukta forms
    (c >= 0x0978 && c <= 0x097F); // extended consonants

bool _isIndependentVowel(int c) =>
    (c >= 0x0904 && c <= 0x0914) || c == 0x0960 || c == 0x0961;

bool _isVowelSign(int c) =>
    (c >= 0x093A && c <= 0x093B) ||
    (c >= 0x093E && c <= 0x094C) ||
    (c >= 0x094E && c <= 0x094F) ||
    (c >= 0x0955 && c <= 0x0957) ||
    (c >= 0x0962 && c <= 0x0963);

/// Anusvara, visarga, candrabindu.
bool _isModifier(int c) => c >= 0x0900 && c <= 0x0903;

/// Vedic pitch accents. Carried through the split so they stay attached to
/// their akshara, but they contribute no roman letter.
bool _isAccent(int c) => c >= 0x0951 && c <= 0x0954;

/// True when [text] contains any Devanagari letter at all.
///
/// Guards the pronunciation UI: a content item whose "Sanskrit" is empty or
/// somehow Latin has nothing to break down, and offering the section anyway
/// would be a button that opens onto nothing.
bool hasDevanagari(String text) => text.runes.any(
      (int c) => _isConsonant(c) || _isIndependentVowel(c) || c == _om,
    );

const Map<int, String> _consonants = <int, String>{
  0x0915: 'k', 0x0916: 'kh', 0x0917: 'g', 0x0918: 'gh', 0x0919: 'ṅ',
  0x091A: 'ch', 0x091B: 'chh', 0x091C: 'j', 0x091D: 'jh', 0x091E: 'ñ',
  0x091F: 'ṭ', 0x0920: 'ṭh', 0x0921: 'ḍ', 0x0922: 'ḍh', 0x0923: 'ṇ',
  0x0924: 't', 0x0925: 'th', 0x0926: 'd', 0x0927: 'dh', 0x0928: 'n',
  0x0929: 'ṉ',
  0x092A: 'p', 0x092B: 'ph', 0x092C: 'b', 0x092D: 'bh', 0x092E: 'm',
  0x092F: 'y', 0x0930: 'r', 0x0931: 'ṟ', 0x0932: 'l', 0x0933: 'ḷ',
  0x0934: 'ḻ', 0x0935: 'v',
  0x0936: 'śh', 0x0937: 'ṣh', 0x0938: 's', 0x0939: 'h',
  // Nukta forms, used in Hindi loanwords rather than Sanskrit, but present in
  // some devotional texts.
  0x0958: 'q', 0x0959: 'kh', 0x095A: 'g', 0x095B: 'z', 0x095C: 'ṛ',
  0x095D: 'ṛh', 0x095E: 'f', 0x095F: 'y',
};

const Map<int, String> _independentVowels = <int, String>{
  0x0904: 'a', 0x0905: 'a', 0x0906: 'ā', 0x0907: 'i', 0x0908: 'ī',
  0x0909: 'u', 0x090A: 'ū', 0x090B: 'ṛi', 0x090C: 'ḷi',
  0x090D: 'e', 0x090E: 'e', 0x090F: 'e', 0x0910: 'ai',
  0x0911: 'o', 0x0912: 'o', 0x0913: 'o', 0x0914: 'au',
  0x0960: 'ṝi', 0x0961: 'ḹi',
};

const Map<int, String> _vowelSigns = <int, String>{
  0x093A: 'oe', 0x093B: 'ooe',
  0x093E: 'ā', 0x093F: 'i', 0x0940: 'ī', 0x0941: 'u', 0x0942: 'ū',
  0x0943: 'ṛi', 0x0944: 'ṝi',
  0x0945: 'e', 0x0946: 'e', 0x0947: 'e', 0x0948: 'ai',
  0x0949: 'o', 0x094A: 'o', 0x094B: 'o', 0x094C: 'au',
  0x094E: 'e', 0x094F: 'aw',
  0x0955: 'e', 0x0956: 'ue', 0x0957: 'uue',
  0x0962: 'ḷi', 0x0963: 'ḹi',
};

const Map<int, String> _modifiers = <int, String>{
  0x0900: 'm̐', 0x0901: 'm̐', 0x0902: 'ṁ', 0x0903: 'ḥ',
};
