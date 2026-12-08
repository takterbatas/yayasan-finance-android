plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "id.takterbatas.yayasanfinance"
    compileSdk = 34
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    defaultConfig {
        applicationId = "id.takterbatas.yayasanfinance"
        minSdk = 21
        targetSdk = 34
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Signing debug (seperti build hijau Berkas Siswa run #8).
            // KONSEKUENSI JUJUR: APK ini memakai kunci debug. Update berikutnya
            // dengan kunci tetap (release keystore) TIDAK bisa menimpa APK ini
            // tanpa uninstall dulu. Lihat README.md bagian "Signing & Update".
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
