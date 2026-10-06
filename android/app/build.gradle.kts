import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing, read from a file that is never committed.
//
// `android/key.properties` holds the keystore path and passwords. It is
// gitignored, so a clone of this repo cannot sign a release build — which is
// the point. See "Release signing" in the README for how to create one.
//
// When the file is absent the release build falls back to the debug key and
// says so loudly at configure time. That fallback exists so `flutter run
// --release` keeps working for anyone who has just cloned the project; it must
// never be what reaches a store, because every debug keystore on earth is the
// same one and an APK signed with it can be replaced by anybody.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        keystorePropertiesFile.inputStream().use { load(it) }
    }
}
val hasReleaseKeystore = keystoreProperties.getProperty("storeFile") != null

android {
    namespace = "com.vedamrita.vedamrita"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17

        // Required by flutter_local_notifications: it uses java.time APIs for
        // timezone-correct scheduling, which are not available on older Android
        // versions without desugaring. Removing this breaks the build outright,
        // not just at runtime.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.vedamrita.vedamrita"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = keystoreProperties.getProperty("storeFile")?.let { file(it) }
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                logger.warn(
                    "\n" +
                        "  ⚠  No android/key.properties found — signing the release build with\n" +
                        "     the DEBUG key. This build is fine for local testing and must not\n" +
                        "     be uploaded to a store: the debug keystore is identical on every\n" +
                        "     machine, so anyone could ship an update over the top of it.\n" +
                        "     See \"Release signing\" in the README.\n"
                )
                signingConfigs.getByName("debug")
            }

            // R8 on. Flutter code is AOT-compiled and unaffected; what R8
            // shrinks and renames is the Java/Kotlin of the plugins. The risk
            // is a plugin that reaches itself reflectively breaking in release
            // only, which is what proguard-rules.pro exists to prevent — if a
            // plugin misbehaves in a release build but not in debug, a missing
            // keep rule there is the first suspect.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Backports java.time (and friends) to older Android versions. Paired with
    // isCoreLibraryDesugaringEnabled above.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
