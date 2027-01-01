allprojects {
    repositories {
        google()
        mavenCentral()
        // Solo per i controller degli Shield di NVIDIA, usati dal motore di Moonlight.
        maven("https://jitpack.io") { content { includeGroup("com.github.cgutman") } }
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
