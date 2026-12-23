---
name: ui-ux-design
description: Design Vynl screens, themes, typography, motion, and responsive layouts with Vynl's Analog Precision identity and no-discovery navigation.
---

# UI/UX Design Skill

Use this skill whenever designing screens, components, theme tokens, typography, icons, navigation shells, or animations for Vynl.

## Responsibilities

- Preserve Vynl's **Analog Precision** visual identity defined in `DESIGN.md`—warm editorial clarity with zero template clutter.
- Support all four appearance modes equally: **System**, **Light (Warm Paper)**, **Dark (Slate Charcoal)**, and **AMOLED Dark (True Black `#000000`)**, plus the System-dark AMOLED toggle.
- Design responsive layouts spanning compact Android phones (`< 600dp`), foldables, and tablets (`>= 600dp`).
- Ensure primary navigation stays strictly aligned with Vynl's three primary destinations (**Home**, **Search**, **Library**) plus top-bar **Profile & Settings** access.

## Required Workflow

1. Review `DESIGN.md` color tokens, typography scale, spacing grid, and radius specs before writing UI code.
2. Build real functional widgets driven by typed theme/app state—avoid static screenshot mockups during Experimental Development Mode.
3. Verify visual hierarchy across Light, Dark, and AMOLED themes before finalizing any screen.
4. Check layout behavior under large text scaling (`textScaler` >= 1.5x) and narrow widths (`320dp`).

## Engineering Standards

- **Surface & Geometry**: Prefer `1dp` structural hairlines (`VynlColors.border`) and stepped surfaces over drop shadows, neon glows, or decorative gradients. Use `4dp` radii for artwork/tags, `8dp` for interactive controls, and `12dp` for sheets/panels.
- **Typography**: Apply `FontFeature.tabularFigures()` to every numeric duration, track number, queue index, bitrate, and sample rate.
- **Restrained Motion**: Keep transitions crisp (`150ms–250ms`, `Curves.easeOutCubic`) and respect `MediaQuery.disableAnimationsOf(context)`.
- **Navigation Discipline**: Home shows only personal library activity and local shortcuts; Search queries only local music and explicitly user-enabled sources.

## Common Mistakes to Avoid

- Copying Spotify, YouTube Music, Apple Music, or Musify layouts, pill carousels, or glowing gradients.
- Adding a Discover tab, "For You" shelves, trending feeds, or autoplay recommendations.
- Hardcoding hex colors inside widgets instead of reading `VynlColors` / `Theme.of(context)`.
- Using `#121212` or dark gray as the AMOLED canvas instead of true `#000000`.

## Testing and Verification Requirements

- Add widget tests verifying theme rendering across Light, Dark, and AMOLED modes.
- Test overflow resilience under constrained viewports and elevated text scale factors.
- Verify manually on real release APK builds installed on Android hardware during design iteration.

## Project-Specific Constraints

- **No Discovery UI**: Explicitly test/assert that no discovery feeds or recommendation prompts exist.
- **Experimental Design Mode**: Iterate cleanly so visual structures remain decoupled from temporary experimental repo details for later migration to `Vyxorix/Vynl`.
