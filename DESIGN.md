# DESIGN.md — Vynl Visual Identity & Design System

Vynl's interface follows **Soft Modern Obsidian**: pure AMOLED true-black depth, restrained album-art ambient glow, smooth rounded surfaces, crisp high-contrast typography, and sleek floating pill controls. It is built exclusively for focused listening—never as an algorithmic feed or streaming storefront.

## 1. Visual Identity Principles

- **Own identity**: Original calm consumer music player—never imitating Spotify, YouTube Music, or Apple Music.
- **Music and typography first**: Album artwork, titles, artists, and tabular timestamps lead; chrome stays quiet.
- **Soft obsidian depth**: Elevated dark surfaces (`#0E0E12` / `#16161C`), frosted glass-lite floating bars, and `1px` translucent hairline borders instead of heavy shadows or neon glows.
- **Disciplined rounded geometry**: `10dp`–`12dp` list artwork, `14dp`–`18dp` cards/sheets, `20dp` hero card, `24dp` Full Player artwork, `999dp` floating pill mini-player & navigation dock.
- **Subtle dynamic album-art glow**: Derived locally on-device from the active cover art; keeps AMOLED true `#000000` underneath and falls back to Vynl's burnished copper-terracotta accent when no art exists.

## 2. Color System & Themes

Vynl supports four appearance modes backed by three curated palettes (all verified `>= 4.5:1` WCAG AA contrast, with boosted secondary inks):

1. **AMOLED Dark (True Black — default-ready)** — `#000000` canvas for zero edge bloom.
2. **Dark (Slate Charcoal)** — `#111114` low-glare evening canvas.
3. **Light (Warm Paper)** — `#F4F2EC` daylight canvas with dark inks enforced across every `TextTheme` role.
4. **System** — Follows device brightness, with an optional toggle to map dark mode to pure AMOLED black.

| Token | Light | Dark | AMOLED Dark | Usage |
| --- | --- | --- | --- | --- |
| `canvas` | `#F4F2EC` | `#111114` | `#000000` | Scaffold and base canvas |
| `surface` | `#FFFFFF` | `#19191F` | `#0E0E12` | Cards, sheets, elevated rows |
| `surfaceMuted` | `#E7E3DA` | `#24242D` | `#16161C` | Secondary controls, tracks |
| `border` | `#D8D4CA` | `#2F2F3A` | `#24242E` | `1dp` structural hairlines |
| `inkPrimary` | `#161618` | `#F3F2EE` | `#F5F4F0` | Titles, active icons |
| `inkSecondary` | `#4A4842` | `#B8B6AE` | `#B0AFB8` | Artists, metadata, durations (`>= 8:1`) |
| `accent` | `#B84A24` | `#E06D44` | `#E4734A` | Default accent when no artwork tint applies |
| `onAccent` | `#FFFFFF` | `#111114` | `#000000` | Text/icons on solid accent fills |
| `error` | `#B3261E` | `#F2B8B5` | `#F2B8B5` | Destructive actions and inline errors |

## 3. Typography & Hierarchy

- **Clean sans-serif** base applying `bodyColor` and `displayColor` to every `TextTheme` role (guaranteeing zero washed-out/invisible text in Light mode).
- **Tabular numerals (`FontFeature.tabularFigures()`)** on track indexes, durations, scrubbers, stats, and counts.

## 4. Navigation & Launch Handoff Rules

Primary navigation has **strictly three equal-weight destinations**:
1. **Home** — Calm personal hub (no `Songs / Albums / Playlists / Liked` shortcut grid, no codec badges): **Continue listening** (Option A handoff), **Pinned playlists**, **Recently played**, **Recently added**.
2. **Search** — Local & explicitly enabled source search, plus **Recent searches** with **Clear all** and **long-press → Remove** single entry.
3. **Library** — All category browsing (`Songs`, `Albums`, `Artists`, `Playlists`, `Folders`, `Liked`), sorting/filtering, multi-select, and folder controls.

### Option A Handoff (`Continue listening` vs. Mini-player)
- **First-ever launch** (no saved session): Neither **Continue listening** nor the **mini-player** appears.
- **Cold reopen with a saved session** (when **Show Continue listening on Home** is ON): Show **Continue listening** only; the **mini-player stays hidden**.
- **Tap Resume or any song**: **Continue listening** collapses smoothly (`AnimatedSize` + `AnimatedOpacity`, ~`260ms easeOutCubic`) while the **floating pill mini-player** slides in—zero duplication.
- **Settings toggle**: **Show Continue listening on Home** (default ON) hides the card without discarding saved playback position.

## 5. Responsive Layout, Motion & Accessibility

- **Compact (`< 600dp`)**: Floating frosted pill mini-player (`~56dp`) hovering above a slim frosted pill `NavigationBar` (`56dp`, balanced icon weights, sliding pill indicator).
- **Medium / Expanded (`>= 600dp`)**: `NavigationRail` on the left, 2-column `FullPlayerScreen` on wide viewports, balanced `maxContentWidth`.
- **Smooth playback progress**: Lightweight `Ticker` interpolates mini-player hairline and Full Player scrubber between discrete `just_audio` position updates (stops when paused, hidden, backgrounded, or under reduced motion).
- **Audio Info**: Full Player displays a quiet, tappable real-metadata quality pill (codec, bitrate, sample rate, bit depth, channels, output device, EQ status).
- **Touch targets & motion**: Minimum `48dp × 48dp` interactive targets; honor `MediaQuery.disableAnimationsOf(context)` everywhere.
- **No Discovery**: No Discover tab, recommendation rails, trending charts, or autoplay-similar-tracks radio (see [AGENTS.md](AGENTS.md)).
