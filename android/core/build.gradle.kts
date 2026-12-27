import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.kotlin.jvm)
    alias(libs.plugins.kotlin.serialization)
}

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}
kotlin { compilerOptions { jvmTarget = JvmTarget.JVM_17 } }

dependencies {
    api(libs.serialization.json)
    testImplementation(libs.junit)
}

tasks.test {
    // The recordings of the Swift engine: both engines must play them the same way.
    val golden = rootDir.resolve("../Packages/AmerikanoCore/Golden")
    inputs.dir(golden)
    inputs.file(rootDir.resolve("../tests/online/documents.txt"))
    systemProperty("golden", golden.path)
}
