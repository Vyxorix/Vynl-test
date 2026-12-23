# ARCHITECTURE.md — Vynl Technical Architecture

This document defines Vynl's software architecture, module boundaries, technology selections, and Android platform boundaries.

## 1. Architectural Principles

- **Privacy by architecture**: Local-first data flow; zero telemetry pipelines; network access exists only behind explicit user-enabled source providers.
- **Feature-first modularity**: Code is organized by domain capability rather than giant global `models/` or `screens/` folders.
- **Strict dependency direction**:
  - `features/*/presentation` -> `features/*/application` -> `features/*/domain`
  - `features/*/data` -> `features/*/domain` (implements domain repositories/interfaces)
  - `core/*` contains shared pure foundations (theme, config, errors, primitives) and **never** imports from `features/*`.
  - Features never import another feature's `data/` or private widgets directly; cross-feature communication flows through domain contracts and application providers.
- **No premature abstraction**: Keep Milestone 0 minimal; add feature directories only when implementing that milestone.

## 2. Directory Structure

Initial Milestone 0 foundation:
```text
lib/
  main.dart                     # Application entry point
  app/
    vynl_app.dart               # Root MaterialApp, theme mode wiring
  core/
    config/
      app_info.dart             # App identity, package ID, license identifier
    theme/
      vynl_colors.dart          # Light, Dark, and AMOLED color tokens
      vynl_theme.dart           # ThemeData builders and typography rules
  features/
    foundation/
      presentation/
        foundation_screen.dart  # Milestone 0 theme & architecture showcase
```

Planned feature modules as later milestones are implemented:
- `lib/features/shell/` — Adaptive bottom bar / navigation rail shell + mini-player slot
- `lib/features/library/` — Local track indexing, albums, artists, folders, playlists
- `lib/features/playback/` — Audio engine bridge, queue manager, Now Playing UI
- `lib/features/search/` — Local + explicitly user-enabled source search
- `lib/features/sources/` — `MusicSourceProvider` registry and source settings
- `lib/features/settings/` — Theme mode, audio preferences, privacy diagnostics

## 3. State Management Strategy

- **Milestone 0**: Uses Flutter's core SDK plus the decoupled official `material_ui` package (`BSD-3-Clause`, `flutter.dev`) and built-in `StatefulWidget` state for the theme preview toggle, avoiding premature third-party dependencies before player/database features exist.
- **Planned Core Strategy (Milestone 1+)**: **Riverpod (`flutter_riverpod`)**.
  - **Rationale**: Compile-safe dependency injection without `BuildContext` coupling, fine-grained rebuilds (`select`) essential for high-frequency playback position/buffering streams, explicit `AsyncValue` modeling for media scans and source queries, and trivial provider overrides in unit/widget tests.
  - Code-generation (`riverpod_generator`) is optional and deferred unless complexity clearly justifies build-runner overhead.

## 4. Data Persistence Strategy

- **Relational Local Library & Playback State**: **Drift (SQLite)** (planned in Milestone 2).
  - Stores scanned local tracks, albums, artists, playlists, playlist entries, saved playback queue snapshots, local listening counts/history (strictly on-device for Home), and user-enabled source configurations.
  - Requires explicit versioned schema migrations and indexed queries (`artist`, `album`, `title`, `addedAt`) for smooth scrolling on multi-thousand-track libraries.
- **Lightweight User Preferences**: **`shared_preferences`** (planned in Milestone 1/2).
  - Stores non-sensitive preferences such as selected theme (`light` / `dark` / `amoled`), repeat/shuffle preference, and audio focus options.
- **Sensitive Credentials (if an optional user-enabled source needs auth later)**: Android Keystore-backed encrypted storage (`flutter_secure_storage`), never plaintext preferences.

## 5. Audio Engine Integration Strategy

- **Planned Audio Stack (Milestone 3)**: **`just_audio` + `audio_service` + `audio_session`**.
  - Wrapped behind a Vynl-owned domain interface (`AudioEngine` / `PlaybackController`) so UI and queue logic do not leak third-party plugin types everywhere.
  - **`audio_service`**: Provides Android `MediaBrowserService` / `MediaSession`, lock-screen & notification transport controls, Bluetooth headset media key events, and foreground service lifecycle management.
  - **`audio_session`**: Handles Android audio focus (pausing on phone calls, ducking navigation prompts, pausing on `ACTION_AUDIO_BECOMING_NOISY` when headphones unplug).
  - **Gapless & Queue Discipline**: Queue state lives in Vynl's domain/application layer and synchronizes deterministically with `just_audio` `ConcatenatingAudioSource` (or playlist source APIs).

## 6. Source-Provider Abstraction

All music retrieval goes through a uniform `MusicSourceProvider` domain contract:
```text
MusicSourceProvider
 ├── id, displayName, kind (local | userExternal)
 ├── isEnabledByUser (explicit opt-in; local enabled only after user grants permission)
 ├── search(query, limit) -> List<TrackItem>
 └── resolveStream(trackId) -> PlayableAudioSource
```
- **Local storage provider** is first-class and works completely offline.
- **External providers** (added only in Milestone 5+) are **disabled by default**, require explicit user activation, perform zero background discovery/trending queries, and must be documented in [PRIVACY.md](PRIVACY.md).

## 7. Dependency & License Management

- Every dependency in `pubspec.yaml` must use explicit caret version constraints (`^x.y.z`), be actively maintained, and carry a license compatible with **`GPL-3.0-only`** (MIT, BSD-2/3-Clause, Apache-2.0, MPL-2.0, GPL-3.0).
- Reject packages bundling proprietary blobs, analytics SDKs, ad networks, or unnecessary native dependencies.
- Keep `pubspec.lock` committed once application code builds reproducibly in CI.

## 8. Testing Strategy

- **Unit tests**: Domain models, queue operations, source-provider filtering, theme token invariants, and repository/DAO behavior (with in-memory SQLite for Drift later).
- **Widget tests**: Screen rendering, theme switching, accessibility semantics, empty/error states, and strict verification that no discovery/recommendation surfaces appear.
- **No fake production behavior**: Test fakes belong strictly inside `test/`.
- **CI Gates**: `dart format --output=none --set-exit-if-changed .`, `flutter analyze --fatal-infos`, `flutter test`, and signed `flutter build apk --release`.

## 9. Android Integration Boundaries

- **Application ID**: `com.vyxorix.vynl`
- **Build System**: Gradle Kotlin DSL (`android/settings.gradle.kts`, `android/build.gradle.kts`, `android/app/build.gradle.kts`) targeting Java 17 and `minSdk >= 24`.
- **Release Optimization**: R8 code shrinking (`isMinifyEnabled = true`) and resource shrinking (`isShrinkResources = true`) enabled on `release` builds with explicit keep rules in `android/app/proguard-rules.pro`.
- **Permissions Boundary**:
  - Milestone 0 declares **no dangerous or storage permissions** yet.
  - Future audio playback & local indexing milestones will request only the minimum scoped permissions: `READ_MEDIA_AUDIO` (API 33+), `READ_EXTERNAL_STORAGE` (`maxSdkVersion="32"`), `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, and `POST_NOTIFICATIONS` (optional/gracefully degraded on API 33+).
- **Signing Boundary**:
  - Experimental mode generates an ephemeral keystore inside CI runner temp storage on every build and destroys it immediately afterward.
  - Production migration will switch to a persistent release keystore injected via protected CI secrets without altering application source architecture.
