// Settings screens that extensions draw with Compose, for the hosts without Android (desktop and iOS): Compose's real
// runtime and value classes, and stand-ins of our own for its ui, foundation and material3 (their signatures as in
// AndroidX's Compose 1.12, Apache-2.0; the bodies are ours), which make the engine's stand-in views. The jars go into a
// folder of their own and are loaded only by an extension with such a screen (see README.md).
plugins {
    kotlin("jvm")
    kotlin("plugin.compose")
}

// Shipped beside the engine's own jars: without what those have already (Kotlin, coroutines, annotations).
val shipped by configurations.creating { isTransitive = false }

val real = listOf("runtime-desktop:1.12.1", "runtime-annotation-jvm:1.12.1").map { "androidx.compose.runtime:$it" } +
    "androidx.collection:collection-jvm:1.5.0" +
    listOf("unit", "geometry", "graphics", "text", "util").map { "org.jetbrains.compose.ui:ui-$it-desktop:1.12.2" }

// Android's names that android-stubs doesn't write by hand: at run time the engine makes those classes itself.
val names: SourceSet by sourceSets.creating

// The pages of the tests, the test extension's own among them. They are compiled against Android's Compose, as an
// extension is, and run on ours: so a name or a signature of ours that is wrong shows.
val page: SourceSet by sourceSets.creating
kotlin.sourceSets.named(page.name) {
    kotlin.srcDir("../../test_extension/compose/src/main/kotlin/dev/akash/cs3test/compose")
}

val androids by configurations.creating { isTransitive = false }

val androidClasses by tasks.registering(Sync::class) {
    androids.forEach { aar ->
        from(zipTree(aar)) {
            include("classes.jar")
            rename { "${aar.nameWithoutExtension}.jar" }
        }
    }
    into(layout.buildDirectory.dir("android-classes"))
}

dependencies {
    real.forEach {
        shipped(it)
        compileOnly(it) { isTransitive = false }
    }
    compileOnly(project(":android-stubs"))
    compileOnly(names.output)
    compileOnly("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.11.0")

    listOf("ui:ui", "ui:ui-graphics", "ui:ui-text", "ui:ui-unit", "ui:ui-geometry", "runtime:runtime", "animation:animation", "foundation:foundation", "foundation:foundation-layout")
        .forEach { androids("androidx.compose.$it-android:1.12.0@aar") }
    androids("androidx.compose.material3:material3-android:1.5.0@aar")
    androids("androidx.activity:activity-compose:1.9.0@aar")
    "pageCompileOnly"(fileTree(layout.buildDirectory.dir("android-classes")) { builtBy(androidClasses) })
    "pageCompileOnly"(project(":android-stubs"))
    "pageCompileOnly"(names.output)
    "pageCompileOnly"("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.11.0")

    testImplementation(page.output)
    testImplementation(project(":android-stubs"))
    testImplementation(project(":ui-core"))
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.11.0")
    testImplementation(kotlin("test"))
    testRuntimeOnly(names.output)
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

configurations.testImplementation { extendsFrom(shipped) }

tasks.test {
    useJUnitPlatform()
}

// As it ships: this module's jar and the others, for engine-jvm to put into a folder of their own.
val bundle by tasks.registering(Sync::class) {
    from(tasks.jar, shipped)
    into(layout.buildDirectory.dir("bundle"))
}
configurations.create("bundled") { isCanBeResolved = false }
artifacts.add("bundled", layout.buildDirectory.dir("bundle")) { builtBy(bundle) }
