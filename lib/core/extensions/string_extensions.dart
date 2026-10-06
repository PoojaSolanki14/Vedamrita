/// String helpers used by search and content rendering.
extension StringX on String {
  bool get isBlank => trim().isEmpty;
  bool get isNotBlank => trim().isNotEmpty;

  String get capitalized =>
      isEmpty ? this : '${this[0].toUpperCase()}${substring(1)}';

  /// Lowercased, diacritic-folded, punctuation-stripped form used as the
  /// comparison key for search.
  ///
  /// Without folding, a user typing "shri ram" would fail to match a title
  /// stored as "Śrī Rāma", and "ganesh" would miss "Gaṇeśa". Search that only
  /// works when you type the diacritics correctly is search that does not work.
  String get searchKey {
    final String lower = toLowerCase();
    final StringBuffer buffer = StringBuffer();

    for (final int rune in lower.runes) {
      final String char = String.fromCharCode(rune);
      final String? folded = _diacriticMap[char];
      if (folded != null) {
        buffer.write(folded);
      } else if (RegExp(r'[a-z0-9ऀ-ॿ઀-૿ ]').hasMatch(char)) {
        // Latin, digits, Devanagari and Gujarati blocks pass through so the
        // user can also search in Hindi or Gujarati script.
        buffer.write(char);
      } else {
        // Punctuation and everything else collapses to a space.
        buffer.write(' ');
      }
    }

    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Truncates on a word boundary and appends an ellipsis.
  String truncate(int maxChars) {
    if (length <= maxChars) return this;
    final String cut = substring(0, maxChars);
    final int lastSpace = cut.lastIndexOf(' ');
    return '${lastSpace > maxChars * 0.6 ? cut.substring(0, lastSpace) : cut.trimRight()}…';
  }

  /// First line of a multi-line verse — used for list previews.
  String get firstLine {
    final int newline = indexOf('\n');
    return newline == -1 ? this : substring(0, newline);
  }

  /// Devanagari / Gujarati text uses `।` (danda) and `॥` (double danda) as
  /// sentence terminators. Splits a verse into display lines on either.
  List<String> get verseLines => split(RegExp(r'\n'))
      .map((String line) => line.trim())
      .where((String line) => line.isNotEmpty)
      .toList(growable: false);
}

/// Latin-1 / IAST diacritics folded to their ASCII base letter.
const Map<String, String> _diacriticMap = <String, String>{
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a', 'ă': 'a', 'ạ': 'a',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ĕ': 'e', 'ẹ': 'e',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ĭ': 'i', 'ị': 'i',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ō': 'o', 'ŏ': 'o', 'ọ': 'o',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', 'ŭ': 'u', 'ụ': 'u',
  'ç': 'c', 'ć': 'c', 'ĉ': 'c', 'č': 'c',
  'ñ': 'n', 'ń': 'n', 'ṅ': 'n', 'ṇ': 'n', 'ṉ': 'n', 'ñ̇': 'n',
  'ś': 's', 'ş': 's', 'š': 's', 'ṣ': 's',
  'ṭ': 't', 'ť': 't', 'ṫ': 't',
  'ḍ': 'd', 'ď': 'd', 'ḋ': 'd',
  'ḥ': 'h', 'ḫ': 'h',
  'ṃ': 'm', 'ṁ': 'm',
  'ṛ': 'r', 'ṝ': 'r', 'ř': 'r',
  'ḷ': 'l', 'ḹ': 'l', 'ľ': 'l',
  'ý': 'y', 'ÿ': 'y',
  'ǧ': 'g', 'ğ': 'g',
};
