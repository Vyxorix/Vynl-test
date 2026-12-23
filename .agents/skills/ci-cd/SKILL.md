---
name: ci-cd
description: Maintain Vynl's GitHub Actions pipelines, temporary ephemeral APK signing, artifact verification, and future production migration readiness.
---

# CI/CD Skill

Use this skill whenever editing `.github/workflows/`, Gradle signing hooks, APK verification scripts, or release documentation.

## Responsibilities

- Maintain `.github/workflows/android-experimental-build.yml` during Vynl's **Temporary Experimental CI/CD** phase.
- Ensure every push to `main` and manual `workflow_dispatch` runs formatting, static analysis, unit/widget tests, genuine release APK compilation, ephemeral per-build keystore signing, signature verification, and artifact upload.
- Guarantee zero signing credentials or keystores ever touch git history, workspace files, build logs, or uploaded artifacts.

## Required Workflow

1. Read `AGENTS.md` (Experimental Development Mode) and `README.md` before modifying CI/CD workflows.
2. Validate YAML syntax cleanly (e.g., `python3 -c 'import yaml; ...'` or action syntax checks) prior to pushing.
3. Verify the workflow executes cleanly in GitHub Actions after pushing, checking every step's output:
   - `dart format --output=none --set-exit-if-changed .`
   - `flutter analyze --fatal-infos`
   - `flutter test`
   - Ephemeral keystore generation & `::add-mask::` masking
   - `flutter build apk --release`
   - `apksigner verify` & `aapt2` release verification
   - Cleanup of temporary signing directory (`if: always()`)
   - Artifact upload (`actions/upload-artifact@v4`)
4. Never claim CI passed until the GitHub Actions run actually completes with `success`.

## Engineering Standards

- **Least privilege**: Set workflow `permissions: contents: read`. Never create GitHub Releases or tags during Experimental Mode.
- **Ephemeral signing isolation**:
  - Generate a fresh random keystore inside `${{ runner.temp }}/vynl-ephemeral-signing/` (outside `$GITHUB_WORKSPACE`) on every run.
  - Generate strong random passwords and alias, immediately register `::add-mask::` for every credential, never require user-provided secrets, and always delete the temporary directory (`if: always()`).
- **Genuine release verification**:
  - Run `apksigner verify --verbose --print-certs` and assert the certificate matches the ephemeral CI DN and is **not** `CN=Android Debug`.
  - Confirm `aapt2 dump badging` shows `com.vyxorix.vynl` and lacks `application-debuggable`.
- **Artifact naming & retention**: Include build number and short commit SHA in the artifact name (`vynl-android-experimental-b<run_number>-<sha>`), upload only the `.apk`, and retain for 14 days.

## Common Mistakes to Avoid

- Using `debug` builds (`flutter build apk --debug`) or silently falling back to debug signing keys.
- Creating keystores inside `$GITHUB_WORKSPACE` where artifact globs or `git status` could expose them.
- Forgetting to warn users in `README.md` / completion notes that ephemeral certs require uninstalling the prior APK before installing a new build.
- Prematurely configuring permanent production keystores, GitHub Releases, Play Store, or F-Droid workflows before design sign-off.

## Testing and Verification Requirements

- Confirm workflow YAML parses cleanly and executes end-to-end on GitHub Actions (`gh run list` / `gh run view`).
- Confirm uploaded artifact contains only the signed release `.apk` and no `.jks`, `.keystore`, or `key.properties` files.

## Project-Specific Constraints

- **Temporary Status**: Document clearly that this pipeline will be replaced upon migration to `https://github.com/Vyxorix/Vynl` with a persistent keystore via protected GitHub Actions Secrets, stable upgrade signing, and optional GitHub Releases.
