allprojects {
    repositories {
        google()
        mavenCentral()
        // Amazon Chime SDK is published to Maven Central; no extra repo needed.
        // If a snapshot/pre-release is required, add:
        // maven { url = uri("https://aws.oss.sonatype.org/content/repositories/snapshots/") }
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
