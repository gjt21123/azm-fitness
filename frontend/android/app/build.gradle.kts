import java.io.FileInputStream
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// S21P (S19-F13): release signing without secrets in Git. The upload key comes from
// `android/key.properties` (gitignored; see `key.properties.example`) or, when that file is absent, from the
// AZM_UPLOAD_* environment variables the release workflow sets. A release build without a complete key fails
// in `azmCheckReleaseSigning`; it is never signed with the debug key unless AZM_ALLOW_DEBUG_SIGNED_RELEASE=true
// asks for a local or CI verification APK, and an app bundle (the Play artifact) always needs the upload key.
// docs/runbooks/RELEASE_ANDROID.md.
val keystoreProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) {
        FileInputStream(file).use { load(it) }
    }
}

fun uploadSetting(property: String, environment: String): String? =
    (keystoreProperties.getProperty(property) ?: System.getenv(environment))?.trim()?.takeIf { it.isNotEmpty() }

val uploadStoreFile = uploadSetting("storeFile", "AZM_UPLOAD_KEYSTORE")?.let { rootProject.file(it) }
val uploadStorePassword = uploadSetting("storePassword", "AZM_UPLOAD_KEYSTORE_PASSWORD")
val uploadKeyAlias = uploadSetting("keyAlias", "AZM_UPLOAD_KEY_ALIAS")
val uploadKeyPassword = uploadSetting("keyPassword", "AZM_UPLOAD_KEY_PASSWORD")

val uploadKeyProblems = buildList {
    if (uploadStoreFile == null) add("storeFile / AZM_UPLOAD_KEYSTORE is not set")
    else if (!uploadStoreFile.isFile) add("the keystore ${uploadStoreFile.path} does not exist")
    if (uploadStorePassword == null) add("storePassword / AZM_UPLOAD_KEYSTORE_PASSWORD is not set")
    if (uploadKeyAlias == null) add("keyAlias / AZM_UPLOAD_KEY_ALIAS is not set")
    if (uploadKeyPassword == null) add("keyPassword / AZM_UPLOAD_KEY_PASSWORD is not set")
}
val hasUploadKey = uploadKeyProblems.isEmpty()
val allowDebugSignedRelease = System.getenv("AZM_ALLOW_DEBUG_SIGNED_RELEASE") == "true"

val missingUploadKeyMessage = buildString {
    appendLine("AZM release signing: no usable upload key, so this release build stops instead of signing with the debug key.")
    uploadKeyProblems.forEach { appendLine("  - $it") }
    appendLine("Provide frontend/android/key.properties (copy key.properties.example) or the environment variables")
    appendLine("AZM_UPLOAD_KEYSTORE, AZM_UPLOAD_KEYSTORE_PASSWORD, AZM_UPLOAD_KEY_ALIAS and AZM_UPLOAD_KEY_PASSWORD.")
    appendLine("A verification APK that is never distributed may be debug-signed with AZM_ALLOW_DEBUG_SIGNED_RELEASE=true;")
    append("an app bundle never is. See docs/runbooks/RELEASE_ANDROID.md.")
}

// HC1 (RFC-0006 §C.2, §H.3): the hosted privacy-policy URL that Health Connect's rationale entry opens. It is
// the same `--dart-define` the Dart flag reads (AZM_PRIVACY_POLICY_URL, which Flutter hands Gradle base64-encoded
// in `dart-defines`), so the two can never disagree. Anything but an https:// URL becomes "": the rationale
// activity then opens nothing, and a release build keeps the Health Connect flag off (AppConfig.resolve).
val dartDefines: Map<String, String> =
    (project.findProperty("dart-defines") as String?)
        ?.split(",")
        ?.mapNotNull { encoded -> runCatching { String(Base64.getDecoder().decode(encoded)) }.getOrNull() }
        ?.mapNotNull { define ->
            val split = define.indexOf('=')
            if (split <= 0) null else define.substring(0, split) to define.substring(split + 1)
        }
        ?.toMap()
        ?: emptyMap()
val privacyPolicyUrl = dartDefines["AZM_PRIVACY_POLICY_URL"]?.trim()?.takeIf { it.startsWith("https://") } ?: ""

android {
    namespace = "com.azm.fit"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // SR6/RFC-0002: `flutter_local_notifications` needs core library
        // desugaring for its scheduled notifications on older Android.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.azm.fit"
        // HC1 (RFC-0006 Q-8, D-047): Health Connect's Jetpack client needs API 26, so AZM raises Flutter's
        // default 24. Drops Android 7.x only; no AZM build was published before (docs/architecture/OVERVIEW.md).
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        resValue("string", "azm_privacy_policy_url", privacyPolicyUrl)
    }

    buildFeatures {
        // The privacy-policy URL above is a generated resource value.
        resValues = true
    }

    testOptions {
        // HC1: the Health Connect mapping tests run on the JVM (`testDebugUnitTest`).
        unitTests.isReturnDefaultValues = true
    }

    signingConfigs {
        if (hasUploadKey) {
            create("upload") {
                storeFile = uploadStoreFile
                storePassword = uploadStorePassword
                keyAlias = uploadKeyAlias
                keyPassword = uploadKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = when {
                hasUploadKey -> signingConfigs.getByName("upload")
                allowDebugSignedRelease -> signingConfigs.getByName("debug")
                // No signing config: azmCheckReleaseSigning stops the build before anything is packaged.
                else -> null
            }
        }
    }
}

// `flutter build appbundle` asks Gradle for `bundleRelease`; the debug-signing allowance never covers a bundle.
val bundleRequested = gradle.startParameter.taskNames.any { it.substringAfterLast(':').startsWith("bundle") }
val releaseSigningProblem = when {
    hasUploadKey -> null
    allowDebugSignedRelease && !bundleRequested -> null
    else -> missingUploadKeyMessage
}
val debugSignedReleaseWarning = if (hasUploadKey) null else
    "AZM release signing: AZM_ALLOW_DEBUG_SIGNED_RELEASE=true, so this release APK is debug-signed. Never distribute it."

val azmCheckReleaseSigning = tasks.register("azmCheckReleaseSigning") {
    group = "verification"
    description = "Fails a release build that has no upload key (S21P, docs/runbooks/RELEASE_ANDROID.md)."
    val problem = releaseSigningProblem
    val warning = debugSignedReleaseWarning
    doLast {
        if (problem != null) throw GradleException(problem)
        if (warning != null) logger.warn(warning)
    }
}

// `preReleaseBuild` is the first task of the release variant, so the check stops the build before packaging.
tasks.matching { it.name == "preReleaseBuild" }.configureEach { dependsOn(azmCheckReleaseSigning) }

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // SR6: the desugaring library the plugin's README pins.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // HC1 (RFC-0006 §J, Q-1): the stable Jetpack Health Connect client (Apache 2.0) and the coroutine library
    // the channel runs its calls on (Apache 2.0), pinned to the version the client brings.
    implementation("androidx.health.connect:connect-client:1.1.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.7.3")
    // JVM tests only, never shipped: FakeHealthConnectClient (alpha, RFC-0006 §J).
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.7.3")
    testImplementation("androidx.health.connect:connect-testing:1.0.0-alpha03")
}
