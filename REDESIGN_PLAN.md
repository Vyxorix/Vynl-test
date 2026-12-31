# Vynl — Redesign & Continuation Handoff Plan

Saved on `2026-12-31` so work can resume seamlessly after `/compact` or in a new chat without losing any decision, constraint, bug, or roadmap item.

---

## 1. Current Repository State

- **Workspace**: `/data/user/0/ai.antigem/files/home/Vynl` (Termux on Android `aarch64`; no local `flutter`/`dart`/`java`/`gradle` — all format/analyze/test/APK builds run on GitHub Actions `Vyxorix/Vynl-test`).
- **Branch / HEAD**: `main` at `d6cae6b` (`d6cae6befa5b2a30ea5b12a89063cd47ba00c850`).
- **Latest CI Verification**: Run **#53** (`51791269589`) — `success`
  - Dependency audit: `95` total packages, `10` direct main (`audio_service 0.18.19`, `audio_session 0.2.4`, `cryptography 2.9.0`, `flutter`, `flutter_riverpod 3.5.0`, `just_audio 0.10.6`, `material_ui 1.14.0`, `path 1.9.1`, `shared_preferences 2.5.6`, `sqflite 2.4.8`), `0` flagged telemetry/ad/crash SDKs.
  - Formatting: `Formatted 114 files (0 changed)`
  - Static analysis: `No issues found!`
  - Tests: `61 tests passed.`
  - Release APK: `app-release.apk (61.5MB)`, `Verified using v2 scheme: true`
  - Artifact: `vynl-android-experimental-b53-d6cae6b` (`29,225,645` bytes, expires `2027-01-08T13:23:52Z`)
  - SHA-256: `3a8248c18ad75b70dba25c31a96476533022b647c35ce98622216621da81c3af` (`vynl-experimental-b53-d6cae6b.apk`)
- **Database Schema**: `LibraryDatabase.schemaVersion = 6` (`tracks` with `user_edited_fields`, `excluded_folders`, `scan_state`, `queue_snapshots`, `playlist_folders`, `playlists`, `playlist_entries`, `listening_history`, `downloads`, `lyrics`, `listening_events`).
- **Phase Statuses (`ROADMAP.md`)**:
  - Phases **0–2, 4, 5**: `Verified` (confirmed on device).
  - Phase **3**: `Implemented` (`onTaskRemoved` stops playback & clears notification while preserving saved track/queue/position paused).
  - Phases **6–11**: `Implemented` (awaiting user on-device verification of `b53`).
  - Note on Phase 10 Req #5 (**Recommendation controls**): Intentionally **N/A** per permanent No-Discovery rule.
  - Honestly deferred integrations (not claimed supported): Android Auto, Home-screen widgets, Cast/DLNA, Android TV.
- **Note**: This file (`REDESIGN_PLAN.md`) is left untracked on disk so writing it did not trigger an unnecessary CI APK build; commit it with the redesign code.

---

## 2. Non-Negotiable Rules & Preferences

- **Product Scope — No Discovery (`AGENTS.md` §3)**: Exactly **3 tabs** (`Home`, `Search`, `Library`). Never add a Discover tab, algorithmic recommendations, trending charts, "Made for you", endless radio, or discovery background network calls.
- **Consumer Product UI**: Never put phase/milestone labels, package IDs, unbuilt placeholders, privacy/no-discovery manifesto cards, single-source `"Scope:"` chips, or redundant `SnackBar`s in user-facing UI.
- **Privacy & Licensing**: `GPL-3.0-only`, zero analytics/telemetry/crash/ad SDKs, no mandatory accounts, zero background network calls. `LRCLIB` (`https://lrclib.net`) is strictly opt-in (off by default).
- **Stop Playback on Recents Swipe-Away**: Keep `VynlAudioHandler.onTaskRemoved()` halting playback and removing notification while saving track/queue/position paused.
- **CI Lint & Test Gotchas**:
  - Import `package:material_ui/material_ui.dart` (NOT `package:flutter/material.dart`).
  - Use `GlobalMaterialLocalizations.delegates` exported by `material_ui` (do NOT add separate `flutter_localizations` dep).
  - In `testWidgets`, use `databaseFactory = databaseFactoryFfiNoIsolate;` and avoid `dart:io` temp dir creation/deletion inside `FakeAsync`.
  - Riverpod 3: leave `overrides: [` untyped; avoid duplicate `(_, _)` wildcards and unused `dart:async` imports.
  - Use `MediaQuery.disableAnimationsOf(context)` to respect reduced motion everywhere.
  - Enforce `>= 48dp × 48dp` touch targets and `>= 4.5:1` WCAG AA contrast.
  - Never modify uploaded files under `.antigem/uploads/`.
- **Do NOT touch CI signing yet**: Keep temporary ephemeral keystore signing in `.github/workflows/android-experimental-build.yml` until **after** the UI redesign is finished and we migrate to `Vyxorix/Vynl`.

---

## 3. Approved Redesign Spec — "Soft Modern Obsidian"

Approved on `2026-12-31`. Replaces the earlier wait-for-reference hold in `DESIGN.md` (update `DESIGN.md` when starting implementation).

### Reference Mockups (Saved in Artifact Dir)
- Revised Home (clean — no 2×2 shortcut grid):
  `/data/user/0/ai.antigem/files/home/.gemini/antigravity-cli/brain/5c334960-72ff-49e4-bda2-397ae2ce5200/vynl_obsidian_home_clean_1798724608753.jpg`
- Now Playing:
  `/data/user/0/ai.antigem/files/home/.gemini/antigravity-cli/brain/5c334960-72ff-49e4-bda2-397ae2ce5200/vynl_obsidian_player_1798723415078.jpg`
- Library:
  `/data/user/0/ai.antigem/files/home/.gemini/antigravity-cli/brain/5c334960-72ff-49e4-bda2-397ae2ce5200/vynl_obsidian_library_1798723407761.jpg`
- *(Earlier Home v1 kept only for history — superseded by `vynl_obsidian_home_clean_1798724608753.jpg`.)*

### Visual System & Colors
- **Default Theme**: Pure `#000000` AMOLED Obsidian with Dark (`#111114`) and Light (`#F4F2EC`) variants + System mode.
- **Surfaces**: Dark obsidian elevated panels (`#0E0E12` / `#16161C` on AMOLED), frosted glass-lite floating bars (`rgba(18,18,24,0.80)` with subtle `BackdropFilter` blur where smooth), `1px` translucent hairline borders (`rgba(255,255,255,0.09)` dark / `rgba(22,22,24,0.10)` light).
- **Geometry**: Smooth rounded corners — `20dp` hero card, `14dp–15dp` tiles/cards, `10dp–12dp` list artwork, `24dp` Full Player artwork, `999dp` full-pill floating mini-player & bottom dock.
- **Dynamic Album-Art Glow & Accent Tinting**:
  - Derive subtle accent & two-tone ambient aura colors locally from the active track's embedded artwork (no network, no heavy blocking — compute/cache downscaled pixel average/buckets off hot scroll path).
  - Keep AMOLED canvas true `#000000` underneath; keep glow soft and restrained (never neon/garish).
  - Fallback fixed burnished copper-terracotta accent (`#E4734A` AMOLED / `#E06D44` Dark / `#B84A24` Light) when no artwork exists.
- **Higher Secondary Text Contrast (Explicit User Critique)**:
  - **AMOLED (`#000000`)**: `inkPrimary = #F5F4F0`, `inkSecondary = #B0AFB8` (`~9.5:1` vs `#000000`).
  - **Dark (`#111114`)**: `inkPrimary = #F3F2EE`, `inkSecondary = #B8B6AE` (`~8.9:1` vs `#111114`).
  - **Light (`#F4F2EC`)**: `inkPrimary = #161618`, `inkSecondary = #4A4842` (`~8.2:1` vs `#F4F2EC`).
- **Light Mode Invisible Text Bug Fix (Explicit User Report)**:
  - In `lib/core/theme/vynl_typography.dart`, apply `baseText.apply(bodyColor: colors.inkPrimary, displayColor: colors.inkPrimary)` and explicitly color **every** `TextTheme` style (`titleLarge`, `titleSmall`, `bodyLarge`, `labelLarge`, etc. — not just the 7 currently overridden).
  - Audit all screens for any hardcoded light colors or low-contrast styles in Light mode; add widget test asserting Light-mode text colors resolve dark against Light canvas/surface.

### Screen-by-Screen Decisions
1. **Home Screen**
   - **Remove** the 2×2 `Songs / Albums / Playlists / Liked` shortcut grid (those live exclusively in **Library**).
   - Keep **Home** calm and personal:
     1. Minimal top bar (`VynlEmblem` + `"Vynl"` + profile avatar trigger).
     2. **Continue listening** card (see Option A Handoff rules below).
     3. **Pinned playlists** horizontal shelf (3-up rounded cover tiles).
     4. **Recently played** rows (with subtle tabular durations, no thick dividers).
     5. **Recently added** rows with `See all` action jumping to Library → Songs.
   - **Zero** technical codec/bitrate badges on Home.

2. **Continue Listening vs. Mini-Player — Option A Handoff (Approved)**
   - **First-ever launch** (no saved session): **Neither** `Continue listening` **nor** the mini-player appears.
   - **Cold reopen with a saved session** (when Settings toggle is ON): Show **`Continue listening` ONLY** at the top of Home (`remaining time` / progress + cover + Resume + optional subtle `×` dismiss). **Keep the mini-player HIDDEN** until the user explicitly starts playback in the current session (e.g., taps Resume or taps any song).
   - **The instant the user taps Resume or any song**:
     - Track `hasStartedPlaybackInSession = true` in `PlaybackController` (runtime flag, NOT persisted — resets to `false` on next cold launch!).
     - **`Continue listening`** smoothly animates out (`AnimatedSize` + `AnimatedOpacity`, ~`260ms`, `Curves.easeOutCubic`, instant when `disableAnimations` is true).
     - **Floating pill Mini-player** slides smoothly into view!
     - Never display the same active track in both `Continue listening` and Mini-player.
   - **Settings Toggle**: Add `StorageKeys.showContinueListening` (`bool`, default `true`) — **"Show Continue listening on Home"** in Settings (still persists last session internally so Resume works when picking a song or reopening later if re-enabled).
   - **Dismiss Button**: Optional subtle `×` icon on the `Continue listening` card to hide the current paused card cleanly for that launch without permanently disabling the setting.

3. **Floating Mini-Player & Balanced 3-Tab Pill Navigation**
   - **Mini-player**: Hovering pill (`height ~56dp`, `borderRadius: 999`, translucent obsidian glass-lite fill, `1px` border, tiny round art, title/artist, play/pause, next, thin `2dp` glowing progress hairline along bottom edge, swipe-to-skip preserved).
   - **Bottom Navigation Bar**: Hovering slim pill (`height ~52dp`, `borderRadius: 999`, side margin `12–16dp`, bottom margin above `SafeArea`, frosted obsidian surface with `1px` border) with **EXACTLY 3 equal-weight destinations**: `Home`, `Search`, `Library`.
   - **Navigation Balance Fix (Explicit User Critique)**: Give `Home`, `Search`, and `Library` equal optical weight — matched filled/bold active icons, crisp balanced inactive stroke weight, uniform `11sp` labels (`w500` → `w600`), and a crisp sliding pill highlight indicator.

4. **Search Screen — Past Searches History (Explicit User Request)**
   - Persist local-only recent search queries in `StorageKeys.recentSearchQueries` (JSON string list, max ~12–20 deduplicated items, newest first, saved when user submits query or taps a result — NEVER sent anywhere, cleared via **Clear all** or privacy/reset if desired).
   - When the search bar is empty, show **Recent searches**:
     - **`Clear all`** action button in section header.
     - **Long-press (hold) a single past search item** → shows inline **Remove** button / action sheet to delete just that one entry (no `SnackBar`).

5. **Library Screen**
   - All category browsing (`Songs`, `Albums`, `Artists`, `Playlists`, `Folders`, `Liked`) lives here exclusively in sleek rounded pill filter chips.
   - Keep `Play` / `Shuffle` pill strip, multi-select batch actions, and Folder `Select all / Deselect all`.
   - Highlight the currently playing track with a subtle card tint and animated 3-bar equalizer indicator (pauses when paused or under reduced motion).

6. **Deterministic Varied Fallback Artwork (Explicit User Critique)**
   - For tracks/albums without embedded cover art, replace single flat gray icon boxes in `VynlArtwork` with deterministic, tasteful two-tone gradient + subtle glyph covers hashed from album/artist name (cobalt, emerald, slate-silver, plum, ochre, muted terracotta, sage, deep indigo — cohesive, never garish, zero flicker).

7. **Full Player — Silky-Smooth Progress Bar + Audio Quality Info Sheet (Explicit User Requests)**
   - **Smooth `Ticker`-interpolated progress bar** (fixes "teleporting" scrubber!):
     - Create a small reusable controller/widget using `Ticker` (active **only** while `status == PlaybackStatus.playing`, widget is mounted/visible, app is foregrounded, and `!MediaQuery.disableAnimationsOf(context)`).
     - Interpolates smoothly at 60/120fps from `lastReportedPosition + (now - lastReportedAt) * speed`, clamped to `[0, duration]`, re-syncing cleanly on every `AudioEngineEvent` (seek, pause, buffer, track change, complete).
     - Use for **both** the Full Player scrubber AND the Mini-player `2dp` hairline progress bar.
   - **Real Audio Quality Badge & Audio Info Sheet** (no clutter on Home!):
     - Add a quiet, tappable metadata pill under the artist on Full Player (e.g., `FLAC · 24-bit · 96 kHz` or `OPUS · 256 kbps` — **only real extracted metadata**, never guessed or faked!).
     - Extend Android `LocalAudioBridge.kt` metadata extraction + SQLite `tracks` table (`schemaVersion = 7` via lossless `onUpgrade` `ALTER TABLE`!) to store optional real `mime_type`, `bitrate_bps`, `sample_rate_hz`, `bits_per_sample`, `channel_count` where Android `MediaMetadataRetriever` / `MediaExtractor` exposes them.
     - Tapping the badge opens a sleek **Audio Info** bottom sheet: format/codec, bitrate, sample rate, bit depth, channels, file size, file path, active audio output device (`AudioEffectsBridge`), and EQ/DSP state.
   - Bottom 4-pill utility dock on Full Player: `Lyrics`, `EQ`, `Sleep` (wired in post-redesign feature pass; until Sleep timer ships, keep only real working pills — `Lyrics`, `EQ`, `Queue`, `Speed` — per no-placeholder rule!), `Queue`.

---

## 4. Queued Post-Redesign Features (User Confirmed: "we will add them all")

Implement **after** the Soft Modern Obsidian redesign is built and verified (note: dynamic album-art tinting already ships inside the redesign!):
1. **Sleep timer** (15 / 30 / 45 / 60 min / end of track with gentle 5s fade-out; then add `Sleep` pill to Full Player dock!).
2. **A–B loop & timestamp bookmarks** (persisted per track in SQLite).
3. **Smart local rule-based playlists** (pure SQLite queries over user's own library: *Never played*, *Most played this month*, *Recently added*, *Long tracks*, *High-res / lossless* — zero recommendations!).
4. **Home-screen Now Playing widget** (`AppWidgetProvider` + `RemoteViews` synced with `VynlAudioHandler`).
5. **Gapless playback & crossfade toggle** (real `just_audio` / ExoPlayer tuning where supported).
6. **Play-count & listening-time sorting** in Library (backed by existing `listening_events` table).
7. **Optional ReplayGain / loudness normalization** reading embedded ReplayGain tags from local FLAC/MP3/Opus files.

*(Update `ROADMAP.md` & `PRIVACY.md` cleanly as each ships; keep zero fake stubs and zero discovery!)*

---

## 5. Production Migration Plan (Final Step After Redesign + Features)

Do **not** do this until the owner explicitly confirms design & feature completion:
1. Migrate cleanly from temporary repo `https://github.com/Vyxorix/Vynl-test` to permanent repo `https://github.com/Vyxorix/Vynl`.
2. Replace temporary ephemeral per-build keystore signing in CI with a **persistent offline release keystore** stored base64-encoded inside **GitHub Repository Secrets** (`VYNL_SIGNING_STORE_BASE64`, `VYNL_SIGNING_STORE_PASSWORD`, `VYNL_SIGNING_KEY_ALIAS`, `VYNL_SIGNING_KEY_PASSWORD`) — `android/app/build.gradle.kts` already reads `VYNL_SIGNING_*` env vars!
3. Keep `rm -rf` cleanup (`if: always()`), `.sha256` generation, dependency audit, and `aapt2 dump permissions`.
4. Tag formal releases & publish GitHub Releases only on explicit owner approval.
5. Reference: `RELEASE_READINESS.md` Section 4.

---

## 6. Pending On-Device Test Summary (`b53`)

Phases 6–11 are still `Implemented` awaiting user confirmation on hardware (uninstall prior ephemeral APK first):
- Shell/nav height (`56dp`), tablet/foldable `NavigationRail`, adaptive + monochrome icon.
- Library scan/sort/filter, folder `Select all / Deselect all`, first-tap mini-player, `onTaskRemoved` stop playback, Bluetooth controls & disconnect pause.
- Phase 6: Music sources (local protected), Unified Search filter chips.
- Phase 7: LRCLIB off by default, opt-in synced lyrics + offset + `.lrc` import + protected metadata edit.
- Phase 8: 10-band EQ (`DynamicsProcessing`/fallback), custom presets, bass boost/virtualizer, per-device profiles, lazy `RECORD_AUDIO` foreground visualizer.
- Phase 9: Real stats/heatmap/recap, local profile + avatar, Private session, Reset stats.
- Phase 10: Searchable Settings, live network banner, Arabic RTL + 2.0× font scale, JSON & encrypted `.vynlbackup` export/restore, PIN/biometric app lock, Privacy & Licenses pages.
- Phase 11: App shortcuts, Quick Settings tile, `vynl://` deep links, `.sha256` checksum.

---

## 7. Exact Next Steps When Resuming

1. Confirm with the user whether to start implementing the **Soft Modern Obsidian** redesign immediately (or tweak anything in the plan first).
2. Update `DESIGN.md` to match Section 3 above.
3. Implement the redesign cleanly in modular batches:
   - Batch A: `vynl_colors.dart`, `vynl_typography.dart` (Light mode fix + higher secondary contrast), `vynl_theme.dart`, `storage_keys.dart` (`showContinueListening`, `recentSearchQueries`), `vynl_artwork.dart` (deterministic varied fallback palettes), `artwork_palette.dart` (local dynamic accent/glow extractor cached per artwork path).
   - Batch B: `playback_controller.dart` (`hasStartedPlaybackInSession` + dismiss flag), `smooth_progress.dart` (`Ticker`-interpolated progress helper), `vynl_shell.dart` + `mini_player.dart` (floating pill mini-player + balanced 3-tab floating pill dock + Option A visibility animation).
   - Batch C: `home_screen.dart` (remove 2×2 grid, Option A `Continue listening` + `AnimatedSize`/`AnimatedOpacity` + `×` dismiss, Pinned playlists, Recently played, Recently added), `search_screen.dart` (recent searches with **Clear all** + **long-press → Remove**), `library_screen.dart` (playing row highlight + animated EQ bars, sleek pills).
   - Batch D: `full_player_screen.dart` (ambient art glow, smooth `Ticker` scrubber, tappable real-metadata audio quality badge + **Audio Info** sheet backed by optional real `schema v7` metadata fields from `LocalAudioBridge.kt`), `settings_screen.dart` (**Show Continue listening on Home** toggle).
   - Batch E: Unit & widget tests (Light mode text contrast, Option A handoff first-launch / reopen / resume / toggle-off / dismiss, Search history clear-all & long-press single delete, smooth progress math, `VynlArtwork` deterministic fallback, `v1 → v7` migration if schema bumped) + push + verify green CI APK + checksum.
4. Then implement the 7 remaining queued features from Section 4 in clean, CI-verified passes.
5. Finally migrate to `Vyxorix/Vynl` with persistent GitHub Secrets signing.
