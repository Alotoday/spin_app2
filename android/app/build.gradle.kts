import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Upload key for Google Play. Must stay the same key as the version already on Play.
// The file is optional so that debug builds work on any machine; a release build
// without it stops with a clear message (see verifyReleaseSigning below).
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}
val hasReleaseKey = keystorePropertiesFile.exists() && keystoreProperties.getProperty("storeFile") != null

android {
    namespace = "com.alotoday.luckyround"
    compileSdk = 36
    ndkVersion = "28.0.13004108"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.alotoday.luckyround"
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (hasReleaseKey) {
                signingConfig = signingConfigs.getByName("release")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

flutter {
    source = "../.."
}

// ---------------------------------------------------------------------------
// Release guards. Run before every release build (APK or App Bundle).
//
// config/app_release.json must contain the real Rewarded and Interstitial ad unit
// ids of the AdMob publisher declared in AndroidManifest.xml, and a privacy policy
// URL. Debug builds never read these ids (they use Google's test ads).
//
// For a local test build only, pass the Gradle property allowTestAdUnits=true
// (flutter build ... --android-project-arg=allowTestAdUnits=true) to accept
// Google test ids and a missing privacy URL. Never upload such a build.
// ---------------------------------------------------------------------------
val verifyReleaseConfig by tasks.registering {
    group = "verification"
    description = "Checks config/app_release.json before a release build."
    val configFile = rootProject.file("../config/app_release.json")
    val manifestFile = file("src/main/AndroidManifest.xml")
    val allowTest = (project.findProperty("allowTestAdUnits") as String?) == "true"
    inputs.file(configFile)
    inputs.file(manifestFile)
    doLast {
        val unitRe = Regex("^ca-app-pub-(\\d{16})/\\d{10}$")
        val appIdMatch = Regex("ca-app-pub-(\\d{16})~\\d{10}").find(manifestFile.readText())
            ?: throw GradleException("AdMob App ID not found in AndroidManifest.xml")
        val publisher = appIdMatch.groupValues[1]
        val testPublisher = "3940256099942544"

        @Suppress("UNCHECKED_CAST")
        val cfg = groovy.json.JsonSlurper().parse(configFile) as Map<String, Any?>
        val errors = mutableListOf<String>()

        fun checkUnit(key: String, required: Boolean) {
            val v = (cfg[key] as? String)?.trim().orEmpty()
            if (v.isEmpty()) {
                if (required) errors += "$key is empty"
                return
            }
            val m = unitRe.matchEntire(v)
            when {
                m == null -> errors += "$key must look like ca-app-pub-XXXXXXXXXXXXXXXX/YYYYYYYYYY (got \"$v\")"
                m.groupValues[1] == testPublisher && !allowTest -> errors += "$key is a Google TEST ad unit"
                m.groupValues[1] != publisher && m.groupValues[1] != testPublisher ->
                    errors += "$key belongs to publisher ${m.groupValues[1]}, but the app's AdMob App ID is publisher $publisher"
            }
        }
        checkUnit("admob_rewarded_android", required = true)
        checkUnit("admob_interstitial_android", required = true)
        checkUnit("admob_app_open_android", required = false)

        val privacy = (cfg["privacy_policy_url"] as? String)?.trim().orEmpty()
        if (!privacy.startsWith("https://") && !allowTest) {
            errors += "privacy_policy_url must be an https:// link (Play requires a privacy policy)"
        }

        if (errors.isNotEmpty()) {
            throw GradleException(
                "\n\nRelease build stopped: config/app_release.json is not ready.\n  - " +
                    errors.joinToString("\n  - ") +
                    "\n\nFill in the real AdMob ad unit ids (AdMob > Apps > LuckyRound > Ad units) and the" +
                    "\nprivacy policy link, then build again. Debug builds are not affected.\n"
            )
        }
        if (allowTest) {
            logger.warn("WARNING: allowTestAdUnits=true — this release build is for local testing only. Do not upload it.")
        }
    }
}

val verifyReleaseSigning by tasks.registering {
    group = "verification"
    description = "Fails a release build that would not be signed with the Play upload key."
    doLast {
        if (!hasReleaseKey) {
            throw GradleException(
                "\n\nRelease build stopped: android/key.properties is missing. A Play update must be signed" +
                    "\nwith the same upload key as the version already on Google Play.\n"
            )
        }
    }
}

tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(verifyReleaseConfig, verifyReleaseSigning)
}
