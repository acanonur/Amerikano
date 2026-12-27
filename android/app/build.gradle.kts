import org.jetbrains.kotlin.gradle.tasks.KotlinJvmCompile
import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.google.services) apply false
}

// Online play needs the Firebase file of the owner (docs/RELEASE.md). Without it the app is complete, but offline only.
if (file("google-services.json").exists()) apply(plugin = libs.plugins.google.services.get().pluginId)

// The upload key for Google Play. Never in the repository; without it a release build is not signed.
val keystore = Properties().apply { rootProject.file("keystore.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) } }

android {
    namespace = "com.amerikano.kut"
    compileSdk { version = release(37) { minorApiLevel = 1 } }

    defaultConfig {
        applicationId = "com.amerikano.kut"
        minSdk = 24
        targetSdk = 36
        // Google Play accepts every number only once: the next upload needs a higher one (release-android.yml counts by itself).
        versionCode = providers.gradleProperty("versionCode").getOrElse("1").toInt()
        versionName = providers.gradleProperty("versionName").getOrElse("1.0")
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    androidResources { localeFilters += listOf("tr", "en") }

    signingConfigs {
        if (keystore.isNotEmpty()) create("release") {
            storeFile = rootProject.file(keystore.getProperty("storeFile"))
            storePassword = keystore.getProperty("storePassword")
            keyAlias = keystore.getProperty("keyAlias")
            keyPassword = keystore.getProperty("keyPassword")
        }
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // -PdebugSigned: only for the test on an emulator (Tools/android_smoke.py). Google Play would refuse such a file.
            signingConfig = signingConfigs.findByName(if (providers.gradleProperty("debugSigned").isPresent) "debug" else "release")
        }
    }
    // -Ptogether: only for Tools/android_together.py, where two phones play online against an emulator of Firebase.
    if (providers.gradleProperty("together").isPresent) sourceSets.getByName("release") {
        manifest.srcFile("src/together/AndroidManifest.xml")
        kotlin.directories += "src/together/kotlin"
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    packaging { resources.excludes += setOf("/META-INF/{AL2.0,LGPL2.1}", "/META-INF/*.version", "DebugProbesKt.bin") }
    lint {
        abortOnError = true
        checkDependencies = true
        disable += setOf("GradleDependency", "NewerVersionAvailable", "AndroidGradlePluginVersion")
    }
    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            all {
                it.maxHeapSize = "3g"
                it.maxParallelForks = 3
                it.systemProperty("robolectric.pixelCopyRenderMode", "hardware")
                it.inputs.property("scenes", System.getenv("SCENES") ?: "")
            }
        }
    }
}

dependencies {
    implementation(project(":core"))
    implementation(libs.coroutines.android)
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.foundation)
    implementation(libs.activity.compose)
    implementation(libs.lifecycle.runtime.compose)
    implementation(libs.core.ktx)
    implementation(libs.core.splashscreen)

    // Online play
    implementation(platform(libs.firebase.bom))
    implementation(libs.firebase.auth)
    implementation(libs.firebase.firestore)
    implementation(libs.coroutines.play)
    implementation(libs.credentials)
    implementation(libs.credentials.play)
    implementation(libs.googleid)

    testImplementation(libs.junit)
    testImplementation(libs.robolectric)
    testImplementation(libs.androidx.test.ext)
    testImplementation(libs.coroutines.test)
    testImplementation(platform(libs.compose.bom))
    testImplementation(libs.compose.test.junit4)
    debugImplementation(libs.compose.test.manifest)

    androidTestImplementation(platform(libs.compose.bom))
    androidTestImplementation(libs.compose.test.junit4)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext)
}

// This app's online code as a plain Java program: the other phone for the iPhone app in Tools/ios_together.py (see OtherPhone.kt).
tasks.register<Jar>("otherPhone") {
    notCompatibleWithConfigurationCache("the libraries are unpacked while it runs")
    val heavy = setOf("org.robolectric", "org.conscrypt", "org.bouncycastle", "com.ibm.icu")
    val libraries = configurations["debugUnitTestRuntimeClasspath"].incoming.artifactView {
        attributes { attribute(Attribute.of("artifactType", String::class.java), "android-classes-jar") }
        componentFilter { (it as? ModuleComponentIdentifier)?.group !in heavy }
    }.files
    from(listOf("compileDebugKotlin", "compileDebugUnitTestKotlin").map { name -> tasks.named<KotlinJvmCompile>(name).flatMap { it.destinationDirectory } })
    from((libraries + files(androidComponents.sdkComponents.bootClasspath)).elements.map { jars -> jars.map { zipTree(it) } })
    exclude("META-INF/*.SF", "META-INF/*.RSA", "META-INF/*.DSA", "META-INF/versions/**")
    duplicatesStrategy = DuplicatesStrategy.EXCLUDE
    isZip64 = true
    archiveFileName = "other-phone.jar"
    destinationDirectory = layout.buildDirectory.dir("other-phone")
    manifest { attributes("Main-Class" to "com.amerikano.kut.OtherPhoneKt") }
}
