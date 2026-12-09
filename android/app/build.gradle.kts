import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing key. android/key.properties (never committed) points to the
// upload keystore; create both as the README says ("Release builds").
val keyProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
val hasReleaseKey = keyProperties.getProperty("storeFile") != null
// Only for trying a release build on your own phone without the upload key:
//   flutter run --release --android-project-arg allowDebugSigning=true
// Such a build is signed with the debug key, which anyone can get, so it must
// never be shared: another "update" signed with that key would replace it.
val allowDebugSigning = (findProperty("allowDebugSigning") as String?) == "true"

gradle.taskGraph.whenReady {
    val releasing = allTasks.any { it.project == project && it.name.contains("Release") }
    if (releasing && !hasReleaseKey && !allowDebugSigning) {
        throw GradleException(
            "No release key: android/key.properties is missing (see 'Release builds' in the README). " +
            "To try a release build on your own phone only, add " +
            "--android-project-arg allowDebugSigning=true."
        )
    }
}

android {
    // Kotlin package of the code; it doesn't have to match the store id below.
    namespace = "com.satmart.customer_app"
    // flutter_local_notifications 23 / androidx.core 1.19 need API 37 to compile against.
    // (targetSdk and minSdk are unchanged.)
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Required by flutter_local_notifications.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Play Store id. Cannot change after the app is published.
        applicationId = "com.satmart.app"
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
        if (hasReleaseKey) {
            create("release") {
                storeFile = rootProject.file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // The upload key from android/key.properties. The debug key only when
            // asked for with allowDebugSigning (see the top of this file).
            signingConfig = if (hasReleaseKey) signingConfigs.getByName("release")
                            else signingConfigs.getByName("debug")
            // Keep Razorpay classes when R8 shrinks the release build.
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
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

// Push notifications need Firebase's google-services.json (download it from the
// Firebase console into android/app/). Without it the app still builds and runs,
// just without notifications.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}
