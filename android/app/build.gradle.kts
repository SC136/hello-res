import java.util.Base64

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Flutter passes the same defines to Gradle and the Dart compiler. Keep the
// content provider's application ID in sync with sessionCover in lib/track.dart.
val publicBuild = providers.gradleProperty("dart-defines").orNull
    ?.split(',')
    ?.any { String(Base64.getDecoder().decode(it), Charsets.UTF_8) == "HELLO_RES_PUBLIC=true" }
    ?: false

android {
    namespace = "dev.swar.hello_res"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = if (publicBuild) "dev.swar.hellores" else "dev.swar.hello_res"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // The public APK is signed separately by tool/build_public_apk.ps1.
            // Existing phone previews keep their original debug certificate.
            signingConfig = if (publicBuild) null else signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
