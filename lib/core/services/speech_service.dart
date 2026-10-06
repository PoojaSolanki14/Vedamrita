import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../shared/models/content_model.dart';
import '../helpers/logger.dart';

/// Reads a verse aloud using the device's own speech engine.
///
/// ## This is not the audio stack, and must not be confused with it
///
/// [AudioService] streams a *recorded human recitation* from Storage. Nothing
/// has been recorded yet, so it appears on no verse. This speaks the text with
/// the platform's text-to-speech engine, which means it works on every verse in
/// the app today, offline, with no files to host.
///
/// They are different things and are presented differently. When recordings
/// land, the recitation is the one you want; this stays as the thing that
/// covers the other six hundred verses.
///
/// ## What it can and cannot say
///
/// **There is no Sanskrit voice.** Not on Android, not on iOS, not from any
/// mainstream engine. Sanskrit is therefore spoken by the *Hindi* voice, which
/// shares the script and most of the phonology but not all of it: a visarga
/// gets softened, an anusvara is read as the nearest Hindi nasal, and a final
/// halanta usually acquires a vowel that is not there. It is a genuine aid for
/// someone learning to read Devanagari and it is **not** correct recitation.
/// The UI says so rather than implying a fidelity it does not have.
///
/// **Gujarati may not be installed.** `gu-IN` exists but ships with far fewer
/// devices than `hi-IN`. [isLanguageAvailable] is checked before a button is
/// offered, so a missing pack means no button rather than a button that does
/// nothing.
class SpeechService {
  SpeechService._();

  static final SpeechService instance = SpeechService._();

  final FlutterTts _tts = FlutterTts();

  bool _initialised = false;
  bool _available = false;

  /// Locales the engine actually has, lowercased. Empty until [init] runs.
  Set<String> _installedLocales = <String>{};

  /// What is speaking right now and whether it is paused, so the UI can show
  /// one correct control rather than a row of buttons that all look idle while
  /// audio is coming out.
  final StreamController<SpeechStatus> _speaking =
      StreamController<SpeechStatus>.broadcast();
  Stream<SpeechStatus> get onSpeakingChanged => _speaking.stream;

  SpeechTarget? _current;
  SpeechTarget? get current => _current;

  SpeechState _state = SpeechState.idle;
  SpeechState get state => _state;

  /// Character range of the word being spoken, within [_currentText].
  ///
  /// Comes from Android's `onRangeStart`, which the engine fires per word. Not
  /// every engine implements it — it needs API 26+ and engine support — so the
  /// range simply stays null on the ones that do not, and the UI shows the text
  /// unhighlighted rather than guessing where the voice has reached.
  int? _wordStart;
  int? _wordEnd;

  /// The text currently loaded, kept because resuming means handing the *same*
  /// string back to the engine — it restarts from the word offset it stored,
  /// and a different string would restart from the beginning.
  String _currentText = '';

  void _emit() {
    if (!_speaking.isClosed) {
      _speaking.add(
        SpeechStatus(
          target: _current,
          state: _state,
          wordStart: _wordStart,
          wordEnd: _wordEnd,
        ),
      );
    }
  }

  bool get isAvailable => _available;

  /// Rate the verse is spoken at.
  ///
  /// The platform default (0.5 on Android) is a conversational pace and much
  /// too fast for scripture in a script the listener may be reading along in.
  /// This is deliberately slower, and adjustable in Settings.
  double _rate = 0.42;
  double get rate => _rate;

  Future<void> init() async {
    if (_initialised) return;
    _initialised = true;

    try {
      // Speech must duck rather than stop background audio, and must not
      // permanently seize the audio session — someone listening to a recitation
      // should get it back when the sentence ends.
      await _tts.awaitSpeakCompletion(false);
      if (!kIsWeb) {
        await _tts.setSharedInstance(true);
      }

      final List<dynamic> languages =
          (await _tts.getLanguages as List<dynamic>?) ?? const <dynamic>[];
      _installedLocales = languages
          .map((dynamic l) => '$l'.toLowerCase())
          .toSet();

      _tts
        // Word-level position, which is what makes follow-along possible. The
        // offsets are into the string handed to `speak`, so the widget showing
        // that same string can slice it without any matching logic.
        ..setProgressHandler((String text, int start, int end, String word) {
          if (_state != SpeechState.speaking) return;
          _wordStart = start;
          _wordEnd = end;
          _emit();
        })
        ..setCompletionHandler(_clear)
        ..setCancelHandler(_clear)
        ..setErrorHandler((dynamic message) {
          Log.w('TTS error: $message');
          _clear();
        });

      _available = _installedLocales.isNotEmpty;
      Log.i('TTS ready — ${_installedLocales.length} locales');
    } on Object catch (error) {
      // A device with no speech engine at all is a supported configuration.
      // Every entry point checks [isAvailable] first, so this degrades to no
      // speaker buttons rather than to a crash.
      _available = false;
      Log.w('TTS unavailable — continuing without it ($error)');
    }
  }

  /// Whether the engine can speak [language] at all.
  ///
  /// Matched on the language subtag rather than the full locale: an engine that
  /// has `gu-in` and one that has `gu_IN` are the same engine, and a device
  /// carrying only `hi-IN` should still count as having Hindi.
  bool isLanguageAvailable(SourceLanguage language) {
    if (!_available) return false;
    final String prefix = _localeFor(language).split('-').first.toLowerCase();
    return _installedLocales.any((String l) => l.startsWith(prefix));
  }

  /// The locale used to speak [language].
  ///
  /// Sanskrit and Awadhi both resolve to Hindi. That is the whole compromise in
  /// one line: no engine speaks either, both are written in Devanagari, and the
  /// Hindi voice reads Devanagari. Naming it here rather than scattering the
  /// fallback through the UI means there is one place to change when a Sanskrit
  /// voice finally exists.
  static String _localeFor(SourceLanguage language) => switch (language) {
        SourceLanguage.sanskrit => 'hi-IN',
        SourceLanguage.awadhi => 'hi-IN',
        SourceLanguage.hindi => 'hi-IN',
        SourceLanguage.gujarati => 'gu-IN',
      };

  /// True when [language] will be spoken by a voice that is not its own.
  ///
  /// Drives the one-line caveat under the player. Someone hearing Sanskrit read
  /// by a Hindi voice should be told that is what is happening, not left to
  /// wonder why the visarga vanished.
  static bool isApproximate(SourceLanguage language) =>
      language == SourceLanguage.sanskrit || language == SourceLanguage.awadhi;

  /// Speaks [text] in [language], replacing anything already speaking.
  ///
  /// Tapping a second speaker while the first is talking is a request to hear
  /// *that* one, not to hear both — so this stops before it starts.
  Future<void> speak(
    String text, {
    required SourceLanguage language,
    required SpeechTarget target,
  }) async {
    await init();
    if (!_available || text.trim().isEmpty) return;

    await stop();

    try {
      await _tts.setLanguage(_localeFor(language));
      await _tts.setSpeechRate(_rate);
      await _tts.setPitch(1.0);
      await _applyPreferredVoice(language);

      _current = target;
      _currentText = text;
      _state = SpeechState.speaking;
      _emit();

      // Not awaited. With completion awaiting on, a paused utterance would
      // leave this future hanging; the handlers registered in [init] are what
      // move the state, so the call is fire-and-forget by design.
      unawaited(_tts.speak(text));
    } on Object catch (error) {
      Log.w('TTS speak failed ($error)');
      _clear();
    }
  }

  /// Pauses mid-verse, keeping the position.
  ///
  /// A genuine pause rather than a stop: the engine records the word offset it
  /// had reached, and [resume] hands the same text back so it carries on from
  /// there. Stopping and re-speaking would start the verse again from the top,
  /// which for a forty-verse Chalisa is not a pause in any useful sense.
  Future<void> pause() async {
    if (_state != SpeechState.speaking) return;
    try {
      await _tts.pause();
      _state = SpeechState.paused;
      _wordStart = null;
      _wordEnd = null;
      _emit();
    } on Object catch (error) {
      // Some engines do not implement pause. Falling back to a stop is better
      // than a button that appears to do nothing.
      Log.w('TTS pause unsupported, stopping instead ($error)');
      await stop();
    }
  }

  /// Carries on from where [pause] left off.
  Future<void> resume() async {
    if (_state != SpeechState.paused || _currentText.isEmpty) return;
    try {
      _state = SpeechState.speaking;
      _emit();
      // The same string, deliberately — the engine resumes from its stored
      // offset only when the text it is given matches what it paused on.
      unawaited(_tts.speak(_currentText));
    } on Object catch (error) {
      Log.w('TTS resume failed ($error)');
      _clear();
    }
  }

  Future<void> stop() async {
    if (_current == null) return;
    try {
      await _tts.stop();
    } on Object catch (error) {
      Log.w('TTS stop failed ($error)');
    }
    _clear();
  }

  void _clear() {
    _current = null;
    _currentText = '';
    _state = SpeechState.idle;
    _wordStart = null;
    _wordEnd = null;
    _emit();
  }

  Future<void> setRate(double value) async {
    _rate = value.clamp(0.2, 0.9);
    try {
      await _tts.setSpeechRate(_rate);
    } on Object catch (_) {
      // Rate is cosmetic; a device that refuses it still speaks.
    }
  }

  // ---------------------------------------------------------------------
  // Voice selection
  // ---------------------------------------------------------------------

  /// Picks a female voice for [language] when one can be identified.
  ///
  /// ## Why this is best-effort and says so
  ///
  /// Android's `getVoices` returns names and locales and **no gender field**.
  /// There is no supported API that answers "is this voice female". What there
  /// is, is a naming convention in Google's own voice packs — `hi-in-x-hia`,
  /// `hi-in-x-hie` and similar, where the trailing letter distinguishes voices
  /// and the earlier ones in each locale are conventionally female.
  ///
  /// So this prefers the known-female identifiers where they are present and
  /// otherwise leaves the engine default alone. On a device with a different
  /// TTS engine — Samsung's, or a manufacturer's — the request simply has no
  /// effect. That is why Settings exposes a voice picker: the reliable way to
  /// get the voice someone wants is to let them hear the options and choose.
  static const List<String> _preferredFemaleVoices = <String>[
    'hi-in-x-hia-local',
    'hi-in-x-hia-network',
    'hi-IN-language',
    'gu-in-x-guf-local',
    'gu-in-x-guf-network',
    'gu-IN-language',
  ];

  /// Overrides the automatic choice. Null restores it.
  String? _preferredVoiceName;

  Future<void> setPreferredVoice(String? name) async {
    _preferredVoiceName = name;
  }

  String? get preferredVoiceName => _preferredVoiceName;

  Future<void> _applyPreferredVoice(SourceLanguage language) async {
    final String locale = _localeFor(language).toLowerCase();

    try {
      final List<dynamic> raw =
          (await _tts.getVoices as List<dynamic>?) ?? const <dynamic>[];

      final List<Map<String, String>> voices = <Map<String, String>>[
        for (final dynamic v in raw)
          if (v is Map)
            <String, String>{
              'name': '${v['name'] ?? ''}',
              'locale': '${v['locale'] ?? ''}',
            },
      ];

      final List<Map<String, String>> forLocale = voices
          .where(
            (Map<String, String> v) =>
                v['locale']!.toLowerCase().replaceAll('_', '-') == locale,
          )
          .toList(growable: false);
      if (forLocale.isEmpty) return;

      // An explicit choice from Settings always wins over the heuristic.
      if (_preferredVoiceName != null) {
        for (final Map<String, String> v in forLocale) {
          if (v['name'] == _preferredVoiceName) {
            await _tts.setVoice(v);
            return;
          }
        }
      }

      for (final String candidate in _preferredFemaleVoices) {
        for (final Map<String, String> v in forLocale) {
          if (v['name']!.toLowerCase() == candidate.toLowerCase()) {
            await _tts.setVoice(v);
            return;
          }
        }
      }
      // No recognised voice: leave the engine on its default rather than
      // picking arbitrarily, which could be worse than what it already had.
    } on Object catch (error) {
      Log.w('TTS voice selection failed ($error)');
    }
  }

  /// Every voice the engine has for [language], for the Settings picker.
  Future<List<SpeechVoice>> voicesFor(SourceLanguage language) async {
    await init();
    if (!_available) return const <SpeechVoice>[];

    final String locale = _localeFor(language).toLowerCase();
    try {
      final List<dynamic> raw =
          (await _tts.getVoices as List<dynamic>?) ?? const <dynamic>[];

      return <SpeechVoice>[
        for (final dynamic v in raw)
          if (v is Map &&
              '${v['locale']}'.toLowerCase().replaceAll('_', '-') == locale)
            SpeechVoice(name: '${v['name']}', locale: '${v['locale']}'),
      ];
    } on Object catch (error) {
      Log.w('TTS voice list failed ($error)');
      return const <SpeechVoice>[];
    }
  }

  Future<void> dispose() async {
    await stop();
    await _speaking.close();
  }
}

/// One voice offered by the engine.
@immutable
class SpeechVoice {
  const SpeechVoice({required this.name, required this.locale});

  final String name;
  final String locale;

  /// A guess at whether this is a female voice, used only to order the picker.
  ///
  /// Presented as a hint and never as a fact — see the note on
  /// [SpeechService._preferredFemaleVoices] for why the platform cannot answer
  /// this properly.
  bool get looksFemale {
    final String n = name.toLowerCase();
    return n.contains('-x-hia') ||
        n.contains('-x-hie') ||
        n.contains('-x-guf') ||
        n.contains('female');
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is SpeechVoice && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

/// Which block of text is being spoken.
///
/// A verse has several speakable parts and they must not all light up at once,
/// so the id pairs the content with the section inside it.
@immutable
class SpeechTarget {
  const SpeechTarget({required this.contentId, required this.section});

  final String contentId;
  final SpeechSection section;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpeechTarget &&
          other.contentId == contentId &&
          other.section == section;

  @override
  int get hashCode => Object.hash(contentId, section);
}

/// The speakable parts of a verse.
enum SpeechSection { original, hindi, gujarati }

/// Whether speech is running, held, or absent.
enum SpeechState { idle, speaking, paused }

/// What is loaded and what it is doing.
///
/// One value rather than two streams: a button needs *both* to decide its icon,
/// and reading them separately is how a control ends up showing pause on a
/// section that is not the one playing.
@immutable
class SpeechStatus {
  const SpeechStatus({
    required this.target,
    required this.state,
    this.wordStart,
    this.wordEnd,
  });

  const SpeechStatus.idle()
      : target = null,
        state = SpeechState.idle,
        wordStart = null,
        wordEnd = null;

  final SpeechTarget? target;
  final SpeechState state;

  /// Character range of the word being spoken, or null when the engine does
  /// not report position.
  final int? wordStart;
  final int? wordEnd;

  /// The range for [candidate], or null when something else is speaking.
  (int, int)? rangeFor(SpeechTarget candidate) {
    if (target != candidate || state != SpeechState.speaking) return null;
    final int? a = wordStart;
    final int? b = wordEnd;
    if (a == null || b == null || b <= a) return null;
    return (a, b);
  }

  /// The state of [candidate] specifically — idle for anything that is not the
  /// loaded target, whatever the engine happens to be doing.
  SpeechState stateOf(SpeechTarget candidate) =>
      target == candidate ? state : SpeechState.idle;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpeechStatus &&
          other.target == target &&
          other.state == state &&
          other.wordStart == wordStart &&
          other.wordEnd == wordEnd;

  @override
  int get hashCode => Object.hash(target, state, wordStart, wordEnd);
}
