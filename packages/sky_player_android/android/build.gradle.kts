group = "dev.akash.skyplayer"
version = "0.1.0"

// No `buildscript` block: the app that builds this package brings the Android
// Gradle plugin and Kotlin, and a second copy on this package's own classpath
// would clash with them.

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

plugins {
    id("com.android.library")
}

// NextLib's decoders are compiled against exactly this Media3, so the two
// versions move together.
val media3 = "1.11.1"
val nextlib = "1.11.1-0.19.0"
val okhttp = "5.5.1"

android {
    namespace = "dev.akash.skyplayer"
    // What OkHttp asks for. By its full name, as in the app: a plain 37 is a
    // platform that Google doesn't publish.
    compileSdkVersion("android-37.0")

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        // Java files stay in the default folder, src/main/java.
        getByName("main") { java.srcDirs("src/main/kotlin") }
        getByName("test") { java.srcDirs("src/test/kotlin") }
    }

    defaultConfig {
        minSdk = 24
        consumerProguardFiles("consumer-rules.pro")
    }

    lint {
        // Media3 marks most of what an engine is made of as unstable. The exact
        // versions above are the answer to that.
        disable.add("UnsafeOptInUsageError")
    }

    testOptions {
        unitTests {
            // Robolectric reads the merged manifest and resources.
            isIncludeAndroidResources = true
            all {
                // Robolectric's Android 16 sets up file descriptors through the
                // JDK's internal access, which JDK 17 and later close by default.
                it.jvmArgs("--add-opens=java.base/jdk.internal.access=ALL-UNNAMED")
                // Its shared memory, which a film's store lies in on a television, does so with the field itself.
                it.jvmArgs("--add-opens=java.base/java.io=ALL-UNNAMED")
                it.testLogging { events("passed", "skipped", "failed") }
                // Most of them wait in real time, for a server that is late or for the
                // next try, so one after another they take the better part of an hour.
                it.maxParallelForks = (Runtime.getRuntime().availableProcessors() - 1).coerceIn(1, 3)
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation("androidx.media3:media3-exoplayer:$media3")
    implementation("androidx.media3:media3-exoplayer-hls:$media3")
    implementation("androidx.media3:media3-exoplayer-dash:$media3")
    implementation("androidx.media3:media3-exoplayer-rtsp:$media3")
    implementation("androidx.media3:media3-datasource-okhttp:$media3")
    // Without Google's Play services, where it would take Cronet from. When they
    // update themselves they end every app that has loaded a module of theirs,
    // also in the middle of a film.
    implementation("androidx.media3:media3-datasource-cronet:$media3") {
        exclude(group = "com.google.android.gms")
    }
    // The Cronet that Android has itself, behind the interface Media3 knows. Its
    // version is that of the interface.
    implementation("org.chromium.net:httpengine-native-provider:143.7445.0")
    implementation("androidx.media3:media3-ui:$media3")
    implementation("androidx.media3:media3-session:$media3")
    // The pictures on the seek bar. Without the annotations of Guava, which Media3
    // leaves out too, but not on the way over coroutines that this takes.
    for (module in listOf("media3-inspector-frame", "media3-effect")) {
        implementation("androidx.media3:$module:$media3") {
            exclude(group = "com.google.j2objc")
            exclude(group = "org.checkerframework")
        }
    }

    // The FFmpeg decoders, for what a device has no decoder for.
    implementation("io.github.anilbeesetti:nextlib-media3ext:$nextlib")

    // The app gives the engine its own client and the interceptors of extensions,
    // so these types are part of what it sees.
    api("com.squareup.okhttp3:okhttp:$okhttp")
    implementation("com.squareup.okhttp3:okhttp-dnsoverhttps:$okhttp")
    // By name, so that it never lags behind the OkHttp that needs it.
    implementation("com.squareup.okio:okio:3.18.2")

    // Tells the encoding of a subtitle file that doesn't say it.
    implementation("com.github.albfernandez:juniversalchardet:2.5.2")

    implementation("androidx.annotation:annotation:1.11.0")
    // Annotations only: nothing of it is needed at run time.
    compileOnly("org.checkerframework:checker-qual:3.13.0")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.18.1")
    testImplementation("androidx.test:core:1.7.0")
    testImplementation("androidx.media3:media3-test-utils:$media3")
    testImplementation("com.squareup.okhttp3:mockwebserver3:$okhttp")
    testImplementation("com.squareup.okhttp3:okhttp-tls:$okhttp")
}
