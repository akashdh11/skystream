import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.akash.skystream"
    compileSdkVersion(rootProject.extra["projectCompileSdk"] as String)
    // See the projectNdk comment in the root build.gradle.kts for why this is
    // pinned instead of following flutter.ndkVersion.
    ndkVersion = rootProject.extra["projectNdk"] as String

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.akash.skystream"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = rootProject.extra["projectTargetSdk"] as Int
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Dev and preview builds install beside v2.9 and never touch its data (spec §4).
    // Every build names one: `flutter run --flavor preview`; releases use `--flavor production`.
    flavorDimensions += "channel"
    productFlavors {
        create("production") {
            dimension = "channel"
            manifestPlaceholders["appLabel"] = "SkyStream"
        }
        create("preview") {
            dimension = "channel"
            applicationIdSuffix = ".preview"
            manifestPlaceholders["appLabel"] = "SkyStream Preview"
        }
    }

    val keystoreProperties = Properties()
    val keystorePropertiesFile = rootProject.file("key.properties")
    if (keystorePropertiesFile.exists()) {
        keystoreProperties.load(FileInputStream(keystorePropertiesFile))
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = if (keystoreProperties.getProperty("storeFile") != null) file(keystoreProperties.getProperty("storeFile")) else null
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            // Require a real signing keystore for release. Falling back to
            // the debug key would silently ship an unsigned-for-Play APK
            // (audit H13). For CI/local debug-without-keystore use
            // `flutter run --debug --flavor preview` or
            // `flutter build apk --debug --flavor preview`.
            if (keystorePropertiesFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
            } else {
                // Build still runs (so `flutter build apk --release --flavor preview`
                // works during local exploration without a key.properties) but the
                // resulting APK is debug-signed — never publish it.
                println("WARN: Release build is using DEBUG signing — " +
                        "key.properties not found. This APK MUST NOT be " +
                        "distributed publicly.")
                signingConfig = signingConfigs.getByName("debug")
            }

            // Code & resource shrinking (audit B8). Skip the bundled
            // proguard-android-optimize.txt rules and rely on the
            // Flutter-provided rules plus our own proguard-rules.pro for
            // plugin-specific keep rules.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            // The release that tool/perf/start_list.sh records the start of: never one for people.
            if (providers.gradleProperty("plainNames").isPresent) {
                proguardFiles("plain-names.pro")
                // Libraries bring profiles of their own, all of Compose among them. Android would count what those name as used.
                baselineProfile { ignoreFromAllExternalDependencies = true }
            }
        }
        // The perf harness measures profile builds (tool/perf/README.md). Flutter's Gradle plugin
        // creates this build type from debug (`initWith(debugBuildType)` in its FlutterPlugin.kt), so
        // it would be debuggable, and ART runs a debuggable app's Java and Kotlin uncompiled: every
        // `cmd package compile` of it ends at verify (1J-7 fix round 2). Not debuggable, it runs the
        // compiled code a release build runs. Profileable keeps Android Studio's CPU and memory
        // profilers, on API 29 and up. What is lost: `run-as`, the Java debugger and Android Studio's
        // inspectors. Dart DevTools still works, through the VM service (1J-7 Ruling C3).
        getByName("profile") {
            isDebuggable = false
            isProfileable = true
        }
    }

    testOptions {
        unitTests {
            // Robolectric's Android 16 sets up file descriptors through the
            // JDK's internal access, which JDK 17+ closes to it by default.
            // The app's own resources are left out: the tests here need none,
            // and including them would package Flutter's assets into a task
            // that does not wait for them.
            all { it.jvmArgs("--add-opens=java.base/jdk.internal.access=ALL-UNNAMED") }
        }
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
        // Duplicate metadata from CloudStream's library dependencies.
        resources {
            excludes += setOf(
                "META-INF/versions/9/OSGI-INF/MANIFEST.MF",
                "META-INF/DEPENDENCIES",
                "META-INF/LICENSE*",
                "META-INF/NOTICE*",
            )
        }
    }
}


flutter {
    source = "../.."
}

configurations.configureEach {
    // background_downloader declares `androidx.test:monitor` as a plain
    // `implementation` (its android/build.gradle:49), so a test-instrumentation
    // library ends up in the release runtime classpath and ships in the APK.
    // Nothing in its main sources references it - no androidx.test import, no
    // InstrumentationRegistry - so it is dead weight, and it is exactly the
    // reflection-heavy kind of artifact that AGP 9's strictFullModeForKeepRules
    // will complain about. If a build ever fails resolving an androidx.test
    // symbol, the package started using it and this exclude must go.
    //
    // Only from the app's own classpaths, which are what ship. The unit
    // tests' classpaths extend them, so excluding everywhere took it from the
    // tests too, and Robolectric's runner cannot start without it.
    if (name.contains("Test") || !name.endsWith("Classpath")) return@configureEach
    exclude(group = "androidx.test", module = "monitor")
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // V2Downloader.kt takes away the jobs that v2's downloader has left. The same version as
    // background_downloader's own, which brings it into the app.
    implementation("androidx.work:work-runtime:2.11.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.17")
}
