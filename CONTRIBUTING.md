# Contributing to Vynl

Thank you for your interest in contributing to **Vynl**.

## 1. Non-Negotiable Project Boundaries

Before opening an issue or pull request, read:
- [AGENTS.md](AGENTS.md) — Engineering discipline, privacy constraints, and the strict **No Discovery / No Recommendations** product scope.
- [DESIGN.md](DESIGN.md) — Visual identity, typography, and theme standards.
- [ARCHITECTURE.md](ARCHITECTURE.md) — Module structure and dependency rules.
- [PRIVACY.md](PRIVACY.md) — Privacy-first guarantees.
- [TRADEMARK.md](TRADEMARK.md) — Brand and naming boundaries.

Contributions introducing analytics, telemetry, ads, mandatory login, or discovery/recommendation feeds will not be accepted.

## 2. Licensing & Dependencies

- All source contributions are licensed under **`GPL-3.0-only`** (see [LICENSE](LICENSE)).
- New dependencies in `pubspec.yaml` must:
  1. Solve a concrete milestone need that pure Dart/Flutter cannot cleanly address.
  2. Be actively maintained with a license compatible with `GPL-3.0-only`.
  3. Contain no tracking, telemetry, or unnecessary native dependencies.

## 3. Development Workflow

1. Check [ROADMAP.md](ROADMAP.md) to align work with the current milestone.
2. Consult [SKILLS.md](SKILLS.md) and read relevant `.agents/skills/*/SKILL.md` guidelines for specialized tasks.
3. Keep pull requests focused and small.
4. Ensure all local checks pass before submitting:
   ```bash
   dart format --output=none --set-exit-if-changed .
   flutter analyze --fatal-infos
   flutter test
   ```
5. Update relevant documentation (`ARCHITECTURE.md`, `DESIGN.md`, `PRIVACY.md`, `ROADMAP.md`) when behavior or structure changes.

## 4. Experimental Repository Notice

Vynl is currently iterating rapidly in its temporary experimental repository (`Vyxorix/Vynl-test`) to validate design and UX via CI-signed release APKs. Once the project owner finalizes the design direction, development will migrate cleanly to the permanent repository (`https://github.com/Vyxorix/Vynl`).
