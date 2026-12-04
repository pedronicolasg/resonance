plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "br.resonance.resonance"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "br.resonance.resonance"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // yt-dlp, Python e FFmpeg do youtubedl-android são executáveis dentro de jniLibs:
    // precisam ser extraídos na instalação (equivale a extractNativeLibs="true").
    packaging {
        jniLibs {
            useLegacyPackaging = true
            // Python/FFmpeg/aria2c viajam como zips com sufixo .so: nao ha o que 'strip'.
            keepDebugSymbols += "**/*.zip.so"
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            proguardFiles("proguard-rules.pro")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

// ----------------------------------------------------------------- yt-dlp (PIN)
// youtubedl-android traz um yt-dlp, um Python e um FFmpeg embutidos. A versão fica
// fixada aqui (o plugin `extractor` declara a mesma).
//
// ONDE ISTO APODRECE: o YouTube muda (PO token, SABR) e o yt-dlp embutido envelhece em
// semanas. O app atualiza o yt-dlp em tempo de execução (DownloadManager, após uma falha
// de extração), mas Python, FFmpeg e o runtime JavaScript só mudam com um novo APK.
//
// COMO ATUALIZAR: veja https://github.com/yausername/youtubedl-android/releases, troque o
// número abaixo, confira a versão pedida pelo `extractor` (pubspec.yaml) e baixe uma
// música de verdade num aparelho antes de publicar.
val youtubedlAndroid = "0.18.1"

configurations.all {
    resolutionStrategy.eachDependency {
        if (requested.group == "io.github.junkfood02.youtubedl-android") useVersion(youtubedlAndroid)
    }
}

flutter {
    source = "../.."
}
