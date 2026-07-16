plugins {
    alias(libs.plugins.kotlin.multiplatform)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.jetbrains.compose)
    id("androidx.room")
    id("com.google.devtools.ksp")
}

compose.resources {
    publicResClass = true
    generateResClass = always
}


kotlin {
    val xcfName = "sharedKit"

    iosArm64 {
        binaries.framework {
            baseName = xcfName
        }
    }

    iosSimulatorArm64 {
        binaries.framework {
            baseName = xcfName
        }
    }

    sourceSets {
        commonMain {
            dependencies {
                implementation(libs.kotlin.stdlib)
                implementation(libs.compose.runtime.multiplatform)
                implementation(libs.compose.foundation.multiplatform)
                implementation(libs.compose.material3.multiplatform)
                implementation(libs.navigationevent)
                implementation(libs.navigationevent.compose)
                implementation(libs.androidx.room.runtime)
                implementation(libs.components.resources)
                implementation(libs.androidx.sqlite.bundled)
                implementation(libs.logging)
                implementation(libs.kotlinx.datetime)
                implementation(libs.androidx.lifecycle.viewmodel)
                implementation(libs.lifecycle.runtime.compose)
            }
        }

        commonTest {
            dependencies {
                implementation(libs.kotlin.test)
            }
        }

        iosMain {
            dependencies {}
        }
    }

}

dependencies {
    add("kspIosSimulatorArm64", libs.androidx.room.compiler)
    add("kspIosArm64", libs.androidx.room.compiler)
}

room {
    schemaDirectory("$projectDir/schemas")
}
