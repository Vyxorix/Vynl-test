# AGENTS.md — Global Engineering Rules for Vynl

This document defines mandatory, permanent rules for every AI coding agent and contributor working on **Vynl** (`com.vyxorix.vynl`, licensed under `GPL-3.0-only`).

## 1. Core Engineering Discipline

1. **Understand before editing**: Read the relevant source files, tests, and architecture documents before proposing or making changes.
2. **Follow documented architecture**: Respect module boundaries and data flow defined in [ARCHITECTURE.md](ARCHITECTURE.md) and visual design tokens in [DESIGN.md](DESIGN.md).
3. **Prefer simple, maintainable solutions**: Avoid over-engineering, speculative abstractions, or premature features outside the active milestone.
4. **Minimize dependencies**: Do not introduce third-party packages unless clearly justified, actively maintained, license-compatible with `GPL-3.0-only`, and free of native bloat when pure Dart suffices.
5. **No silent regressions or unexplained deletions**: Never silently replace a working implementation or remove functionality without documenting why.
6. **Keep changes scoped**: Limit each task or pull request to the current milestone in [ROADMAP.md](ROADMAP.md).
7. **Keep docs synchronized**: Update [ARCHITECTURE.md](ARCHITECTURE.md), [DESIGN.md](DESIGN.md), [PRIVACY.md](PRIVACY.md), [ROADMAP.md](ROADMAP.md), or skill files whenever behavior or architecture changes.

## 2. Privacy, Security & Integrity Rules (Non-Negotiable)

- **Zero analytics, telemetry, trackers, or crash-reporting SDKs**: Never add Firebase Analytics, Crashlytics, Sentry, Amplitude, Mixpanel, ad SDKs, or custom telemetry endpoints.
- **No mandatory authentication**: Vynl must always function offline for local music without creating or signing into an account.
- **No mock data or fake implementations in production code**: Never ship placeholder track lists, hardcoded fake playback states, or stubbed responses disguised as working production features.
- **No hardcoded secrets**: Never commit API keys, tokens, passwords, signing keystores, or `key.properties` files.
- **Verify before claiming**: Never mark a feature complete or claim a check/build works without running and observing verification results. Never mark a roadmap item complete merely because its UI exists.

## 3. Product Scope — No Discovery System

Vynl intentionally **does not include a music discovery or recommendation system**. This is a permanent product decision, not an unbuilt feature.

Agents must **never** introduce:
- A Discover tab or navigation destination.
- Algorithmic music recommendations or "Made for you" mixes.
- Personalized song, album, or artist suggestions.
- Discovery feeds or trending music charts.
- Endless radio, autoplay-similar-tracks, or recommendation queues.
- Discovery-specific background jobs or network requests.

Scope of core destinations:
- **Home**: Displays only the user's existing music, local listening activity, and personal library shortcuts—never reinterpret Home as a recommendation feed.
- **Search**: Searches only local library content and external sources the user explicitly enabled.

Do not add any discovery functionality without explicit written direction from the project owner (Vyxorix).

## 4. Experimental Development Mode

Vynl is currently developed in a temporary experimental repository (`https://github.com/Vyxorix/Vynl-test`) while its design, UX, and foundation are explored and finalized prior to migration to the permanent public repository (`https://github.com/Vyxorix/Vynl`).

During Experimental Development Mode:
- Prioritize rapid, working design iterations and real functional interfaces over static mockups when building UI milestones.
- Verify real release-mode Android APKs on-device using the temporary CI/CD pipeline (`.github/workflows/android-experimental-build.yml`).
- **Do not** introduce permanent production signing, GitHub Releases, Play Store/F-Droid publishing pipelines, or updater infrastructure.
- Keep code modular, clean, and independent of temporary repository quirks so it migrates cleanly into the permanent repository once the project owner explicitly confirms design finalization.

## 5. Verification Gates

Before finishing any code change, run and verify:
1. Formatting: `dart format --output=none --set-exit-if-changed .`
2. Static analysis: `flutter analyze --fatal-infos`
3. Automated tests: `flutter test`
4. Android build verification via GitHub Actions (when touching build, native Android, CI, or release-affecting code).

Write unit or widget tests for all non-trivial business logic, state transitions, persistence logic, and UI behavior.

## 6. Agent Skills System Usage

Specialized work must follow Vynl's modular skills system:
- Keep `AGENTS.md` focused on global rules.
- Use [SKILLS.md](SKILLS.md) strictly as the skill index and activation guide.
- Detailed domain rules live inside `.agents/skills/<skill-name>/SKILL.md`.
- **Important environment compatibility rule**: Do not assume your host agent runtime automatically discovers `.agents/skills/`. Always open [SKILLS.md](SKILLS.md) and explicitly read the relevant `SKILL.md` file(s) before performing specialized tasks.
- Never claim a skill was followed without actually reading and applying it.
- Never auto-install external skills without reviewing their instructions and license compatibility.
