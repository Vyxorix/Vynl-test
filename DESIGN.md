# DESIGN.md — Vynl Visual Identity & Design System

Vynl's interface follows **Analog Precision**: warm tactile restraint paired with crisp editorial structure. It is designed exclusively for focused listening—never as an algorithmic feed or streaming storefront.

## 1. Visual Identity Principles

- **Own identity**: Do not imitate Spotify, YouTube Music, Apple Music, or Musify.
- **Music and typography first**: Album artwork, track titles, artist credits, and timestamps carry the visual weight. Chrome stays quiet.
- **Flat, structural surfaces**: Prefer deliberate surface stepping and `1dp` hairline dividers over heavy drop shadows, neon glows, glossy gradients, or overly rounded bubbly cards.
- **Disciplined geometry**: Sharp-yet-approachable corner radii (`4dp` for artwork/badges, `8dp` for buttons/list highlights, `12dp` for structural panels/sheets).
- **Zero visual clutter**: No promotional banners, upsells, discovery carousels, or animated confetti.

## 2. Color System & Themes

Vynl supports four appearance modes backed by three curated palettes:
1. **System** — Follows device brightness, with an optional toggle to use AMOLED true-black when the system is in dark mode.
2. **Light (Warm Paper)** — Clean daylight legibility without harsh sterile white glare.
3. **Dark (Slate Charcoal)** — Low-glare evening listening surface.
4. **AMOLED Dark (True Black)** — True `#000000` canvas for OLED battery savings and zero edge bloom.

### Core Palette Tokens

| Token | Light | Dark | AMOLED Dark | Usage |
| --- | --- | --- | --- | --- |
| `canvas` | `#F6F4EF` | `#111114` | `#000000` | Scaffold and primary background |
| `surface` | `#FFFFFF` | `#19191E` | `#0A0A0C` | Elevated panels, sheets, mini-player |
| `surfaceMuted` | `#EDEAE2` | `#23232A` | `#141418` | Secondary containers, segmented controls |
| `border` | `#DDD8CE` | `#2C2C35` | `#1F1F26` | `1dp` structural hairlines |
| `inkPrimary` | `#161618` | `#F3F2EE` | `#F5F4F0` | Primary titles, active icons |
| `inkSecondary` | `#5B5953` | `#A5A39B` | `#9F9D95` | Artists, metadata, secondary labels |
| `accent` | `#B84A24` | `#E06D44` | `#E4734A` | Burnished copper-terracotta primary action |
| `onAccent` | `#FFFFFF` | `#111114` | `#000000` | Text/icons placed on accent fills |
| `error` | `#B3261E` | `#F2B8B5` | `#F2B8B5` | Destructive actions and inline errors |

### Contrast Requirements
- Normal body and metadata text: **>= 4.5:1** contrast against its background.
- Large headlines and interactive icons/boundaries: **>= 3.0:1** contrast.
- Never layer translucent white/black text over raw album art without a verified scrim (`>= 60%` opacity or solid surface band).

## 3. Typography & Hierarchy

- **Clean sans-serif base** using system/platform typography with tight tracking on display headings and clear optical contrast between track title and artist/album metadata.
- **Tabular numerals (`FontFeature.tabularFigures()`)** are mandatory for track numbers, queue positions, durations, bitrates, and playback scrubbers so timestamps never jitter during playback.

| Role | Size / Line Height | Weight | Notes |
| --- | --- | --- | --- |
| `display` | `28sp / 34sp` | `600` (SemiBold) | Section titles, Now Playing title |
| `headline` | `20sp / 26sp` | `600` | View headers, album titles |
| `title` | `16sp / 22sp` | `500`–`600` | Track rows, cards, sheet headers |
| `body` | `14sp / 20sp` | `400` | Descriptions, settings copy |
| `label` | `12sp / 16sp` | `500` | Metadata, badges, nav labels (`tabularFigures` for numbers) |
| `mono/meta` | `11sp / 15sp` | `500` | Audio format, duration, sample rate |

## 4. Spacing, Layout & Components

- **Base grid**: `4dp` micro / `8dp` macro spacing rhythm (`8, 12, 16, 24, 32`).
- **Horizontal page margins**: `16dp` on compact phones (`< 600dp`), `24dp`–`32dp` on tablets/foldables.
- **Touch targets**: Minimum `48dp x 48dp` hit area for every interactive control (even when visual icon size is `20dp`–`24dp`).
- **Consistent component patterns**:
  - **List rows**: Leading square artwork (`48dp` with `4dp` radius) or tabular track index, 2-line title/artist column, trailing duration + single overflow menu trigger.
  - **Section headers**: Uppercase or crisp semibold header with optional right-aligned count/action—no decorative pill clutter.
  - **Mini-player (when audio engine ships)**: Docked flush above bottom navigation with `1dp` top hairline and thin `2dp` progress bar along its top edge.

## 5. Navigation Architecture (Strict Scope)

Primary top-level navigation has **exactly three destinations**:
1. **Home** — Personal library hub: recent listening activity, continue listening, liked songs, user playlists, albums/artists, and recently added local music (shown only when actual user data exists).
2. **Search** — Unified search bar querying local library and explicitly user-enabled sources only.
3. **Library** — Structured personal collection (All, Albums, Artists, Playlists, Liked, Folders).

Secondary utility access:
- **Profile & Settings** — Accessed via the top-bar listener/profile trigger opening a lightweight local profile summary sheet and full Settings view (Appearance, Privacy & Scope, About/License). There are no user accounts.

Explicit exclusions (see [AGENTS.md](AGENTS.md)): **No Discover tab**, **no recommendation rails**, **no trending charts**, **no radio/autoplay discovery screens**.

## 6. Responsive Layout & Motion

- **Compact (`< 600dp`)**: Single-column scroll views, bottom navigation bar (`NavigationBar`), full-screen modal sheet for Now Playing.
- **Medium / Expanded (`>= 600dp`)**: `NavigationRail` on the left, multi-column album/library grids (`maxCrossAxisExtent` balanced cleanly), split-pane Queue + Now Playing view where appropriate.
- **Animation philosophy**:
  - Short, physical curves (`150ms–250ms`, `Curves.easeOutCubic`) for state switches, sheet slides, and mini-player expansion.
  - Avoid gratuitous spring bounces, parallax tricks, or continuous background animations.
  - Respect `MediaQuery.disableAnimationsOf(context)` / reduced-motion preferences everywhere.
