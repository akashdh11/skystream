plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "dev.akash.cs3test.compose"
    compileSdk = 37
    defaultConfig { minSdk = 24 }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 }
}

// What the app that loads it provides, Compose among it: compiled against, never packed.
dependencies {
    compileOnly("com.lagradost.api:library:1.0.1")
    compileOnly(files("../../engine/app-shims/build/libs/app-shims.jar"))
    compileOnly("androidx.appcompat:appcompat:1.7.1")
    compileOnly("com.google.android.material:material:1.14.0")
    compileOnly("androidx.activity:activity-compose:1.9.0")
    compileOnly("androidx.compose.animation:animation:1.12.0")
    compileOnly("androidx.compose.foundation:foundation:1.12.0")
    compileOnly("androidx.compose.material3:material3:1.5.0")
    compileOnly("androidx.compose.ui:ui:1.12.0")
    compileOnly("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.11.0")
}
