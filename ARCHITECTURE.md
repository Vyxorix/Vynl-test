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

Phase 2 adds local Android audio scanning, SQLite library indexing, folder exclusions, and the `MusicSourceProvider` abstraction:
```text
lib/
  main.dart                                  # App bootstrap (SharedPreferences + LibraryDatabase)
  app/
    vynl_app.dart                            # Root MaterialApp wired to Riverpod theme state
  core/
    config/app_info.dart                     # App identity, package ID, license identifier
    storage/
      local_key_value_store.dart             # Key-value persistence contract & SharedPreferences impl
      storage_keys.dart                      # Centralized preference & session allowList keys
    theme/                                   # Light, Dark, AMOLED colors, spacing, typography
    widgets/                                 # Reusable surface, empty, emblem, and artwork widgets
  features/
    home/presentation/home_screen.dart       # Home screen (real session & indexed library data)
    library/
      domain/
        library_models.dart                  # Track/Album/Artist/Folder models & LocalAudioScanner
        metadata_sanitizer.dart              # Missing/malformed metadata & exclusion path guards
      data/
        android_local_audio_scanner.dart     # MethodChannel bridge to Android MediaStore/Retriever
        library_database.dart                # sqflite schema, indexes, transactions & migrations
        local_library_repository.dart        # Maps DB records cleanly to domain models
      application/
        library_sync_service.dart            # Incremental diffing, deduplication & artwork sync
        library_controller.dart              # Riverpod state for permissions, browse, sort/filter
      presentation/                          # Library tabs, details, track tile & excluded folders
    playback/                                # Mini/full-player state, artwork & persistence
    search/presentation/search_screen.dart   # LocalMusicSourceProvider search interface
    settings/                                # Theme persistence, excluded folders, privacy & about
    shell/                                   # Adaptive 3-tab shell & Android back history
    sources/
      domain/music_source.dart               # Uniform MusicSourceProvider abstraction
      data/local_music_source_provider.dart  # Local library source provider
      application/sources_providers.dart     # Enabled MusicSourceProvider registry
```

Planned feature modules as later milestones are implemented:
- `lib/features/playback/` (Phase 3) — `AudioEngine` bridge (`just_audio`/`audio_service`), queue management
- `lib/features/sources/` (Phase 5) — Explicit opt-in external source providers & settings

## 3. State Management Strategy

- **Phase 0**: Used built-in `StatefulWidget` state for the initial theme preview toggle.
- **Phase 1+ Active Core Strategy**: **Riverpod 3 (`flutter_riverpod`)** using modern `Notifier` / `NotifierProvider` state containers with value-equality state objects.
  - **Rationale**: Compile-safe dependency injection without `BuildContext` coupling, fine-grained rebuilds (`select`) essential for high-frequency playback position/buffering streams, explicit `AsyncValue` modeling for media scans and source queries, and trivial provider overrides in unit/widget tests.
  - Code-generation (`riverpod_generator`) is optional and deferred unless complexity clearly justifies build-runner overhead.

## 4. Data Persistence Strategy

- **Relational Local Library & Playback State**: **`sqflite` (SQLite)** (`BSD-2-Clause`, tested via `sqflite_common_ffi` in-memory SQLite; chosen for zero codegen overhead, AGP 9.3.1 compatibility, and Android built-in SQLite without native C++/NDK bloat).
  - Active Phase 2 tables: `tracks`, `excluded_folders`, and `scan_state` with indexed lookups on `title`, `artist`, `album`, `album_key`, `folder_path`, and `is_liked`.
  - Future Phase 3–4 tables (`playlists`, `playlist_entries`, `queue_snapshots`, `listening_history`, `source_configs`) will be added via non-destructive versioned `onUpgrade` migrations preserving user playlists and liked tracks.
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

- **Unit tests**: Domain models, metadata sanitization, queue operations, source-provider filtering, theme token invariants, and SQLite repository/sync delta behavior (using `sqflite_common_ffi` in-memory SQLite).
- **Widget tests**: Screen rendering, theme switching, accessibility semantics, empty/error states, and strict verification that no discovery/recommendation surfaces appear.
- **No fake production behavior**: Test fakes belong strictly inside `test/`.
- **CI Gates**: `dart format --output=none --set-exit-if-changed .`, `flutter analyze --fatal-infos`, `flutter test`, and signed `flutter build apk --release`.

## 9. Android Integration Boundaries

- **Application ID**: `com.vyxorix.vynl`
- **Build System**: Gradle Kotlin DSL (`android/settings.gradle.kts`, `android/build.gradle.kts`, `android/app/build.gradle.kts`) targeting Java 17 and `minSdk >= 24`.
- **Release Optimization**: R8 code shrinking (`isMinifyEnabled = true`) and resource shrinking (`isShrinkResources = true`) enabled on `release` builds with explicit keep rules in `android/app/proguard-rules.pro`.
- **Permissions Boundary**:
  - Phase 2 declares strictly scoped local audio read permissions: `READ_MEDIA_AUDIO` (API 33+) and `READ_EXTERNAL_STORAGE` (`android:maxSdkVersion="32"`), handled natively in `LocalAudioBridge.kt` without `INTERNET` permission.
  - Future audio playback milestones (Phase 3) will add `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, and optional `POST_NOTIFICATIONS`.
- **Signing Boundary**:
  - Experimental mode generates an ephemeral keystore inside CI runner temp storage on every build and destroys it immediately afterward.
  - Production migration will switch to a persistent release keystore injected via protected CI secrets without altering application source architecture.
