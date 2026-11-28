plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "cloud.alqada.sufra"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "cloud.alqada.sufra"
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

    lint {
        // lint في AGP 9.3.1 يستدعي List.removeLast() وهي من Java 21، فينهار حين يعمل
        // Gradle على Java 17 (كما في Codemagic) أثناء فحص إضافة image_picker. فحص lint
        // الحيوي في بناء release اختياري، فنتخطّاه. أعِده إلى true حين يصير Java في
        // Codemagic على 21.
        checkReleaseBuilds = false
    }
}

// صيغة android { kotlinOptions } مهجورة في Kotlin 2 ولا تعمل مع AGP 9،
// وcompilerOptions هي الصيغة التي تستعملها قوالب Flutter الحالية.
kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
