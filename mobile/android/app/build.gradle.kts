plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Placeholder application ID and display name until the domain and product name are chosen, before
// Phase 2 (ADR-0016, ADR-0019). Google Play rejects `com.example`, so these builds can't be uploaded.
val baseApplicationId = "com.example.kitaab"
val productName = "Budget Tracker"

android {
    // Permanent internal namespace, independent of the application ID (ADR-0019).
    namespace = "kitaab.app"

    // Pinned explicitly rather than inherited from the Flutter SDK, so an SDK upgrade can't change
    // them silently. minSdk 24 is kept on purpose to reach older phones (SPEC §18 D15, ADR-0026).
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = baseApplicationId
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Native code for armeabi-v7a, arm64-v8a and x86_64 only. The Flutter Gradle plugin sets the
        // abiFilters; CI checks the result with tool/check_apk_abis.sh (ADR-0026).
    }

    // The launcher name comes from a manifest placeholder (`android:label="${appName}"`), not
    // resValue: AGP 9 turns the resValues build feature off by default, and placeholders need no
    // build feature and no generated resource. To localize the name later (Urdu), move it to string
    // resources in each flavor's source set (src/<flavor>/res/values*/strings.xml).
    flavorDimensions += "environment"
    productFlavors {
        create("dev") {
            dimension = "environment"
            applicationIdSuffix = ".dev"
            manifestPlaceholders["appName"] = "$productName Dev"
        }
        create("staging") {
            dimension = "environment"
            applicationIdSuffix = ".staging"
            manifestPlaceholders["appName"] = "$productName Staging"
        }
        create("prod") {
            dimension = "environment"
            manifestPlaceholders["appName"] = productName
        }
    }

    buildTypes {
        release {
            // Debug keys until the Play upload keystore exists (PLAN §20, Phase 3). It will be read
            // from key.properties or CI secrets, never committed.
            signingConfig = signingConfigs.getByName("debug")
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
