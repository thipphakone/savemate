import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val userHomeDirectory = System.getenv("USERPROFILE")?.takeIf { it.isNotBlank() }
    ?: System.getProperty("user.home")
val signingPropertiesFile = File(userHomeDirectory, ".android-signing/key.properties")
val requiredSigningProperties = listOf("storeFile", "keyAlias", "storePassword", "keyPassword")
val signingProperties = Properties()
var releaseSigningError: String? = null
if (!signingPropertiesFile.isFile) {
    releaseSigningError = "Production signing properties are missing."
} else {
    try {
        signingPropertiesFile.inputStream().use { signingProperties.load(it) }
        val missingSigningProperties = requiredSigningProperties.filter {
            signingProperties.getProperty(it)?.isNotBlank() != true
        }
        if (missingSigningProperties.isNotEmpty()) {
            releaseSigningError =
                "Production signing properties are missing: ${missingSigningProperties.joinToString()}."
        }
    } catch (_: Exception) {
        releaseSigningError = "Production signing properties could not be read."
    }
}

val releaseKeystoreFile = if (releaseSigningError == null) {
    val configuredKeystore = File(signingProperties.getProperty("storeFile"))
    if (configuredKeystore.isAbsolute) configuredKeystore
    else File(signingPropertiesFile.parentFile, configuredKeystore.path)
} else {
    null
}
if (releaseSigningError == null && releaseKeystoreFile?.isFile != true) {
    releaseSigningError = "The production keystore referenced by storeFile does not exist."
}

android {
    namespace = "com.example.savemate"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        multiDexEnabled = true
        applicationId = "com.savemate.app"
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

    signingConfigs {
        if (releaseSigningError == null) {
            create("productionRelease") {
                storeFile = releaseKeystoreFile
                storePassword = signingProperties.getProperty("storePassword")
                keyAlias = signingProperties.getProperty("keyAlias")
                keyPassword = signingProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (releaseSigningError == null) {
                signingConfigs.getByName("productionRelease")
            } else {
                null
            }
        }
    }
}

val verifyProductionReleaseSigning = tasks.register("verifyProductionReleaseSigning") {
    doLast {
        releaseSigningError?.let { problem ->
            throw GradleException(
                "$problem Add a valid key.properties and production keystore under .android-signing to build Release.",
            )
        }
    }
}

tasks.configureEach {
    if (name != "verifyProductionReleaseSigning" && name.contains("Release")) {
        dependsOn(verifyProductionReleaseSigning)
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
