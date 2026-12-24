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
| Android scoped audio permissions (`READ_MEDIA_AUDIO` / `READ_EXTERNAL_STORAGE`) | Verified | Confirmed working on device |
| SQLite library database schema, indexes & non-destructive upsert (`sqflite`) | Verified | Confirmed working on device |
| Incremental MediaStore & `MediaMetadataRetriever` scanner + artwork cache | Verified | Confirmed working on device |
| Missing/malformed metadata sanitization (`MetadataSanitizer`) | Verified | Confirmed working on device |
| Excluded folders configuration (Library + Settings) | Verified | Confirmed working on device |
| Real Library browsing (Songs, Albums, Artists, Folders, Liked), sort & filter | Verified | Confirmed working on device |

## Phase 3 — Core Audio Engine & Background Playback

| Item | Status | Notes |
| --- | --- | --- |
| `AudioEngine` domain interface + `just_audio` (`^0.10.6`) implementation | Implemented | Supports `content://`, `file://`, and future source URIs |
| `audio_service` (`^0.18.19`) Android `MediaSession`, notification & lock-screen/BT controls | Implemented | `AudioServiceActivity`, `mediaPlayback` FGS, `ic_stat_vynl` |
| `audio_session` (`^0.2.4`) focus, ducking, call pause & headphone disconnect handling | Implemented | `becomingNoisyEventStream` + interruption focus rules |
| Play/pause, previous/next, seek scrubbing, shuffle, repeat & playback speed | Implemented | Wired across Library, Home, Search, Mini-Player & Full-Player |
| Queue & position persistence across restarts + invalid/deleted file error recovery | Implemented | SQLite `queue_snapshots` v2 migration + honest inline errors |
| Product UI copy cleanup (removed phase/milestone/manifesto/placeholder UI) | Implemented | Clean consumer-ready Home, Search, Library, Settings & Profile |

## Phase 4 — Queue, Playlists & Library Management

| Item | Status | Notes |
| --- | --- | --- |
| Live queue management (play next, add, remove, reorder, clear, restore) | Implemented | SQLite `queue_snapshots` + live `just_audio` mutations + Queue sheet |
| Playlists CRUD, artwork (picker + 2×2 mosaic), descriptions & folders | Implemented | SQLite v3 (`playlists`, `playlist_folders`, `playlist_entries`) |
| Duplicate detection, reorder tracks, pin playlists to Home | Implemented | Composite PK prevents duplicates; `ON DELETE CASCADE` integrity |
| Recently played history (`listening_history`) | Implemented | Deduplicated real play history shelf on Home |
| Multi-select batch actions & folder Select all / Deselect all | Implemented | Songs/Liked/Playlist multi-select + atomic folder toggle |
| Flagship product UI redesign & cold-start/scroll optimization | Implemented | Sliver virtualization, DPR artwork cache, lazy `AudioService` init |
| Mini-player first-tap fix & stop-on-task-removal fix | Implemented | `_isLoadingQueue` idle guard + `onTaskRemoved` halt preserving state |

## Phase 5 — Downloads, Cache & Offline Management

| Item | Status | Notes |
| --- | --- | --- |
| Explicit provider capability declarations (`MusicSourceCapabilities`) | Implemented | `LocalMusicSourceProvider` declares `supportsDownloads: false`, `requiresNetwork: false` |
| Persistent download queue (`downloads` table v4) & duplicate prevention | Implemented | `UNIQUE(source_id, track_id)` + lossless `v1 → v4` SQLite migration |
| Pause/resume (capability-gated), cancel, retry & progress reporting | Implemented | Verified via isolated `DownloadAdapter` automated tests; zero fake production jobs |
| File integrity checks (byte count & SHA-256) & atomic `.part` promotion | Implemented | Corrupt temporary files deleted on mismatch; safe root confinement |
| Storage usage breakdown, cache cleanup & Android-permitted locations | Implemented | `LocalAudioBridge` inspects app-managed directories & `StatFs` free space |
| Offline mode, no-network banners, Wi-Fi-only gating & offline indicators | Implemented | `ACCESS_NETWORK_STATE` only (zero `INTERNET` permission); user music never deleted |

## Phase 6 — User-Enabled Search & External Source Providers

| Item | Status | Notes |
| --- | --- | --- |
| Instant local library search | Implemented | Wired in Phase 2 via `LocalMusicSourceProvider` |
| `MusicSourceProvider` plugin registry (opt-in only, disabled by default) | Not started | — |
| First explicitly user-enabled external source provider(s) | Not started | Must document endpoints in `PRIVACY.md` |

## Phase 7 — Polish, Accessibility, Privacy Audit & Production Migration

| Item | Status | Notes |
| --- | --- | --- |
| Full WCAG contrast, TalkBack semantics & reduced-motion audit | Not started | — |
| Full privacy & dependency license audit (`PRIVACY.md` verification) | Not started | — |
| Owner sign-off on finalized design & UX | Not started | Gate before permanent migration |
| Permanent repository (`Vyxorix/Vynl`) & persistent release signing setup | Not started | Deferred until design is finalized |
