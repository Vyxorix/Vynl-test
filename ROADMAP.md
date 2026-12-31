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
| Live queue management (play next, add, remove, reorder, clear, restore) | Verified | Confirmed working on device |
| Playlists CRUD, artwork (picker + 2×2 mosaic), descriptions & folders | Verified | Confirmed working on device |
| Duplicate detection, reorder tracks, pin playlists to Home | Verified | Confirmed working on device |
| Recently played history (`listening_history`) | Verified | Confirmed working on device |
| Multi-select batch actions & folder Select all / Deselect all | Verified | Confirmed working on device |
| Flagship product UI redesign & cold-start/scroll optimization | Verified | Confirmed working; full visual redesign planned with owner mockups |
| Mini-player first-tap fix & stop-on-task-removal fix | Verified | Confirmed working on device |

## Phase 5 — Downloads, Cache & Offline Management

| Item | Status | Notes |
| --- | --- | --- |
| Explicit provider capability declarations (`MusicSourceCapabilities`) | Verified | Confirmed working on device |
| Persistent download queue (`downloads` table v4) & duplicate prevention | Verified | Confirmed working on device |
| Pause/resume (capability-gated), cancel, retry & progress reporting | Verified | Verified via isolated automated tests; zero fake production jobs |
| File integrity checks (byte count & SHA-256) & atomic `.part` promotion | Verified | Confirmed working on device |
| Storage usage breakdown, cache cleanup & Android-permitted locations | Verified | Confirmed working on device |
| Offline mode, no-network banners, Wi-Fi-only gating & offline indicators | Verified | Confirmed working on device |

## Phase 6 — Source Providers & Unified Search Framework

| Item | Status | Notes |
| --- | --- | --- |
| Extensible `MusicSourceProvider` contract & all 8 capability flags | Implemented | Search, Streaming, Metadata, Artwork, Downloads, Playlists, Albums, Artist info |
| Runtime provider registration & removal (local source protected) | Implemented | `SourceRegistryController` + persisted enable toggles & search filters |
| Normalized Track, Album & Artist models + collision-safe `SourceEntityId` | Implemented | URI-encoded composite IDs prevent collisions across sources |
| Multi-source duplicate awareness (non-destructive) | Implemented | Flags `hasDuplicateAcrossSources` without merging/dropping entries |
| Concurrent unified search with error & timeout isolation | Implemented | `UnifiedSearchService` isolates failures/timeouts per provider |
| Music sources UI, Search source filter chips & compact bottom navigation bar | Implemented | Slimmer `56dp` nav bar; `PROVIDERS.md` developer guide added |
| First explicitly user-enabled external source provider(s) | Not started | Intentionally deferred; no YouTube/Spotify or fake providers added |

## Phase 7 — Lyrics & Metadata Enrichment

| Item | Status | Notes |
| --- | --- | --- |
| Opt-in LRCLIB integration (`User-Agent`, rate limits, `429 Retry-After`, attribution) | Implemented | Off by default (`Online lyrics (LRCLIB)` in Settings); documented in `PRIVACY.md` |
| Synced & unsynchronized lyrics, LRC parser & live playback synchronization | Implemented | Tap-to-seek, `[mm:ss.xx]` / multi-tag parsing, `[offset:]` support |
| Manual lyric timing offset adjustment (`±0.5s`, persisted per track) | Implemented | Stored in SQLite `lyrics` table (`schema v5`) |
| Offline lyrics cache & graceful missing/instrumental states | Implemented | Zero fabricated lyrics; zero background network requests |
| Manual `.lrc` file import (`ACTION_OPEN_DOCUMENT`) & in-app LRC editor | Implemented | Marks `is_user_edited = 1` so external lookups never overwrite |
| Genuine optional translations (dual-timestamp or attached translation `.lrc`) | Implemented | Toggle shown only when real translation lines exist |
| Full-screen lyrics view & consent-based metadata editor | Implemented | `user_edited_fields` protects user edits during rescans & lookups |

## Phase 8 — Equalizer & Audio Effects

| Item | Status | Notes |
| --- | --- | --- |
| Native 10-band EQ (`DynamicsProcessing` API 28+) + legacy `Equalizer` fallback | Implemented | Reports exact real hardware `bandCount` & frequencies; zero fake DSP |
| Built-in presets & persistent custom preset CRUD | Implemented | 8 built-in curves + user save/delete stored locally |
| Preamp (`DynamicsProcessing` input gain), Bass Boost & Virtualizer | Implemented | Disabled honestly when hardware/API lacks support |
| Per-device output detection & profiles (`speaker`, `wired`, `bluetooth`, `usb`) | Implemented | Uses `AudioManager.getDevices` with optional per-device overrides |
| Foreground-only live FFT Visualizer (`Visualizer` API) | Implemented | Lazy `RECORD_AUDIO` request; paused on background/screen exit for battery |
| Clear hardware/Android limitation notices | Implemented | Linked from Full Player and Settings |

## Phase 9 — Statistics & Local Profile

| Item | Status | Notes |
| --- | --- | --- |
| On-device listening event tracking (`listening_events` schema v6) | Implemented | Real elapsed time, 30-min session grouping & skip detection; zero fake data |
| Listening time, top songs/artists/albums/genres, source & monthly/yearly totals | Implemented | Computed locally by pure `StatsAggregator` from real plays |
| Listening history, skip patterns, sessions & 12-week calendar heatmap | Implemented | Honest empty state until real events are recorded |
| First-time listens & monthly Vynl Recap (`MonthlyRecapScreen`) | Implemented | Strictly historical counts in user's own history; zero recommendations |
| Optional monthly listening goal & data-backed personality summary | Implemented | Personality requires >= 3 real plays; returns null otherwise |
| Local profile (display name, optional username, avatar, favorites) | Implemented | Reuses local photo picker; zero remote accounts or profile sync |
| Private listening session & full statistics/history reset | Implemented | Blocks writes to both `listening_events` and `listening_history` |

## Phase 10 — Settings, Privacy, Backup & Accessibility

| Item | Status | Notes |
| --- | --- | --- |
| Searchable settings, themes, playback, sources & storage controls | Implemented | Live filter across all sections with empty state; real playback controls |
| Recommendation controls | N/A | Excluded by permanent No-Discovery policy (`AGENTS.md` §3); no fake toggle |
| Live network/offline status & network controls | Implemented | Shows Wi-Fi/Mobile/Offline/Offline mode + toggles for offline/Wi-Fi/LRCLIB |
| Privacy & permissions screen (`PrivacyScreen`) | Implemented | Factual permission & endpoint ledger (`LRCLIB` only, off by default) |
| Local JSON export/import & real encrypted backup (`.vynlbackup`) | Implemented | AES-256-GCM + PBKDF2-HMAC-SHA256 (`120k` iter) via `cryptography ^2.9.0` |
| Optional PIN & biometric app lock (`AppLockGate`) | Implemented | Salted PBKDF2 (`60k` iter) + native `BiometricPrompt` (API 28+); audio stays alive |
| Accessibility, semantics, dynamic font scaling (`2.0x`), RTL & localization | Implemented | `VynlLocalizations` (`en`, `ar` RTL), `GlobalMaterialLocalizations.delegates`, WCAG AA tests |
| Accurate licenses & acknowledgements (`LicensesScreen`) | Implemented | `GPL-3.0-only`, LRCLIB credit, and Flutter `showLicensePage` package registry |
| Automated CI dependency telemetry & APK permission audit | Implemented | `pubspec.lock` audit & `aapt2 dump permissions` run on every CI build |
| Owner sign-off on finalized design & UX | Not started | Gate before permanent migration (pending owner UI mockups) |
| Permanent repository (`Vyxorix/Vynl`) & persistent release signing setup | Not started | Deferred until design is finalized |

## Phase 11 — Platform Integrations & Release Preparation

| Item | Status | Notes |
| --- | --- | --- |
| Quick Settings tile (`VynlQuickTileService`) | Implemented | Opens Now Playing honestly without faking playback state |
| App shortcuts (`res/xml/shortcuts.xml`) | Implemented | Static shortcuts for Search, Library & Now Playing |
| Deep links (`vynl://` scheme) | Implemented | Verified pure-Dart router wired through `VynlShell` |
| Adaptive + monochrome launcher icon (Android 13+) | Implemented | Added `<monochrome>` layer to `mipmap-anydpi-v26/ic_launcher.xml` |
| Bluetooth / headset controls & becoming-noisy pause | Implemented | `MediaSession` + `audio_session` active; awaits BT device test |
| Tablet & foldable layouts | Implemented | `NavigationRail` (`>= 600dp`), 2-col player (`>= 840dp`), tested at `960×800` |
| Android Auto, Home-screen widgets, Cast/DLNA, Android TV | Not started | Honestly deferred; not claimed supported |
| Codebase dead-code check, `.select` & `RepaintBoundary` optimizations | Implemented | `0` unreferenced Dart files; eliminated 200ms tick rebuilds in Library |
| Release docs (`THIRD_PARTY_NOTICES.md`, `RELEASE_READINESS.md`) & `.sha256` CI output | Implemented | Ephemeral signing kept until migration to `Vyxorix/Vynl` |
| Soft Modern Obsidian UI redesign & UX fixes | Implemented | AMOLED glow, floating pill dock, Light-mode text fix, Option A handoff + toggle, Search history, smooth `Ticker` progress, varied fallback art, real Audio Info sheet |
