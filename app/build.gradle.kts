plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("com.chaquo.python")
}

android {
    namespace = "app.keyport.ide"
    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            all { it.systemProperty("roborazzi.test.record", "true"); it.systemProperty("robolectric.graphicsMode", "NATIVE") }
        }
    }
    compileSdk = 35

    defaultConfig {
        applicationId = "app.keyport.ide"
        // The overlay-IME guard is only reachable through the pane's InputConnection, so it is covered by an instrumented
        // test (src/androidTest) rather than a device row: the harness cannot address the soft keyboard, and the
        // uiautomator dump carries the app window only.
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        minSdk = 26
        targetSdk = 35
        // CI stamps every build with a higher versionCode (the repo run number on top of the 42 already
        // installed on users' phones) so an in-place upgrade is always accepted; local builds keep 42.
        versionCode = 42 + (System.getenv("GITHUB_RUN_NUMBER")?.toIntOrNull() ?: 0)
        versionName = "0.29.1"
        ndk {
            abiFilters += listOf("arm64-v8a", "armeabi-v7a", "x86_64")
        }
    }

    // CI restores a private keystore from the KEYSTORE_BASE64 secret into app/keyport-ci.jks.
    // Without it (local builds, forks) the normal Android debug key is used.
    fun env(n: String): String? = System.getenv(n)?.takeIf { it.isNotBlank() }
    val releaseKs = file("keyport-ci.jks")
    signingConfigs {
        if (releaseKs.exists()) {
            getByName("debug") {
                storeFile = releaseKs
                storePassword = env("KEYSTORE_PASSWORD") ?: "android"
                keyAlias = env("KEY_ALIAS") ?: "keyport"
                keyPassword = env("KEY_PASSWORD") ?: env("KEYSTORE_PASSWORD") ?: "android"
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            // Same stable key as the debug build when CI supplied it, so the release APK installs and upgrades in place.
            if (releaseKs.exists()) signingConfig = signingConfigs.getByName("debug")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
    buildFeatures {
        compose = true
    }
}

chaquopy {
    defaultConfig {
        version = "3.11"
        pip {
            install("jedi==0.19.2")
            install("pyflakes")
            // ujson has no Android wheel: install pylsp without deps and list them (pylsp falls back to stdlib json).
            options("--no-deps")
            install("parso")
            install("importlib_metadata==8.5.0")
            install("zipp==3.21.0")
            install("typing_extensions")
            install("pluggy")
            install("python-lsp-jsonrpc")
            install("docstring-to-markdown")
            install("pycodestyle")
            install("autopep8")
            install("python-lsp-server")
        }
    }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2024.10.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.core:core-ktx:1.13.1")

    // Sora Editor (LGPL-2.1), used as a library
    implementation(platform("io.github.rosemoe:editor-bom:0.24.4"))
    implementation(project(":sora-editor"))
    implementation("io.github.rosemoe:language-textmate")
    implementation("com.github.termux.termux-app:terminal-view:v0.118.1")
    implementation("com.github.mwiede:jsch:2.28.8")

    androidTestImplementation("junit:junit:4.13.2")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test:core:1.6.1")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")

    testImplementation("junit:junit:4.13.2")
    // JVM screenshot tests (no emulator): see docs/DEV_LOOP.md
    testImplementation("org.robolectric:robolectric:4.14.1")
    testImplementation("androidx.test:core:1.6.1")
    testImplementation("io.github.takahirom.roborazzi:roborazzi:1.32.0")
    testImplementation("io.github.takahirom.roborazzi:roborazzi-compose:1.32.0")
    testImplementation("androidx.compose.ui:ui-test-junit4")
    // ui-test-manifest used to be here: it declares androidx.activity.ComponentActivity for the Compose test rule, and
    // it is debug-only, so the release variant's unit tests could not resolve the activity (25 failures, report
    // 2026-12-27-524622f7 row 77). The activity is declared in app/src/main/AndroidManifest.xml for both variants now,
    // and keeping this dependency as well is a manifest-merge conflict (exported=true vs our exported=false).
}

// language-textmate depends on the published editor artifact; use the vendored fork instead.
configurations.all {
    resolutionStrategy.dependencySubstitution {
        substitute(module("io.github.rosemoe:editor")).using(project(":sora-editor"))
    }
}
