import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Signing of release builds (docs/guvenlik.md > Yukleme anahtari). The upload key is described by a
// properties file outside the repository; -PdebugSigning=true signs a build that is only measured.
val debugSigning = providers.gradleProperty("debugSigning").orNull == "true"
val uploadKeyFields = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")

/** This checkout, the main one and every other worktree of the same repository. */
fun checkouts(): List<File> {
    val here = rootProject.projectDir.parentFile.parentFile
    val git = here.resolve(".git") // a folder, or in a worktree a file with "gitdir: <path>"
    val common = if (git.isFile) {
        here.resolve(git.readText().removePrefix("gitdir:").trim()).normalize().parentFile.parentFile
    } else {
        git
    }
    val worktrees = common.resolve("worktrees").listFiles().orEmpty()
        .filter { it.resolve("gitdir").isFile }
        .map { it.resolve(it.resolve("gitdir").readText().trim()).normalize().parentFile }
    return (listOf(here, common.parentFile) + worktrees).map { it.canonicalFile }
}

/** Reads the upload key, or throws with a reason; never puts a value of the file into a message. */
fun readUploadKey(): Map<String, String> {
    val variable = "STOCKGAME_KEY_PROPERTIES"
    val path = System.getenv(variable)
    if (path.isNullOrBlank()) {
        throw GradleException(
            "$variable ayarli degil: yayin paketi yukleme anahtariyla imzalanir. " +
                "Anahtarin .properties dosyasinin tam yolunu bu degiskene yaz " +
                "(docs/guvenlik.md > Yukleme anahtari). " +
                "Yalniz olcum icin derliyorsan -PdebugSigning=true ekle.",
        )
    }
    val file = File(path)
    if (!file.isAbsolute || !file.isFile) {
        throw GradleException("$variable bir dosyanin tam yolu olmali; bulunamadi: $path")
    }
    val values = Properties()
    try {
        // Notepad and PowerShell may start the file with a byte order mark
        values.load(file.readText().removePrefix("\uFEFF").reader())
    } catch (_: IllegalArgumentException) {
        throw GradleException("$path okunamadi: yollarda \\ yerine / kullan, paroladaki her \\ isaretini iki kez yaz.")
    }
    val missing = uploadKeyFields.filter { values.getProperty(it).isNullOrBlank() }
    if (missing.isNotEmpty()) {
        throw GradleException("$path icinde eksik: ${missing.joinToString()}")
    }
    val store = file.absoluteFile.parentFile.resolve(values.getProperty("storeFile"))
    if (!store.isFile) {
        throw GradleException("$path icindeki storeFile bulunamadi. Yolda \\ yerine / kullan.")
    }
    val inside = checkouts().firstOrNull { checkout ->
        listOf(file, store).any { it.canonicalFile.startsWith(checkout) }
    }
    if (inside != null) {
        throw GradleException("Yukleme anahtari ve $variable dosyasi deponun disinda durmali; icinde: $inside")
    }
    return uploadKeyFields.associateWith { values.getProperty(it) } + ("storeFile" to store.path)
}

val uploadKey = if (debugSigning) null else runCatching { readUploadKey() }

// Debug builds need no key, so a missing one stops only the tasks that make a release.
gradle.taskGraph.whenReady {
    val makesRelease = allTasks.any {
        it.project == project &&
            it.name in listOf("assembleRelease", "bundleRelease", "packageRelease", "packageReleaseBundle")
    }
    if (makesRelease) uploadKey?.getOrThrow()
}

android {
    namespace = "io.github.erenbag.stockgame"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "io.github.erenbag.stockgame"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        uploadKey?.getOrNull()?.let { key ->
            create("upload") {
                storeFile = File(key.getValue("storeFile"))
                storePassword = key.getValue("storePassword")
                keyAlias = key.getValue("keyAlias")
                keyPassword = key.getValue("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = when {
                debugSigning -> signingConfigs.getByName("debug")
                else -> signingConfigs.findByName("upload")
            }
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
