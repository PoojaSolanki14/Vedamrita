package com.vedamrita.vedamrita

import com.ryanheise.audioservice.AudioServiceActivity

/**
 * Extends [AudioServiceActivity] rather than the default `FlutterActivity`.
 *
 * Required by `audio_service`, which backs `just_audio_background`: it keeps
 * the Flutter engine alive while the audio foreground service is running, and
 * routes media-button and MediaBrowser intents into the plugin.
 *
 * With a plain `FlutterActivity`, background playback appears to work until the
 * activity is destroyed — at which point the notification controls stop
 * responding and the service can be torn down mid-recitation.
 */
class MainActivity : AudioServiceActivity()
