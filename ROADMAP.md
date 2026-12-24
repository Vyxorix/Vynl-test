# ROADMAP.md — Vynl Development Roadmap

## Status Definitions

Every feature uses strictly one of four statuses:
- **Not started**: Design or implementation has not begun.
- **In progress**: Actively being designed or implemented.
- **Implemented**: Code exists in the repository and compiles, but full end-to-end verification is pending.
- **Verified**: Tested, analyzed, built in release mode (where applicable), and behaviorally confirmed.

**Rule**: Never mark a feature `Implemented` or `Verified` merely because UI exists.

---

## Phase 0 — Project Initialization, Governance & Experimental CI/CD

| Item | Status | Notes |
| --- | --- | --- |
| Repository inspection & GPL-3.0-only license preservation | Verified | Preserved existing `LICENSE` on `main` |
| Core governance & product-scope docs (`AGENTS.md`, `ARCHITECTURE.md`, `DESIGN.md`, `PRIVACY.md`, `ROADMAP.md`, `CONTRIBUTING.md`, `TRADEMARK.md`, `README.md`) | Verified | Synced and validated via CI |
| Modular Agent Skills system (`SKILLS.md` + 9 `.agents/skills/*/SKILL.md` modules) | Verified | Explicitly documented manual skill access |
| Minimal Flutter + Android Kotlin DSL foundation (`com.vyxorix.vynl`) | Verified | Replaced by Phase 1 shell; Milestone 0 APK confirmed working on device |
| Unit & widget tests for foundation and themes | Verified | Verified via CI Run #5 (`flutter test`) |
| Temporary experimental CI/CD with ephemeral per-build keystore signing & APK artifact upload | Verified | Run #5 produced signed release APK installed & confirmed on device |

## Phase 1 — Application Foundation & UI Shell

| Item | Status | Notes |
| --- | --- | --- |
| Design system typography, spacing, colors & reusable component foundations | Verified | Confirmed working in Phase 1 APK (`Run #9`) |
| Adaptive three-tab shell (Home / Search / Library; strictly no Discover tab) | Verified | Confirmed working on device |
| Home, Search, and Library interfaces without fake tracks or recommendations | Verified | Confirmed working on device |
| Persistent mini-player state & layout (idle/playing/paused/completed) | Verified | Confirmed working on device |
| Full-player screen & controls layout | Verified | Confirmed working on device |
| Local Profile summary & Settings entry point | Verified | Confirmed working on device |
| System / Light / Dark / AMOLED + System-dark AMOLED persistence (`shared_preferences`) | Verified | Confirmed working on device |
| Accessibility semantics, 48dp touch targets & responsive layout tests | Verified | Covered in unit & widget tests (`18 tests passed`) |

## Phase 2 — Local Media Indexing & Persistence

| Item | Status | Notes |
| --- | --- | --- |
| Android scoped audio permissions (`READ_MEDIA_AUDIO` / `READ_EXTERNAL_STORAGE`) | Implemented | Native `LocalAudioBridge.kt` + App Settings redirect for permanent denial |
| SQLite library database schema, indexes & non-destructive upsert (`sqflite`) | Implemented | `tracks`, `excluded_folders`, `scan_state`; tested with `sqflite_common_ffi` |
| Incremental MediaStore & `MediaMetadataRetriever` scanner + artwork cache | Implemented | Skips unchanged files; deduplicates paths and embedded cover art |
| Missing/malformed metadata sanitization (`MetadataSanitizer`) | Implemented | Safe fallbacks for `<unknown>`, malformed track numbers, and missing titles |
| Excluded folders configuration (Library + Settings) | Implemented | Discovered & custom folder exclusions trigger clean re-sync |
| Real Library browsing (Songs, Albums, Artists, Folders, Liked), sort & filter | Implemented | Connects to Search (`LocalMusicSourceProvider`) and Mini-Player |

## Phase 3 — Core Audio Engine & Background Playback

| Item | Status | Notes |
| --- | --- | --- |
| `AudioEngine` domain interface + `just_audio` implementation | Not started | — |
| `audio_service` Android MediaSession & notification controls | Not started | — |
| `audio_session` focus, ducking & headphone disconnect handling | Not started | — |
| Gapless playback, seek scrubbing & playback speed/repeat/shuffle | Not started | — |

## Phase 4 — Queue, Playlists & Library Views

| Item | Status | Notes |
| --- | --- | --- |
| Interactive playback queue (reorder, remove, play next, save queue) | Not started | — |
| Local user playlists (create, rename, reorder, M3U import/export) | Not started | — |
| Library views (Tracks, Albums, Artists, Folders, Playlists) | Not started | — |
| Personal Home view (on-device listening history & library shortcuts only) | Not started | Must never include recommendations |

## Phase 5 — User-Enabled Search & External Source Providers

| Item | Status | Notes |
| --- | --- | --- |
| Instant local library search | Implemented | Wired in Phase 2 via `LocalMusicSourceProvider` |
| `MusicSourceProvider` plugin registry (opt-in only, disabled by default) | Not started | — |
| First explicitly user-enabled external source provider(s) | Not started | Must document endpoints in `PRIVACY.md` |

## Phase 6 — Polish, Accessibility, Privacy Audit & Production Migration

| Item | Status | Notes |
| --- | --- | --- |
| Full WCAG contrast, TalkBack semantics & reduced-motion audit | Not started | — |
| Full privacy & dependency license audit (`PRIVACY.md` verification) | Not started | — |
| Owner sign-off on finalized design & UX | Not started | Gate before permanent migration |
| Permanent repository (`Vyxorix/Vynl`) & persistent release signing setup | Not started | Deferred until design is finalized |
