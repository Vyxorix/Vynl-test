import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android Gradle plugin.
    id("dev.flutter.flutter-gradle-plugin")
}

// Single pinned version constant so NewPipeExtractor hotfix bumps stay 1 line.
val newPipeExtractorVersion = "v0.27.3"

val keystoreProperties = Properties().apply {
    val propertiesFile = rootProject.file("key.properties")
    if (propertiesFile.exists()) {
        FileInputStream(propertiesFile).use { load(it) }
    }
}

fun signingProp(envName: String, propName: String): String? {
    val envVal = System.getenv(envName)?.trim()
    if (!envVal.isNullOrEmpty()) return envVal
    val propVal = keystoreProperties.getProperty(propName)?.trim()
    return if (propVal.isNullOrEmpty()) null else propVal
}

val releaseStoreFilePath = signingProp("VYNL_SIGNING_STORE_FILE", "storeFile")
val releaseStorePassword = signingProp("VYNL_SIGNING_STORE_PASSWORD", "storePassword")
val releaseKeyAlias = signingProp("VYNL_SIGNING_KEY_ALIAS", "keyAlias")
val releaseKeyPassword = signingProp("VYNL_SIGNING_KEY_PASSWORD", "keyPassword")

val hasReleaseSigning =
    releaseStoreFilePath != null &&
        releaseStorePassword != null &&
        releaseKeyAlias != null &&
        releaseKeyPassword != null

android {
    namespace = "com.vyxorix.vynl"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.vyxorix.vynl"
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(releaseStoreFilePath!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            if (hasReleaseSigning) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

flutter {
    source = "../.."
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs_nio:2.1.5")
    implementation("com.github.TeamNewPipe:NewPipeExtractor:$newPipeExtractorVersion")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
}
