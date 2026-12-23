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
| Core governance & product-scope docs (`AGENTS.md`, `ARCHITECTURE.md`, `DESIGN.md`, `PRIVACY.md`, `ROADMAP.md`, `CONTRIBUTING.md`, `TRADEMARK.md`, `README.md`) | Implemented | Pending final CI verification on push |
| Modular Agent Skills system (`SKILLS.md` + 9 `.agents/skills/*/SKILL.md` modules) | Implemented | Explicitly documented manual skill access |
| Minimal Flutter + Android Kotlin DSL foundation (`com.vyxorix.vynl`) | Implemented | Theme tokens (Light/Dark/AMOLED) & foundation screen; no player stubs |
| Unit & widget tests for foundation and themes | Implemented | Verified via CI `flutter test` on push |
| Temporary experimental CI/CD with ephemeral per-build keystore signing & APK artifact upload | Implemented | Verified via live GitHub Actions workflow execution |

## Phase 1 — Design System, App Shell & Navigation

| Item | Status | Notes |
| --- | --- | --- |
| Design system typography, spacing & component primitives | Not started | — |
| Adaptive navigation shell (Home / Search / Library / Settings; no Discover tab) | Not started | — |
| Persistent theme selection (`shared_preferences`) across Light / Dark / AMOLED | Not started | — |
| Mini-player container & Now Playing modal surface geometry | Not started | — |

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
