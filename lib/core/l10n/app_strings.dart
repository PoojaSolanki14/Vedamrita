import '../constants/app_constants.dart';

/// Every string the interface shows, in each language it shows them in.
///
/// ## Why an abstract class rather than a map or a .arb file
///
/// A `Map<String, String>` lets a missing key compile and fail at runtime as a
/// blank label or a leaked key name — in a language the person reading it
/// cannot check against anything. An abstract class with getters makes the
/// compiler refuse a translation that has forgotten one. Adding a string here
/// is deliberately a three-file edit.
///
/// `intl`/`.arb` would give the same guarantee plus plurals and gender, at the
/// cost of a codegen step this project has so far avoided entirely — no
/// `build_runner`, `flutter run` and nothing else. That trade held for Hive
/// adapters and it holds here; if the string count doubles again, revisit it.
///
/// ## Why the interface follows the meaning setting
///
/// The app already asks which meaning a reader wants — Hindi or Gujarati — and
/// syncs that choice to their account. Someone who chose Gujarati meanings has
/// already told us what they read. Asking a second time, in a second setting,
/// would be asking them to answer the same question twice and then keeping two
/// answers in step.
///
/// ## Why English is still here
///
/// Not as an option in Settings — the audience for this app reads Devanagari or
/// Gujarati — but as the fallback any new string starts as, and as the language
/// the developer debugs in. It also means a half-finished translation degrades
/// to readable English rather than to nothing.
abstract class Strings {
  const Strings();

  factory Strings.of(UiLanguage language) => switch (language) {
        UiLanguage.gujarati => const GujaratiStrings(),
        UiLanguage.hindi => const HindiStrings(),
        UiLanguage.english => const EnglishStrings(),
      };

  // --- Bottom navigation -------------------------------------------------
  String get navHome;
  String get navLibrary;
  String get navWatch;
  String get navFavorites;
  String get navSettings;

  // --- Home --------------------------------------------------------------
  String get todaysShloka;
  String get comingUp;
  String get comingUpSubtitle;
  String get calendar;
  String get continueReading;
  String get surpriseMe;
  String get search;
  String get thoughtForToday;
  String get recentlyViewed;
  String get mostLoved;
  String get explore;

  // --- Library -----------------------------------------------------------
  String get library;
  String get librarySubtitle;
  String get completeTexts;
  String get completeTextsSubtitle;
  String get collections;
  String get collectionsSubtitle;
  String get festivals;
  String get festivalsSubtitle;
  String get forChildren;
  String get forChildrenSubtitle;
  String get howToSayIt;
  String get howToSayItSubtitle;

  // --- Watch -------------------------------------------------------------
  String get watch;
  String get watchSubtitle;
  String get saved;
  String get savedNothing;
  String get savedHint;
  String get noVideosYet;
  String get all;
  String get kindRecitation;
  String get kindBhajan;
  String get kindMeaning;
  String get kindLearn;

  /// `12 videos`. A method rather than a getter because Hindi and Gujarati
  /// inflect the noun, and `'$n ' + word` produces nonsense at n = 1.
  String videoCount(int n);
  String itemCount(int n);

  // --- Reader ------------------------------------------------------------
  String originalIn(String languageName);
  String meaningIn(String languageName);
  String get wordByWord;
  String get pronunciation;
  String get copy;
  String get share;
  String get copied;
  String get readAloud;
  String get stop;
  String get pause;
  String get play;

  // --- Favorites ---------------------------------------------------------
  String get favorites;
  String get addedToFavorites;
  String get removedFromFavorites;
  String get noFavoritesYet;
  String get noFavoritesHint;

  // --- Settings ----------------------------------------------------------
  String get settings;
  String get appLanguage;
  String get appLanguageSubtitle;
  String get appearance;
  String get theme;
  String get themeSystem;
  String get themeLight;
  String get themeDark;
  String get textSize;
  String get reading;
  String get preferredLanguage;
  String get readAloudSettings;
  String get readAloudSettingsSubtitle;
  String get about;

  // --- Shared ------------------------------------------------------------
  String get loading;
  String get tryAgain;
  String get somethingWentWrong;
  String get nothingHere;
  String get offline;
  String get guest;
}

/// A language the *interface* can be in.
///
/// Deliberately not [AppLanguage], which is about the scripture: that enum has
/// Sanskrit — nobody's phone is in Sanskrit — and no English, which the
/// interface needs and the meanings do not. Two questions, two types.
///
/// Each label is written in its own script, because a picker that says
/// "Gujarati" in English is unreadable by exactly the person choosing Gujarati.
enum UiLanguage {
  hindi('hindi', 'हिंदी'),
  gujarati('gujarati', 'ગુજરાતી'),
  english('english', 'English');

  const UiLanguage(this.id, this.nativeLabel);

  final String id;

  /// The language's own name, in its own script.
  final String nativeLabel;

  static UiLanguage? fromId(String? id) {
    for (final UiLanguage l in UiLanguage.values) {
      if (l.id == id) return l;
    }
    return null;
  }

  /// What to use when nobody has chosen yet.
  ///
  /// A fresh install should already be in a language its reader can use, and
  /// the meaning setting is the only thing the app knows about them at that
  /// point. English is never the automatic answer — this app's audience reads
  /// Devanagari or Gujarati, and defaulting to English would greet most of them
  /// with a screen they cannot use.
  static UiLanguage from(AppLanguage meaning) => switch (meaning) {
        AppLanguage.gujarati => UiLanguage.gujarati,
        AppLanguage.hindi => UiLanguage.hindi,
        AppLanguage.sanskrit => UiLanguage.hindi,
      };
}

/// हिंदी.
class HindiStrings extends Strings {
  const HindiStrings();

  @override String get navHome => 'मुख्य';
  @override String get navLibrary => 'संग्रह';
  @override String get navWatch => 'देखें';
  @override String get navFavorites => 'पसंद';
  @override String get navSettings => 'सेटिंग';

  @override String get todaysShloka => 'आज का श्लोक';
  @override String get comingUp => 'आने वाले पर्व';
  @override String get comingUpSubtitle => 'अगले दो महीनों में';
  @override String get calendar => 'पूरा कैलेंडर';
  // "जहाँ छोड़ा था" rather than "जारी रखें": it names the place, which is what
  // the card actually shows, and needs no verb the reader must parse.
  @override String get continueReading => 'जहाँ छोड़ा था';
  @override String get surpriseMe => 'कोई भी श्लोक';
  @override String get search => 'खोजें';
  @override String get thoughtForToday => 'आज का विचार';
  @override String get recentlyViewed => 'हाल ही में देखे';
  @override String get mostLoved => 'सबसे प्रिय';
  @override String get explore => 'देवता';

  @override String get library => 'संग्रह';
  @override String get librarySubtitle => 'देवता के अनुसार श्लोक और स्तोत्र';
  @override String get completeTexts => 'पूरे ग्रंथ';
  @override String get completeTextsSubtitle => 'गीता और उपनिषद्, अध्याय दर अध्याय';
  @override String get collections => 'चुने हुए संग्रह';
  @override String get collectionsSubtitle => 'परीक्षा से पहले, दुख में, एक मिनट में';
  @override String get festivals => 'त्योहार';
  @override String get festivalsSubtitle => 'साल के पर्व और उनके श्लोक';
  @override String get forChildren => 'बच्चों के लिए';
  @override String get forChildrenSubtitle => 'छोटे श्लोक, सरल अर्थ';
  @override String get howToSayIt => 'कैसे बोलें';
  @override String get howToSayItSubtitle => 'हर अक्षर का सही उच्चारण';

  @override String get watch => 'देखें';
  @override String get watchSubtitle => 'पाठ और भजन, यहीं पर';
  @override String get saved => 'सहेजे गए';
  @override String get savedNothing => 'कुछ सहेजा नहीं है';
  @override String get savedHint => 'किसी भी वीडियो पर दिल दबाएँ, वह यहाँ रहेगा।';
  @override String get noVideosYet => 'अभी कोई वीडियो नहीं';
  @override String get all => 'सभी';
  @override String get kindRecitation => 'पाठ';
  @override String get kindBhajan => 'भजन';
  @override String get kindMeaning => 'अर्थ';
  @override String get kindLearn => 'बोलना सीखें';

  @override String videoCount(int n) => n == 1 ? '१ वीडियो' : '$n वीडियो';
  @override String itemCount(int n) => n == 1 ? '१ श्लोक' : '$n श्लोक';

  @override String originalIn(String languageName) => 'मूल $languageName';
  @override String meaningIn(String languageName) => '$languageName अर्थ';
  @override String get wordByWord => 'शब्दार्थ';
  @override String get pronunciation => 'उच्चारण';
  @override String get copy => 'कॉपी करें';
  @override String get share => 'भेजें';
  @override String get copied => 'कॉपी हो गया';
  @override String get readAloud => 'सुनें';
  @override String get stop => 'रोकें';
  @override String get pause => 'ठहरें';
  @override String get play => 'चलाएँ';

  @override String get favorites => 'पसंद';
  @override String get addedToFavorites => 'पसंद में जोड़ा';
  @override String get removedFromFavorites => 'पसंद से हटाया';
  @override String get noFavoritesYet => 'अभी कुछ पसंद नहीं';
  @override String get noFavoritesHint => 'किसी श्लोक पर दिल दबाएँ, वह यहाँ रहेगा।';

  @override String get settings => 'सेटिंग';
  @override String get appLanguage => 'ऐप की भाषा';
  @override String get appLanguageSubtitle => 'बटन और मेन्यू किस भाषा में दिखें';
  @override String get appearance => 'दिखावट';
  @override String get theme => 'रंग-रूप';
  @override String get themeSystem => 'फ़ोन जैसा';
  @override String get themeLight => 'उजला';
  @override String get themeDark => 'गहरा';
  @override String get textSize => 'अक्षर का आकार';
  @override String get reading => 'पढ़ना';
  @override String get preferredLanguage => 'भाषा';
  @override String get readAloudSettings => 'सुनाने की सेटिंग';
  @override String get readAloudSettingsSubtitle => 'आवाज़ और गति';
  @override String get about => 'ऐप के बारे में';

  @override String get loading => 'रुकिए…';
  @override String get tryAgain => 'फिर कोशिश करें';
  @override String get somethingWentWrong => 'कुछ गड़बड़ हुई';
  @override String get nothingHere => 'यहाँ कुछ नहीं है';
  @override String get offline => 'इंटरनेट नहीं — फिर भी सब पढ़ सकते हैं';
  @override String get guest => 'मेहमान';
}

/// ગુજરાતી.
class GujaratiStrings extends Strings {
  const GujaratiStrings();

  @override String get navHome => 'મુખ્ય';
  @override String get navLibrary => 'સંગ્રહ';
  @override String get navWatch => 'જુઓ';
  @override String get navFavorites => 'પસંદ';
  @override String get navSettings => 'સેટિંગ';

  @override String get todaysShloka => 'આજનો શ્લોક';
  @override String get comingUp => 'આવનારા તહેવારો';
  @override String get comingUpSubtitle => 'આવતા બે મહિનામાં';
  @override String get calendar => 'આખું કૅલેન્ડર';
  @override String get continueReading => 'જ્યાં છોડ્યું હતું';
  @override String get surpriseMe => 'કોઈ પણ શ્લોક';
  @override String get search => 'શોધો';
  @override String get thoughtForToday => 'આજનો વિચાર';
  @override String get recentlyViewed => 'હમણાં જોયેલા';
  @override String get mostLoved => 'સૌથી પ્રિય';
  @override String get explore => 'દેવતા';

  @override String get library => 'સંગ્રહ';
  @override String get librarySubtitle => 'દેવતા પ્રમાણે શ્લોક અને સ્તોત્ર';
  @override String get completeTexts => 'આખા ગ્રંથો';
  @override String get completeTextsSubtitle => 'ગીતા અને ઉપનિષદ, અધ્યાય પ્રમાણે';
  @override String get collections => 'પસંદ કરેલા સંગ્રહ';
  @override String get collectionsSubtitle => 'પરીક્ષા પહેલાં, દુઃખમાં, એક મિનિટમાં';
  @override String get festivals => 'તહેવારો';
  @override String get festivalsSubtitle => 'વર્ષના પર્વ અને તેમના શ્લોક';
  @override String get forChildren => 'બાળકો માટે';
  @override String get forChildrenSubtitle => 'નાના શ્લોક, સરળ અર્થ';
  @override String get howToSayIt => 'કેવી રીતે બોલવું';
  @override String get howToSayItSubtitle => 'દરેક અક્ષરનો સાચો ઉચ્ચાર';

  @override String get watch => 'જુઓ';
  @override String get watchSubtitle => 'પાઠ અને ભજન, અહીં જ';
  @override String get saved => 'સાચવેલા';
  @override String get savedNothing => 'કંઈ સાચવ્યું નથી';
  @override String get savedHint => 'કોઈ પણ વિડિઓ પર દિલ દબાવો, તે અહીં રહેશે.';
  @override String get noVideosYet => 'હજી કોઈ વિડિઓ નથી';
  @override String get all => 'બધા';
  @override String get kindRecitation => 'પાઠ';
  @override String get kindBhajan => 'ભજન';
  @override String get kindMeaning => 'અર્થ';
  @override String get kindLearn => 'બોલતાં શીખો';

  @override String videoCount(int n) => n == 1 ? '૧ વિડિઓ' : '$n વિડિઓ';
  @override String itemCount(int n) => n == 1 ? '૧ શ્લોક' : '$n શ્લોક';

  @override String originalIn(String languageName) => 'મૂળ $languageName';
  @override String meaningIn(String languageName) => '$languageName અર્થ';
  @override String get wordByWord => 'શબ્દાર્થ';
  @override String get pronunciation => 'ઉચ્ચાર';
  @override String get copy => 'કૉપી કરો';
  @override String get share => 'મોકલો';
  @override String get copied => 'કૉપી થયું';
  @override String get readAloud => 'સાંભળો';
  @override String get stop => 'બંધ કરો';
  @override String get pause => 'થોભો';
  @override String get play => 'ચલાવો';

  @override String get favorites => 'પસંદ';
  @override String get addedToFavorites => 'પસંદમાં ઉમેર્યું';
  @override String get removedFromFavorites => 'પસંદમાંથી કાઢ્યું';
  @override String get noFavoritesYet => 'હજી કંઈ પસંદ નથી';
  @override String get noFavoritesHint => 'કોઈ શ્લોક પર દિલ દબાવો, તે અહીં રહેશે.';

  @override String get settings => 'સેટિંગ';
  @override String get appLanguage => 'ઍપની ભાષા';
  @override String get appLanguageSubtitle => 'બટન અને મેન્યુ કઈ ભાષામાં દેખાય';
  @override String get appearance => 'દેખાવ';
  @override String get theme => 'રંગ-રૂપ';
  @override String get themeSystem => 'ફોન જેવું';
  @override String get themeLight => 'ઉજળું';
  @override String get themeDark => 'ઘેરું';
  @override String get textSize => 'અક્ષરનું કદ';
  @override String get reading => 'વાંચન';
  @override String get preferredLanguage => 'ભાષા';
  @override String get readAloudSettings => 'સંભળાવવાની સેટિંગ';
  @override String get readAloudSettingsSubtitle => 'અવાજ અને ઝડપ';
  @override String get about => 'ઍપ વિશે';

  @override String get loading => 'રાહ જુઓ…';
  @override String get tryAgain => 'ફરી પ્રયત્ન કરો';
  @override String get somethingWentWrong => 'કંઈક ખોટું થયું';
  @override String get nothingHere => 'અહીં કંઈ નથી';
  @override String get offline => 'ઇન્ટરનેટ નથી — તોય બધું વાંચી શકાય';
  @override String get guest => 'મહેમાન';
}

/// English.
class EnglishStrings extends Strings {
  const EnglishStrings();

  @override String get navHome => 'Home';
  @override String get navLibrary => 'Library';
  @override String get navWatch => 'Watch';
  @override String get navFavorites => 'Favorites';
  @override String get navSettings => 'Settings';

  @override String get todaysShloka => "Today's Shloka";
  @override String get comingUp => 'Coming up';
  @override String get comingUpSubtitle => 'Festivals in the next two months';
  @override String get calendar => 'Calendar';
  @override String get continueReading => 'Continue reading';
  @override String get surpriseMe => 'Surprise me';
  @override String get search => 'Search';
  @override String get thoughtForToday => 'Thought for today';
  @override String get recentlyViewed => 'Recently viewed';
  @override String get mostLoved => 'Most loved';
  @override String get explore => 'Explore';

  @override String get library => 'Library';
  @override String get librarySubtitle => 'Mantras and stotras, gathered by deity';
  @override String get completeTexts => 'Complete texts';
  @override String get completeTextsSubtitle =>
      'The Gita and the Upanishads, chapter by chapter';
  @override String get collections => 'Collections';
  @override String get collectionsSubtitle =>
      'For an exam, in grief, when you have one minute';
  @override String get festivals => 'Festivals';
  @override String get festivalsSubtitle =>
      'The year, and the verses that belong to each day';
  @override String get forChildren => 'For children';
  @override String get forChildrenSubtitle => 'Short verses, plain meanings';
  @override String get howToSayIt => 'How to say it';
  @override String get howToSayItSubtitle => 'Every sound in the script';

  @override String get watch => 'Watch';
  @override String get watchSubtitle => 'Recitations and bhajans, played here';
  @override String get saved => 'Saved';
  @override String get savedNothing => 'Nothing saved yet';
  @override String get savedHint =>
      'Tap the heart on any video and it will wait for you here.';
  @override String get noVideosYet => 'No videos yet';
  @override String get all => 'All';
  @override String get kindRecitation => 'Recitation';
  @override String get kindBhajan => 'Bhajan';
  @override String get kindMeaning => 'Meaning';
  @override String get kindLearn => 'Learn to say it';

  @override String videoCount(int n) => n == 1 ? '1 video' : '$n videos';
  @override String itemCount(int n) => n == 1 ? '1 item' : '$n items';

  @override String originalIn(String languageName) => 'Original $languageName';
  @override String meaningIn(String languageName) => 'Meaning in $languageName';
  @override String get wordByWord => 'Word by word';
  @override String get pronunciation => 'How to say it';
  @override String get copy => 'Copy';
  @override String get share => 'Share';
  @override String get copied => 'Copied';
  @override String get readAloud => 'Read aloud';
  @override String get stop => 'Stop';
  @override String get pause => 'Pause';
  @override String get play => 'Play';

  @override String get favorites => 'Favorites';
  @override String get addedToFavorites => 'Added to favorites';
  @override String get removedFromFavorites => 'Removed from favorites';
  @override String get noFavoritesYet => 'Nothing saved yet';
  @override String get noFavoritesHint =>
      'Tap the heart on any shloka and it will wait for you here.';

  @override String get settings => 'Settings';
  @override String get appLanguage => 'App language';
  @override String get appLanguageSubtitle => 'What the buttons and menus are in';
  @override String get appearance => 'Appearance';
  @override String get theme => 'Theme';
  @override String get themeSystem => 'Follow system';
  @override String get themeLight => 'Light';
  @override String get themeDark => 'Dark';
  @override String get textSize => 'Text size';
  @override String get reading => 'Reading';
  @override String get preferredLanguage => 'Language';
  @override String get readAloudSettings => 'Read aloud';
  @override String get readAloudSettingsSubtitle => 'Voice and pace';
  @override String get about => 'About';

  @override String get loading => 'Loading…';
  @override String get tryAgain => 'Try again';
  @override String get somethingWentWrong => 'Something went wrong';
  @override String get nothingHere => 'Nothing here';
  @override String get offline => 'Offline — reading from your device';
  @override String get guest => 'Guest';
}
