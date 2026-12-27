allprojects {
    repositories {
        google()
        mavenCentral()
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

// audio_session 0.2.4 solo aplica el plugin de Kotlin cuando AGP < 9, pero este
// proyecto usa Flutter 3.50.4 con AGP 9 y android.builtInKotlin=false; sin esto
// falta AudioSessionPlugin al compilar. Revisar al actualizar audio_session.
subprojects {
    if (name == "audio_session") {
        val audioSessionProject = this
        plugins.withId("com.android.library") {
            audioSessionProject.pluginManager.apply("org.jetbrains.kotlin.android")
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
