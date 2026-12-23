---
name: testing
description: Write reliable unit, widget, and integration tests for Vynl while avoiding production stubs and relaxed assertions.
---

# Testing Skill

Use this skill whenever adding tests, fixing test failures, or designing testable boundaries across all milestones of Vynl.

## Responsibilities

- Ensure all business logic, state transitions, theme invariants, database DAOs, queue operations, and UI flows have clear automated coverage under `test/`.
- Keep test doubles (`Fake*`, `Mock*`) strictly confined inside `test/`—never inside `lib/`.
- Guard Vynl's non-negotiable rules with regression tests (e.g., verifying no discovery UI appears and AMOLED canvas remains true `#000000`).

## Required Workflow

1. Mirror the `lib/` path structure inside `test/` (for example, `lib/core/theme/vynl_theme.dart` -> `test/core/theme/vynl_theme_test.dart`).
2. Test pure domain/state logic first with fast unit tests, then add focused widget tests for presentation behavior.
3. Cover edge cases: empty libraries, missing metadata, narrow screens, text scaling, permission denial, and error states.
4. Run `flutter test` locally (when SDK is available) or inspect full CI test logs before reporting success.

## Engineering Standards

- **Independent deterministic tests**: Never rely on real network calls, system clocks without abstraction, or shared mutable global state across tests.
- **Meaningful assertions**: Assert observable behavior, semantics, and invariants—avoid brittle pixel snapshots or meaningless `expect(true, isTrue)` placeholders.
- **No skipped or weakened tests**: Never skip failing tests or relax assertions just to make CI green; fix the underlying defect.
- **Clean test helpers**: Keep helpers local to a test file unless shared across multiple tests in the same feature test folder.

## Common Mistakes to Avoid

- Putting mock data repositories into `lib/` so production builds accidentally show dummy songs.
- Pumping widgets without testing real user interactions (`tap`, `scroll`, theme switches, error retries).
- Claiming tests passed when `flutter test` could not run locally (always cite exact CI or local execution output).

## Testing and Verification Requirements

- Every pull request must pass:
  - `dart format --output=none --set-exit-if-changed .`
  - `flutter analyze --fatal-infos`
  - `flutter test`
- In environments without local Flutter/Dart SDK (such as Termux on Android), verify all checks through the GitHub Actions workflow run and inspect the complete job logs.

## Project-Specific Constraints

- **Verification honesty**: Never claim a feature is `Verified` in `ROADMAP.md` solely because tests compile or UI exists; verify full behavior end-to-end.
- **No Discovery Guardrails**: Include assertions confirming navigation and Home screens remain strictly free of discovery/recommendation artifacts.
