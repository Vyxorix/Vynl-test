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

Phase 1 replaces Milestone 0's temporary `foundation_screen.dart` with the three-tab application shell, persisted theme preferences, profile/settings entry point, and persisted mini-player / full-player foundations:
```text
lib/
  main.dart                                  # App bootstrap + SharedPreferencesWithCache init
  app/
    vynl_app.dart                            # Root MaterialApp wired to Riverpod theme state
  core/
    config/app_info.dart                     # App identity, package ID, license identifier
    storage/
      local_key_value_store.dart             # Key-value persistence contract & SharedPreferences impl
      storage_keys.dart                      # Centralized preference & session allowList keys
    theme/
      vynl_colors.dart                       # Light, Dark, and AMOLED color tokens
      vynl_spacing.dart                      # Spacing, radii, breakpoints, and 48dp touch targets
      vynl_theme.dart                        # ThemeData builders and component themes
      vynl_typography.dart                   # Typography hierarchy and tabular numerals
    widgets/                                 # Reusable Analog Precision surface/empty/emblem UI
  features/
    home/presentation/home_screen.dart       # Home screen (real session/library data only)
    library/presentation/library_screen.dart # Library categories and honest empty states
    playback/
      domain/playback_models.dart            # Idle, playing, paused, completed session models
      data/playback_persistence_repository.dart # Restores last track paused (never auto-resumes)
      application/playback_controller.dart   # Riverpod Notifier managing mini/full-player state
      presentation/mini_player.dart          # Persistent mini-player bar (hidden when idle/cleared)
      presentation/full_player_screen.dart   # Full-screen Now Playing layout
    search/presentation/search_screen.dart   # Search interface without fake results
    settings/
      domain/theme_preferences.dart          # System / Light / Dark / AMOLED preference model
      data/theme_preferences_repository.dart # Local theme persistence repository
      application/theme_controller.dart      # Riverpod Notifier managing persisted themes
      presentation/profile_summary_sheet.dart # Top-bar local listener summary & Settings link
      presentation/settings_screen.dart      # Appearance, privacy, and about screens
    shell/
      domain/vynl_tab.dart                   # Exactly 3 primary tabs (Home, Search, Library)
      presentation/vynl_shell.dart           # Adaptive NavigationBar/Rail + Android back history
```

Planned feature modules as later milestones are implemented:
- `lib/features/library/` (Phase 2) — Local track indexing, Drift DAOs, folders, playlists
- `lib/features/playback/` (Phase 3) — `AudioEngine` bridge (`just_audio`/`audio_service`), queue management
- `lib/features/sources/` (Phase 5) — `MusicSourceProvider` registry and explicit opt-in external source settings

## 3. State Management Strategy

- **Phase 0**: Used built-in `StatefulWidget` state for the initial theme preview toggle.
- **Phase 1+ Active Core Strategy**: **Riverpod 3 (`flutter_riverpod`)** using modern `Notifier` / `NotifierProvider` state containers with value-equality state objects.
  - **Rationale**: Compile-safe dependency injection without `BuildContext` coupling, fine-grained rebuilds (`select`) essential for high-frequency playback position/buffering streams, explicit `AsyncValue` modeling for media scans and source queries, and trivial provider overrides in unit/widget tests.
  - Code-generation (`riverpod_generator`) is optional and deferred unless complexity clearly justifies build-runner overhead.

## 4. Data Persistence Strategy

- **Relational Local Library & Playback State**: **Drift (SQLite)** (planned in Milestone 2).
  - Stores scanned local tracks, albums, artists, playlists, playlist entries, saved playback queue snapshots, local listening counts/history (strictly on-device for Home), and user-enabled source configurations.
  - Requires explicit versioned schema migrations and indexed queries (`artist`, `album`, `title`, `addedAt`) for smooth scrolling on multi-thousand-track libraries.
- **Lightweight User Preferences & Mini-Player Snapshot**: **`shared_preferences` (`SharedPreferencesWithCache`)** (active in Phase 1).
  - Stores non-sensitive appearance preferences (`system` / `light` / `dark` / `amoled` plus `useAmoledForSystemDark`) and the last loaded track/mini-player session metadata (`PlaybackPersistenceRepository`, always restoring `playing` state as `paused` on restart so audio never auto-resumes).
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
