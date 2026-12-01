plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.flutter_application_1"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // También identifica la app ante el servidor de mapas (mapUserAgent en
        // lib/widgets/centers_map.dart); si se cambia, cambiar ambos.
        applicationId = "com.vacunaplus.app"
        // El informe compromete Android 8 o superior. El valor que trae
        // Flutter es 24 (Android 7), así que se fija a mano: si no, el build
        // aceptaría teléfonos por debajo de lo declarado.
        minSdk = 26
        // 36 es el nivel que Google Play exige para publicar o actualizar.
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
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
