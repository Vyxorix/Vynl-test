---
name: android-development
description: Configure and maintain Vynl's Android Gradle Kotlin DSL, manifest, permissions, R8 optimization, and native Android boundaries.
---

# Android Development Skill

Use this skill whenever touching `android/` files, `AndroidManifest.xml`, Kotlin classes, ProGuard/R8 rules, or native Android permissions and services.

## Responsibilities

- Maintain clean Gradle Kotlin DSL scripts (`android/settings.gradle.kts`, `android/build.gradle.kts`, `android/app/build.gradle.kts`).
- Preserve the stable Android identity (`applicationId = "com.vyxorix.vynl"`, `namespace = "com.vyxorix.vynl"`) and Java 17 toolchain alignment.
- Enforce minimal Android permissions in `AndroidManifest.xml` and clean R8/ProGuard shrinking on release builds.
- Keep signing configuration decoupled so CI injects temporary credentials cleanly without committing secrets.

## Required Workflow

1. Review `ARCHITECTURE.md` Section 9 (Android Integration Boundaries) and `PRIVACY.md` before modifying Android config or permissions.
2. Check Gradle / AGP / Kotlin compatibility with the documented Flutter SDK channel before bumping build versions.
3. Verify release builds compile with R8 minification (`isMinifyEnabled = true`) and resource shrinking (`isShrinkResources = true`).
4. Update `android/app/proguard-rules.pro` if any future plugin or platform channel requires keep rules.

## Engineering Standards

- **Kotlin DSL only**: Never reintroduce legacy Groovy `.gradle` build files.
- **SDK alignment**: Derive `compileSdk`, `targetSdk`, and `ndkVersion` from `flutter.*` properties, and enforce `minSdk = maxOf(flutter.minSdkVersion, 24)`.
- **Least-privilege manifest**: Add permissions only in the milestone that actually uses them (`READ_MEDIA_AUDIO`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, etc.), never speculatively in advance.
- **Signing hygiene**: Read release signing values from environment variables (`VYNL_SIGNING_*`) or gitignored local `android/key.properties`; never fall back silently to debug signing for release verification, and never commit keystores.
- **Launcher & Splash resources**: Provide fallback PNG densities (`mdpi`–`xxxhdpi`) alongside adaptive vector icons (`mipmap-anydpi-v26`) since `minSdk` is `24` (Android 7.0).

## Common Mistakes to Avoid

- Committing `key.properties`, `*.jks`, `*.keystore`, or `local.properties`.
- Declaring `INTERNET`, `READ_EXTERNAL_STORAGE`, or `POST_NOTIFICATIONS` before the feature milestone requiring them.
- Breaking R8 release compilation because debug builds skipped shrinking.
- Mismatching `package` in `MainActivity.kt` with `applicationId` / `namespace`.

## Testing and Verification Requirements

- Verify `flutter build apk --release` succeeds via GitHub Actions whenever `android/` changes.
- Verify `apksigner` confirms the resulting APK is properly signed and `aapt2` confirms release mode (not `debuggable`) and package ID `com.vyxorix.vynl`.

## Project-Specific Constraints

- **Temporary Experimental Signing**: Do not bake permanent production keystore references or Google Play / F-Droid publishing metadata into Gradle while in Experimental Development Mode.
- **No Native Trackers**: Reject any Gradle dependency bundling closed-source SDKs, Crashlytics, Play Services Ads, or analytics agents.
