allprojects {
    repositories {
        google()
        mavenCentral()
        // The TorrServer AAR (com.local:torrentserver), as the app's own android/build.gradle.kts reads it.
        maven {
            url = uri(File(rootProject.projectDir, "../../android/repo"))
        }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
