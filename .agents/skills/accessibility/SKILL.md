---
name: accessibility
description: Ensure Vynl meets contrast, touch-target, screen-reader (TalkBack), text-scaling, and reduced-motion accessibility standards.
---

# Accessibility Skill

Use this skill whenever building interactive widgets, player controls, navigation bars, themes, or media artwork overlays in Vynl.

## Responsibilities

- Maintain readable WCAG contrast across Light, Dark, and AMOLED themes (`>= 4.5:1` normal text, `>= 3.0:1` large text, icons, and interactive boundaries).
- Ensure full TalkBack screen-reader usability, focus traversal, and `48dp x 48dp` minimum touch targets across all controls.
- Respect system reduced-motion and font-scaling accessibility settings.

## Required Workflow

1. Check text/background contrast ratios for every color pair defined in `DESIGN.md` / `VynlColors`.
2. Wrap icon-only buttons, sliders, custom controls, and artwork actions with explicit semantic labels (`tooltip`, `Semantics`, `semanticLabel`).
3. Test widget trees under high `MediaQuery.textScaler` values (`1.5x`–`2.0x`) and `disableAnimations = true`.
4. Verify TalkBack focus order and announcements on real Android builds when testing UI milestones.

## Engineering Standards

- **Touch targets**: Enforce minimum `48dp x 48dp` hit boxes via `MinimumSize` / `IconButton` constraints / `MaterialTapTargetSize.padded`.
- **Meaningful labels**: Never leave icon buttons (`Play`, `Pause`, `Next`, `Previous`, `Shuffle`, `Repeat`, `Theme mode`) without clear localized/readable labels; use `MergeSemantics` on multi-line track rows so TalkBack reads `"Track Title, Artist, 3 minutes 42 seconds"` cohesively instead of fragmented fragments.
- **Color is never the sole cue**: Pair active states (such as active shuffle/repeat or selected theme) with clear visual indicators (`Icons`, borders, weight/state semantics), not color shifts alone.
- **Motion safety**: Query `MediaQuery.disableAnimationsOf(context)` and skip/shorten non-essential transitions when enabled.
- **Scrims over artwork**: Never place text over album art without a verified contrast scrim or opaque backing surface.

## Common Mistakes to Avoid

- Shrinking `IconButton` visual sizes with `constraints: BoxConstraints()` below `48x48dp`.
- Placing fixed-height containers (`height: 56`) around text that wraps and clips when font scaling increases.
- Forgetting `Semantics(liveRegion: ...)` or proper slider labels for playback scrubbers (`"Playback position, 1:24 of 3:50"`).
- Hiding critical controls behind hover-only or gesture-only interactions with no tap/TalkBack alternative.

## Testing and Verification Requirements

- Write unit tests validating color contrast ratios (`>= 4.5:1` for primary/secondary inks on canvas & surface) for Light, Dark, and AMOLED themes.
- Write widget tests checking `Semantics` labels, minimum tap target dimensions (`>= 48.0`), and zero overflow errors under enlarged `TextScaler`.

## Project-Specific Constraints

- **AMOLED Contrast Balance**: Keep borders and secondary inks crisp on `#000000` AMOLED surfaces without resorting to harsh pure `#FFFFFF` glare or invisible `#222222` low-contrast text.
