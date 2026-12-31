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
    localization/vynl_localizations.dart     # LTR/RTL localization delegate (en, ar) & locale controller
    storage/
      local_key_value_store.dart             # Key-value persistence contract & SharedPreferences impl
      storage_keys.dart                      # Centralized preference & session allowList keys
    theme/                                   # Light, Dark, AMOLED colors, spacing, typography & local artwork_palette.dart
    widgets/                                 # Reusable surface, empty, emblem, and deterministic-fallback artwork widgets
  features/
    shell/
      domain/
        vynl_tab.dart                        # Three-tab enum (Home, Search, Library)
        platform_action.dart                 # Strict vynl:// deep-link & shortcut parser
      data/android_platform_actions_bridge.dart # MethodChannel/EventChannel bridge to PlatformActionsBridge.kt
      presentation/vynl_shell.dart           # Adaptive NavigationBar/NavigationRail shell + deep-link router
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
    downloads/
      domain/download_models.dart            # Queue states, StorageUsageSnapshot, DeviceStorageBridge & DownloadAdapter
      data/android_storage_bridge.dart       # MethodChannel storage, SHA-256 & connectivity bridge
      data/download_integrity_service.dart   # Safe root checks, size/SHA-256 verification & atomic promotion
      data/download_repository.dart          # SQLite v4 downloads queue repository
      application/downloads_controller.dart  # Offline mode, Wi-Fi-only gating, queue & cleanup controller
      presentation/downloads_screen.dart     # Consumer offline, storage & download queue screen
    settings/                                # Theme persistence, excluded folders, privacy & about
    sources/
      domain/music_source.dart               # SourceEntityId, capabilities, normalized Track/Album/Artist & provider contract
      data/local_music_source_provider.dart  # Protected first-class local library source provider
      application/
        unified_search_service.dart          # Concurrent fault-isolated search, timeout & duplicate awareness
        sources_providers.dart               # Runtime provider registry, enable toggles & search source filter
      presentation/sources_screen.dart       # Music sources management UI (availability, toggles, removal)
    lyrics/
      domain/lyrics_models.dart              # LrcParser, LyricsDocument, lookup & file picker contracts
      data/
        lrclib_client.dart                   # Pure dart:io LRCLIB HTTPS client (User-Agent, rate-limit backoff)
        lyrics_repository.dart               # SQLite v5 cached & user-edited lyrics repository
        android_lrc_file_picker.dart         # ACTION_OPEN_DOCUMENT .lrc/.txt picker bridge
      application/lyrics_controller.dart     # Opt-in lookup, cache, offsets, translations & manual editing
      presentation/
        lyrics_screen.dart                   # Full-screen synced/plain lyrics view
        metadata_editor_sheet.dart           # Protected metadata editor & LRCLIB consent review sheet
    effects/
      domain/audio_effects_models.dart       # 10-band presets, capabilities, per-device config & bridge contract
      data/android_audio_effects_bridge.dart # MethodChannel/EventChannel bridge to AudioEffectsBridge.kt
      application/audio_effects_controller.dart # Session attachment, preset CRUD & foreground-only visualizer
      presentation/equalizer_screen.dart     # Equalizer, preamp, bass boost, virtualizer & real FFT visualizer
    stats/
      domain/stats_models.dart               # ListeningEvent, LocalProfile, MonthlyRecap & pure StatsAggregator
      data/stats_repository.dart             # SQLite v6 listening_events CRUD & atomic stats reset
      application/stats_controller.dart      # Profile, private session toggle, event recording & snapshot state
      presentation/
        stats_screen.dart                    # On-device stats, 12-week heatmap, first-time listens & MonthlyRecapScreen
        profile_editor_sheet.dart            # Local display name, username, avatar picker, goal & favorites editor
    backup/
      domain/backup_models.dart              # Portable backup schema & AES-256-GCM / PBKDF2 crypto service
      data/
        android_backup_file_bridge.dart      # SAF document save/pick bridge (LocalAudioBridge.kt)
        backup_repository.dart               # Secret-free SQLite & allowlisted preference export/restore
      application/backup_controller.dart     # Export, decrypt/restore & provider invalidation
      presentation/backup_screen.dart        # Plain JSON / encrypted backup & restore UI
    security/
      domain/app_lock_models.dart            # AppLockState, timeout options & salted PBKDF2 PinHasher
      data/android_biometric_bridge.dart     # MethodChannel bridge to AppSecurityBridge.kt
      application/app_lock_controller.dart   # PIN/biometric state, lifecycle grace period & cooldown
      presentation/
        app_lock_gate.dart                   # Root lock screen overlay preserving background playback
        app_lock_screen.dart                 # PIN setup, biometric toggle & auto-lock delay UI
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
  - Active tables (`schemaVersion = 6`): `tracks` (with `user_edited_fields` protecting manual edits from rescans), `excluded_folders`, `scan_state`, `queue_snapshots` (v2), `playlist_folders`, `playlists`, `playlist_entries` (`PRIMARY KEY (playlist_id, track_source_key)` with `ON DELETE CASCADE`), `listening_history` (v3), `downloads` (v4, `UNIQUE(source_id, track_id)`), `lyrics` (v5, offline cache, offsets, genuine optional translations, `is_user_edited` protection), and `listening_events` (v6, real playback duration, session ID, source label, skip/completion flags for on-device statistics, blocked when Private session is enabled, all added via lossless `onUpgrade` migrations).
  - Startup opens `SharedPreferences` and `LibraryDatabase` in parallel (`Future.wait`), initializes `AudioService` lazily after the first frame, and runs repository reload queries concurrently. List views use `SliverList.separated` / `SliverGrid` virtualization with DPR-aware `VynlArtwork` decode caching (`cacheWidth`/`cacheHeight`) and `RepaintBoundary` isolation.
- **Lightweight User Preferences & Mini-Player Snapshot**: **`shared_preferences` (`SharedPreferencesWithCache`)** (active in Phase 1).
  - Stores non-sensitive appearance preferences (`system` / `light` / `dark` / `amoled` plus `useAmoledForSystemDark`) and the last loaded track/mini-player session metadata (`PlaybackPersistenceRepository`, always restoring `playing` state as `paused` on restart so audio never auto-resumes).
- **Sensitive Credentials (if an optional user-enabled source needs auth later)**: Android Keystore-backed encrypted storage (`flutter_secure_storage`), never plaintext preferences.

## 5. Audio Engine Integration Strategy

- **Active Audio Stack (Phase 3)**: **`just_audio ^0.10.6`** (`Apache-2.0`) + **`audio_service ^0.18.19`** (`MIT`) + **`audio_session ^0.2.4`** (`MIT`).
  - Wrapped behind Vynl's domain interface (`AudioEngine` / `PlaybackController` / `PlaybackQueueMath`) so UI and queue logic remain independent of third-party plugin types.
  - **`VynlAudioHandler` (`BaseAudioHandler` with `QueueHandler`, `SeekHandler`)**: Bridges `just_audio` (`AudioPlayer(handleInterruptions: false)` using `setAudioSources`, `insertAudioSources`, `removeAudioSourceAt`, `moveAudioSource`) with Android `MediaBrowserService` / `MediaSession`, lock-screen & notification transport controls, Bluetooth headset buttons, and cached album art (`artUri`). Stops playback and removes the notification cleanly when swiped away from Recents (`onTaskRemoved`) while preserving the saved track/queue/position as `paused`.
  - **`audio_session`**: Configured for `.music()`; pauses immediately on `becomingNoisyEventStream` (headphone/Bluetooth disconnect), ducks volume during transient ducking interruptions, pauses on calls and resumes only if Vynl was actively playing, and never auto-resumes after permanent focus loss.
  - **Queue & Persistence**: Queue order and current track state live in `PlaybackController` + SQLite `queue_snapshots` (scalars in `SharedPreferences`); cold restarts always restore as `paused` and lazily reload the queue on play. Reaching the end of the queue with repeat off stops cleanly—never synthesizing recommendations or radio.

## 6. Source-Provider Abstraction

All music retrieval goes through the uniform `MusicSourceProvider` domain contract (see [PROVIDERS.md](PROVIDERS.md) for the community implementation guide):
```text
MusicSourceProvider
 ├── id, displayName, description, kind (local | userExternal)
 ├── capabilities (search, streaming, metadata, artwork, downloads, playlists, albums, artistInfo, offlinePlayback, pauseResume, requiresNetwork)
 ├── SourceEntityId (URI-encoded composite key preventing cross-source ID collisions)
 ├── loadTracks(), search(query), searchAlbums(query), searchArtists(query)
 └── UnifiedSearchService (concurrent queries, per-provider timeout, error isolation, non-destructive duplicate flagging)
```
- **Local storage provider** (`local_device`) is protected, first-class, cannot be removed or overridden, and works completely offline.
- **External providers** are **disabled/off by default**, require explicit user enablement, are hidden when `Offline mode` is on if `requiresNetwork == true`, perform zero background discovery/trending queries, and must be documented in [PRIVACY.md](PRIVACY.md).
- **Playback isolation**: Providers return normalized models and playable URIs only; core playback never imports provider implementations.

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
- **Permissions & Service Boundary**:
  - Local audio read permissions: `READ_MEDIA_AUDIO` (API 33+) and `READ_EXTERNAL_STORAGE` (`android:maxSdkVersion="32"`), handled natively in `LocalAudioBridge.kt`.
  - Connectivity & opt-in network permissions: `ACCESS_NETWORK_STATE` (offline & Wi-Fi-only gating) and `INTERNET` (Phase 7, strictly for opt-in user-triggered LRCLIB HTTPS lookups; off by default with zero background traffic).
  - Managed storage, integrity & file picker methods in `LocalAudioBridge.kt`: `getNetworkStatus`, `getStorageInfo`, `clearArtworkCache`, `clearPartialDownloads`, `computeFileSha256`, `deleteManagedFile` (canonical-path confinement to Vynl-managed directories), `pickLrcFile` (`ACTION_OPEN_DOCUMENT`, UTF-8 up to 512 KB), and `saveBackupFile` / `pickBackupFile` (`ACTION_CREATE_DOCUMENT` / `ACTION_OPEN_DOCUMENT`, UTF-8 up to 10 MB).
  - Native biometric lock (Phase 10) in `AppSecurityBridge.kt`: `com.vyxorix.vynl/app_security` invoking Android's built-in `BiometricPrompt` (API 28+) with `USE_BIOMETRIC` and zero third-party SDKs.
  - Platform integrations (Phase 11): `VynlQuickTileService` (`BIND_QUICK_SETTINGS_TILE`), static app shortcuts (`res/xml/shortcuts.xml`), `vynl://` deep links via `PlatformActionsBridge.kt` (`com.vyxorix.vynl/platform_actions`), and Android 13+ `<monochrome>` adaptive icon layer.
  - Native audio processing (Phase 8) in `AudioEffectsBridge.kt`: attaches to `just_audio`'s real `audioSessionId` using `DynamicsProcessing` (API 28+ 10-band post-EQ + preamp) with honest `Equalizer` fallback (API 24–27 or OEM fallback), `BassBoost`, `Virtualizer`, `AudioManager.getDevices` active output detection, and foreground-only `Visualizer` FFT capture (paused in `MainActivity.onPause()`, released in `onDestroy()`, requiring lazily requested `RECORD_AUDIO` + normal `MODIFY_AUDIO_SETTINGS`).
  - Background playback permissions & components (Phase 3): `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, and `POST_NOTIFICATIONS` (requested lazily once on API 33+ when playback starts; non-blocking if denied), plus `com.ryanheise.audioservice.AudioService` (`foregroundServiceType="mediaPlayback"`), `MediaButtonReceiver`, monochrome notification icon `drawable/ic_stat_vynl`, and `MainActivity : AudioServiceActivity()`.
  - R8 keep rules in `android/app/proguard-rules.pro` preserve `com.ryanheise.audioservice.**`, `com.ryanheise.just_audio.**`, and `androidx.media3.**` under release minification.
- **Signing Boundary**:
  - Experimental mode generates an ephemeral keystore inside CI runner temp storage on every build and destroys it immediately afterward.
  - Production migration will switch to a persistent release keystore injected via protected CI secrets without altering application source architecture.
