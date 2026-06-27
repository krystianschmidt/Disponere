plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.disponere.disponere"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.disponere.disponere"
        // Geräte-Floor = Android 12+ (API 31), entschieden 2026-06-27 (CLAUDE.md):
        // die Modelle (Whisper small, Qwen 1.5B, e5-base) sind auf Mittelklasse
        // ab ~2021 dimensioniert. minSdk erzwingt den Floor bei der Installation,
        // statt auf schwächeren Geräten schlechte Qualität zu liefern.
        minSdk = 31
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO(phase3): Eigene Release-Signing-Config vor dem Store-Release
            //   (aktuell Debug-Keys, damit `flutter run --release` funktioniert).
            signingConfig = signingConfigs.getByName("debug")

            // Minifizierung aus: MediaPipe (flutter_gemma) referenziert Klassen,
            // die R8 als fehlend meldet (com.google.mediapipe.proto.*,
            // auto.value.Memoized) und lädt vieles per Reflection/JNI — R8 würde
            // den Build brechen bzw. zur Laufzeit gebrauchte Klassen strippen.
            // Für Phase-1-Testbuilds bewusst aus; für einen Store-Build (Phase 3)
            // mit passenden ProGuard-Keep-Regeln wieder einschalten.
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }

    // sherpa_onnx UND das onnxruntime-Paket bündeln je eine libonnxruntime.so.
    // pickFirst behält eine — die ORT-C-API ist versionsstabil, beide nutzen sie.
    packaging {
        jniLibs.pickFirsts.add("**/libonnxruntime.so")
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
