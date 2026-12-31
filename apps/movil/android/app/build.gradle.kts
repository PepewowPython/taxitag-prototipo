plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "co.taxitag.taxitag"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // La demostración se instala al lado de la app, con otro nombre (CAM-10).
        val demo = System.getenv("TAXITAG_DEMO") == "1"
        applicationId = if (demo) "co.taxitag.taxitag.demo" else "co.taxitag.taxitag"
        manifestPlaceholders["nombreApp"] = if (demo) "Taxitag demo" else "Taxitag"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 28 // Android 9
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Llave fija, para que Android instale una versión sobre la anterior. Sin ella se firma con la de prueba.
    val llave = System.getenv("TAXITAG_LLAVE")
    if (llave != null) {
        signingConfigs.create("propia") {
            storeFile = file(llave)
            storePassword = System.getenv("TAXITAG_LLAVE_CLAVE")
            keyAlias = "taxitag"
            keyPassword = System.getenv("TAXITAG_LLAVE_CLAVE")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (llave != null) "propia" else "debug")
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
