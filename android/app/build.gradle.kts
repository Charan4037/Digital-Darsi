plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    // Wires google-services.json into the Android build. Must be applied
    // AFTER com.android.application. The firebase_core/firebase_auth Flutter
    // plugins handle the actual Firebase SDK dependencies — we don't add
    // firebase-bom here on purpose.
    id("com.google.gms.google-services")
}

android {
    namespace = "com.digitaldarsi.digital_darsi_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications 18+ uses java.time APIs that need
        // core-library desugaring on older Android targets. The companion
        // dependency is added in the `dependencies` block below — both
        // sides must be present or AGP fails the build at the AAR metadata
        // check (which is what the user hit before this fix).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.digitaldarsi.digital_darsi_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    // Build flavors — one per environment. Each flavor has its own
    // google-services.json under src/<flavor>/, so Gradle bundles the
    // correct Firebase project into the APK at build time:
    //
    //   src/dev/google-services.json   →  digital-darsi-dev
    //   src/prod/google-services.json  →  digital-darsi-prod
    //
    // Run/build commands:
    //   fvm flutter run --flavor dev  --dart-define=APP_ENV=dev
    //   fvm flutter build apk --release --flavor prod --dart-define=APP_ENV=prod
    //
    // The applicationId stays the same in both — same package name in each
    // Firebase project means SHA fingerprints carry over and you don't have
    // to re-register the app twice. Tradeoff: only one of the two builds
    // can be installed on a phone at a time. If you want side-by-side dev
    // and prod installs later, add `applicationIdSuffix = ".dev"` under
    // the dev flavor and re-add SHAs to the dev Firebase project.
    flavorDimensions += "env"
    productFlavors {
        create("dev") {
            dimension = "env"
        }
        create("prod") {
            dimension = "env"
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Required by flutter_local_notifications. 2.0.4 is the minimum the
    // plugin documents; bump to a newer 2.x if AGP later complains about
    // an incompatible desugar lib.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")
}
