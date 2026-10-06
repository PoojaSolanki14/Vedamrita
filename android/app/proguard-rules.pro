# R8 keep rules for the release build.
#
# Flutter's Gradle plugin adds its own rules for the embedding, and Firebase,
# media3/ExoPlayer and AndroidX ship consumer rules inside their AARs. What is
# here covers the gaps: code reached by reflection or by name from the
# manifest or from serialized data.

# Keep file/line info so Crashlytics stack traces for Java/Kotlin frames are
# readable; rename the source file attribute so it leaks nothing.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
-keep public class * extends java.lang.Exception

# Flutter embedding and generated plugin registrant.
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
# Referenced by the embedding for deferred components, which this app does not
# use; without these R8 fails on the missing classes.
-dontwarn com.google.android.play.core.**

# App code: MainActivity and the home screen widget provider.
-keep class com.vedamrita.vedamrita.** { *; }

# flutter_local_notifications serializes scheduled notifications with Gson and
# reads them back after a reboot; renamed fields deserialize as nulls.
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keepclassmembers,allowobfuscation class * {
    @com.google.gson.annotations.SerializedName <fields>;
}

# just_audio / just_audio_background / audio_service.
-keep class com.ryanheise.** { *; }

# home_widget.
-keep class es.antonborri.home_widget.** { *; }
