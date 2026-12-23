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
| Design system typography, spacing, colors & reusable component foundations | Implemented | `VynlColors`, `VynlSpacing`, `VynlTypography`, `VynlSurfacePanel`, `VynlEmptyState`, `VynlEmblem` |
| Adaptive three-tab shell (Home / Search / Library; strictly no Discover tab) | Implemented | `NavigationBar` (`< 600dp`) & `NavigationRail` (`>= 600dp`) with Android back history (`PopScope`) |
| Home, Search, and Library interfaces without fake tracks or recommendations | Implemented | Honest empty states and real restored session shortcut only |
| Persistent mini-player state & layout (idle/playing/paused/completed) | Implemented | Hidden on first launch / clear; restores last track paused (never auto-resumes); retains completed metadata |
| Full-player screen & controls layout | Implemented | Supports idle, playing, paused, completed states, scrubber, shuffle/repeat, clear, and Android back |
| Local Profile summary & Settings entry point | Implemented | Top-bar profile trigger -> local offline summary sheet -> Settings screen |
| System / Light / Dark / AMOLED + System-dark AMOLED persistence (`shared_preferences`) | Implemented | Persisted via `SharedPreferencesWithCache` and tested across cold restarts |
| Accessibility semantics, 48dp touch targets & responsive layout tests | Implemented | Covered in unit & widget tests; pending on-device verification of Phase 1 APK |

## Phase 2 — Local Media Indexing & Persistence

| Item | Status | Notes |
| --- | --- | --- |
| Drift (SQLite) database schema, DAOs & migrations | Not started | — |
| Android scoped audio permissions (`READ_MEDIA_AUDIO` / legacy `READ_EXTERNAL_STORAGE`) | Not started | — |
| Local audio metadata & album artwork indexer | Not started | — |
| Incremental rescan & folder inclusion/exclusion controls | Not started | — |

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
| Instant local library search | Not started | — |
| `MusicSourceProvider` plugin registry (opt-in only, disabled by default) | Not started | — |
| First explicitly user-enabled external source provider(s) | Not started | Must document endpoints in `PRIVACY.md` |

## Phase 6 — Polish, Accessibility, Privacy Audit & Production Migration

| Item | Status | Notes |
| --- | --- | --- |
| Full WCAG contrast, TalkBack semantics & reduced-motion audit | Not started | — |
| Full privacy & dependency license audit (`PRIVACY.md` verification) | Not started | — |
| Owner sign-off on finalized design & UX | Not started | Gate before permanent migration |
| Permanent repository (`Vyxorix/Vynl`) & persistent release signing setup | Not started | Deferred until design is finalized |
