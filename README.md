# Vynl

**Vynl** is an independent, privacy-first, open-source Android music player crafted by **Vyxorix** with Flutter.

> [!NOTE]
> **Experimental Design-Testing Stage**: Vynl is currently in **Phase 11 (Platform Integrations & Release Preparation)** inside its temporary experimental repository (`Vyxorix/Vynl-test`) while visual design is finalized before migrating to the permanent repository (`https://github.com/Vyxorix/Vynl`). See [RELEASE_READINESS.md](RELEASE_READINESS.md) for the full audit and production migration guide.

---

## Core Principles

- **Privacy-first**: No accounts, no tracking, no analytics, no crash-reporting SDKs, and no ads. See [PRIVACY.md](PRIVACY.md).
- **No Discovery / No Recommendations**: Vynl intentionally excludes algorithmic recommendation feeds, trending tabs, and auto-generated radio. **Home** is solely for your own music and local activity; **Search** queries only local music and sources you explicitly enable.
- **Analog Precision Design**: Clean editorial typography, AMOLED true-black support, and restrained geometry designed specifically for Vynl. See [DESIGN.md](DESIGN.md).
- **Free Software (`GPL-3.0-only`)**: Source code is licensed under GNU GPL v3.0 ([LICENSE](LICENSE)), with brand marks reserved under [TRADEMARK.md](TRADEMARK.md).

## Project Identity

| Property | Value |
| --- | --- |
| Application Name | Vynl |
| Android `applicationId` | `com.vyxorix.vynl` |
| Framework | Flutter (Dart) |
| Primary Target | Android (`minSdk >= 24`) |
| License | `GPL-3.0-only` |
| Developer | Vyxorix |
| Permanent Target Repository | `https://github.com/Vyxorix/Vynl` |
| Current Experimental Repository | `https://github.com/Vyxorix/Vynl-test` |

## Documentation Index

- [AGENTS.md](AGENTS.md) — Permanent rules for coding agents and strict scope boundaries
- [SKILLS.md](SKILLS.md) — Modular agent skills index (`.agents/skills/`)
- [DESIGN.md](DESIGN.md) — Vynl visual identity, color tokens, typography, and layout rules
- [ARCHITECTURE.md](ARCHITECTURE.md) — Flutter modularity, Riverpod/SQLite/`just_audio` stack, and Android boundaries
- [PROVIDERS.md](PROVIDERS.md) — Community guide for implementing compatible `MusicSourceProvider` plugins
- [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) — Accurate direct dependency & service license notices
- [RELEASE_READINESS.md](RELEASE_READINESS.md) — Phase 11 audit, known limitations, draft release notes & signing migration guide
- [ROADMAP.md](ROADMAP.md) — Phased implementation tracker
- [PRIVACY.md](PRIVACY.md) — Privacy commitments and external service ledger
- [CONTRIBUTING.md](CONTRIBUTING.md) — Contribution guidelines and verification checks
- [TRADEMARK.md](TRADEMARK.md) — Trademark policy for Vynl and Vyxorix marks
- [LICENSE](LICENSE) — Full GNU GPL v3.0 license text

---

## Testing Experimental APKs (Temporary CI/CD)

You do **not** need Flutter, the Android SDK, Java, or Gradle installed locally to test builds on your Android device. GitHub Actions automatically builds and signs a genuine release-mode APK on every push to `main` (and via manual `workflow_dispatch`).

### How Temporary Ephemeral Signing Works

1. On every CI run, the runner generates a **brand-new ephemeral Android keystore** with random passwords and key alias inside temporary runner storage (outside the repository workspace).
2. `flutter build apk --release` compiles an R8-optimized release APK signed with that one-time key.
3. All temporary keystore material is permanently deleted at the end of the job—no keys or passwords are ever committed or uploaded.

### How to Download & Install Each APK

1. Open the repository's **Actions** tab on GitHub and click the **Android Experimental APK** workflow.
2. Open the latest completed workflow run on `main`.
3. Under **Artifacts**, download `vynl-android-experimental-b<build>-<sha>`.
4. Extract the `.zip` archive on your phone and open the `.apk` file to install it.

> [!IMPORTANT]
> **Uninstall the previous APK before installing a newer build.**  
> Because every experimental CI run generates a fresh ephemeral signing certificate, Android will reject an in-place upgrade over an earlier build with an app-not-installed / signature mismatch error. Always uninstall the previous experimental Vynl APK first.

### Artifact Retention & Future Migration

- **Retention**: Experimental APK artifacts are retained for **14 days** on GitHub Actions. No GitHub Releases or public distribution tags are published during this stage.
- **Permanent Migration**: When Vynl's design is finalized and moves to `https://github.com/Vyxorix/Vynl`, this temporary workflow will be replaced with a persistent production keystore stored in encrypted GitHub Actions Secrets, stable release signing allowing seamless upgrades, formal semantic versioning, and optional public GitHub Releases.
