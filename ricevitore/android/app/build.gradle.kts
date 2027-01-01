plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.thomasmilici.superexp"
    compileSdk = 37 // lo chiede il motore di Moonlight
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.thomasmilici.superexp"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // La chiave sta fuori dal repository. Senza, si firma con quella di prova: il pacchetto si installa ma non aggiorna quelli pubblicati.
    val chiave = System.getenv("SUPEREXP_CHIAVE")
    signingConfigs {
        if (chiave != null) create("pubblicata") {
            storeFile = file(chiave)
            storePassword = System.getenv("SUPEREXP_CHIAVE_PASSWORD")
            keyAlias = "superexp"
            keyPassword = storePassword
        }
    }

    // Le librerie del motore ripetono gli stessi file di servizio: ne basta uno.
    packaging.resources.pickFirsts += setOf("META-INF/LICENSE.md", "META-INF/NOTICE.md", "META-INF/versions/9/OSGI-INF/MANIFEST.MF")

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (chiave != null) "pubblicata" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation(project(":motore"))
}

flutter {
    source = "../.."
}
