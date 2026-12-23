import java.util.Properties
import groovy.json.JsonOutput
import groovy.json.JsonSlurper

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingProperties = Properties()
val signingFile = rootProject.file("key.properties")
if (signingFile.exists()) {
    signingFile.inputStream().use { signingProperties.load(it) }
    listOf("keyAlias", "keyPassword", "storeFile", "storePassword").forEach {
        require(!signingProperties.getProperty(it).isNullOrBlank()) {
            "Missing $it in local android/key.properties"
        }
    }
}

// Only bundle public Firebase client options, never the entire local file.
// Explicit Flutter defines remain supported for CI builds.
val productionOptions = rootProject.file("../config/production.firebase.local.json")
val clientFields = setOf(
    "APP_ENV", "FIREBASE_MODE", "FIREBASE_PROJECT_ID", "FIREBASE_APP_ID",
    "FIREBASE_API_KEY", "FIREBASE_MESSAGING_SENDER_ID", "FIREBASE_ANDROID_PACKAGE_NAME",
)
val clientConfig = if (productionOptions.isFile) {
    val values = JsonSlurper().parseText(productionOptions.readText()) as Map<*, *>
    JsonOutput.toJson(values.filter { it.key in clientFields && it.value is String })
} else {
    "{}"
}

android {
    buildFeatures { buildConfig = true }
    namespace = "com.tarteeb.tarteeb"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        buildConfigField("String", "CLIENT_CONFIG", "\"\"")
        applicationId = "com.tarteeb.tarteeb"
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

    flavorDimensions += "environment"
    productFlavors {
        create("development") {
            dimension = "environment"
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
        }
        create("production") {
            dimension = "environment"
            buildConfigField("String", "CLIENT_CONFIG", JsonOutput.toJson(clientConfig))
        }
    }

    if (signingFile.exists()) {
        signingConfigs {
            create("release") {
                keyAlias = signingProperties.getProperty("keyAlias")
                keyPassword = signingProperties.getProperty("keyPassword")
                storeFile = rootProject.file(signingProperties.getProperty("storeFile"))
                storePassword = signingProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // No debug-key fallback for release artifacts.
            signingConfig = if (signingFile.exists()) signingConfigs.getByName("release") else null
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
