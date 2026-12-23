# SKILLS.md — Vynl Agent Skills Index

This file indexes Vynl's specialized engineering skills. Detailed instructions live inside each skill's dedicated `SKILL.md` file—do not duplicate full guidelines here.

## How Agents Must Access Skills

Do **not** assume your agent environment (such as Antigravity or CLI coding tools) automatically loads `.agents/skills/`.

1. Check the index table below before starting specialized work.
2. Read the matching `.agents/skills/<skill-name>/SKILL.md` file explicitly using your file-reading tool.
3. Follow all workflows, constraints, and verification steps in that skill, alongside global rules in [AGENTS.md](AGENTS.md).
4. Never claim you followed a skill unless you actually read and applied it during the session.
5. Update the relevant `SKILL.md` (and this index if needed) whenever architecture or workflows evolve. Never install external third-party skills without inspecting their contents and licensing first.

## Skill Index

| Skill Name | Purpose | When to Activate | File Location | Relevant Project Phases |
| --- | --- | --- | --- | --- |
| `flutter-development` | Modular Dart/Flutter architecture, Riverpod patterns, lints, and widget performance | Creating or editing Dart/Flutter modules, widgets, providers, or `pubspec.yaml` | [.agents/skills/flutter-development/SKILL.md](.agents/skills/flutter-development/SKILL.md) | All phases (0–6) |
| `ui-ux-design` | Enforcing Vynl's Analog Precision aesthetic, themes, typography, and no-discovery UX | Designing screens, theme tokens, layout shells, navigation, or animations | [.agents/skills/ui-ux-design/SKILL.md](.agents/skills/ui-ux-design/SKILL.md) | Phases 0, 1, 4, 5, 6 |
| `android-development` | Gradle Kotlin DSL, Android SDK targets, permissions, ProGuard/R8, and native bridge rules | Editing `android/` files, `AndroidManifest.xml`, Kotlin code, or signing config | [.agents/skills/android-development/SKILL.md](.agents/skills/android-development/SKILL.md) | Phases 0, 2, 3, 6 |
| `audio-playback` | `just_audio` + `audio_service` playback engine, MediaSession, audio focus, and queues | Implementing or debugging audio playback, background service, notifications, or queue logic | [.agents/skills/audio-playback/SKILL.md](.agents/skills/audio-playback/SKILL.md) | Phases 3, 4, 5, 6 |
| `database-management` | Drift (SQLite) schema, migrations, indexing, and local-only persistence | Designing tables, DAOs, migrations, caching, or listening-history queries | [.agents/skills/database-management/SKILL.md](.agents/skills/database-management/SKILL.md) | Phases 2, 4, 5, 6 |
| `testing` | Unit, widget, integration, and CI test coverage without fake production stubs | Writing or updating tests, mocks/fakes in `test/`, or fixing CI test failures | [.agents/skills/testing/SKILL.md](.agents/skills/testing/SKILL.md) | All phases (0–6) |
| `ci-cd` | Temporary ephemeral APK CI builds, artifact verification, and future migration readiness | Modifying `.github/workflows/`, Gradle signing hooks, or build verification scripts | [.agents/skills/ci-cd/SKILL.md](.agents/skills/ci-cd/SKILL.md) | Phases 0, 6 (and CI maintenance) |
| `privacy-audit` | Enforcing zero-telemetry, zero-discovery, on-device storage, and license audits | Adding dependencies, network requests, permissions, source providers, or release audits | [.agents/skills/privacy-audit/SKILL.md](.agents/skills/privacy-audit/SKILL.md) | All phases (0–6) |
| `accessibility` | WCAG contrast, 48dp touch targets, screen reader semantics, and reduced motion | Building interactive UI, player controls, navigation, or running UX polish | [.agents/skills/accessibility/SKILL.md](.agents/skills/accessibility/SKILL.md) | Phases 0, 1, 4, 5, 6 |
