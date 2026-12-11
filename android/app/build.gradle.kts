import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

// Kunci TETAP eksplisit (v1.0.5): baca android/key.properties bila ada.
// Latar: cara lama (decode keystore ke ~/.android/debug.keystore lalu berharap
// AGP memakainya) TERBUKTI gagal di log run #52 — sidik jari keystore di runner
// 42:D9:F0:55:...:E7, tapi sidik jari APK hasil build 60aaede2:... (kunci debug
// baru yang dibuat AGP sendiri di tiap runner). Karena itu release memakai
// signing config EKSPLISIT dari key.properties. Bila key.properties tidak ada
// (mis. build lokal), fallback ke signingConfigs debug supaya build tetap jalan.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "id.takterbatas.yayasanfinance"
    compileSdk = 36
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Core library desugaring (perbaikan Build APK run #117):
        // flutter_local_notifications memakai API Java 8+ (java.time).
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("fixed") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    defaultConfig {
        applicationId = "id.takterbatas.yayasanfinance"
        minSdk = 21
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Kunci tetap eksplisit bila key.properties ada; bila tidak ada,
            // pakai debug seperti semula (build tidak pernah gagal karena signing).
            // KONSEKUENSI JUJUR: APK ini memakai kunci debug tetap (bukan kunci
            // release). v1.0.5 tetap TIDAK bisa menimpa v1.0.3 yang terpasang,
            // karena v1.0.3 ditandatangani kunci acak yang sudah hilang — butuh
            // satu kali uninstall terakhir, baru setelah itu update bisa menimpa.
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("fixed")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

dependencies {
    // Core library desugaring (perbaikan Build APK run #117/#118).
    // Versi 2.1.5 dipakai karena flutter_local_notifications menuntut
    // desugar_jdk_libs >= 2.1.4 (run #118 gagal dengan 2.0.4).
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

flutter {
    source = "../.."
}
