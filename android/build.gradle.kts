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
    // Manche Plugins (z.B. onnxruntime) kompilieren gegen ein älteres compileSdk
    // als ihre AndroidX-Abhängigkeiten verlangen (Fragment 1.7 / Window 1.2 →
    // SDK 34+). Hebe Android-Library-Subprojekte unter 34 auf App-Niveau (36) an.
    // Muss VOR evaluationDependsOn registriert werden (sonst „already evaluated").
    afterEvaluate {
        if (project.plugins.hasPlugin("com.android.library") ||
            project.plugins.hasPlugin("com.android.application")
        ) {
            project.extensions.configure<com.android.build.gradle.BaseExtension>("android") {
                val current = compileSdkVersion
                    ?.substringAfter("android-")
                    ?.toIntOrNull() ?: 0
                if (current < 34) {
                    compileSdkVersion(36)
                }
            }
        }
    }
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
