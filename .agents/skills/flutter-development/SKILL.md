---
name: flutter-development
description: Build and maintain modular Dart and Flutter code following Vynl's architecture, strict lints, and dependency discipline.
---

# Flutter Development Skill

Use this skill whenever creating or modifying Dart files, Flutter widgets, application routing, or `pubspec.yaml` in Vynl.

## Responsibilities

- Maintain clean feature-first separation under `lib/features/<feature>/` (`domain`, `application`, `data`, `presentation`) and shared foundations in `lib/core/` and `lib/app/`.
- Implement state management cleanly: built-in Flutter primitives in Milestone 0, transitioning to `flutter_riverpod` in Milestone 1+ as documented in `ARCHITECTURE.md`.
- Keep widgets composable, shallow, and rebuild-conscious (`const` constructors, scoped listeners/selectors).
- Enforce `pubspec.yaml` dependency minimalism and `GPL-3.0-only` license compatibility.

## Required Workflow

1. Read `ARCHITECTURE.md` and `ROADMAP.md` to confirm your task fits the active milestone and module boundaries.
2. Inspect neighboring files in the target module before creating new abstractions.
3. Implement domain contracts before presentation widgets when adding new capabilities.
4. Keep `dart` code formatted and free of analyzer diagnostics (`flutter analyze --fatal-infos`).
5. Pair every non-trivial module with unit or widget tests in `test/` mirroring `lib/` paths.

## Engineering Standards

- **Dependency direction**: `presentation` -> `application` -> `domain` <- `data`. Never import another feature's `data/` or private UI widgets; never import `features/` from `core/`.
- **Modern Flutter APIs**: Use `package:material_ui/material_ui.dart` (the decoupled Flutter Material library in Flutter 3.47+) rather than deprecated `package:flutter/material.dart`, use `Color.withValues(alpha: ...)` instead of deprecated `withOpacity`, and use `CardThemeData` / `DialogThemeData` inside `ThemeData`.
- **Resource disposal**: Always dispose `AnimationController`, `ScrollController`, `TextEditingController`, `StreamSubscription`, and `FocusNode` instances cleanly.
- **No fake production logic**: Never ship hardcoded mock track lists or placeholder playback state in `lib/`.
- **Strict null-safety & typing**: Avoid `dynamic` and `as` casts unless validating external raw payloads at boundary layers.

## Common Mistakes to Avoid

- Adding `flutter_riverpod`, `drift`, or audio packages before their milestone begins.
- Putting business rules or database queries inside `Widget.build` or `State` classes.
- Using `BuildContext` across async gaps without checking `mounted`.
- Creating dozens of empty placeholder folders for future features.

## Testing and Verification Requirements

- `dart format --output=none --set-exit-if-changed .` must exit `0`.
- `flutter analyze --fatal-infos` must report zero issues.
- `flutter test` must pass for all existing and newly added unit/widget tests.

## Project-Specific Constraints

- **No Discovery**: Never add Discover destinations, recommendation providers, or trending/radio logic.
- **License Check**: Verify any new dependency uses an OSI-approved license compatible with `GPL-3.0-only` (MIT, BSD, Apache-2.0, MPL-2.0, GPL-3.0) and bundles no telemetry SDKs.
- **No Mandatory Auth**: All core app startup and local-library flows must function offline without accounts.
