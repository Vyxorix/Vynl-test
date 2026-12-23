---
name: privacy-audit
description: Audit dependencies, permissions, network requests, storage, and product scope to preserve Vynl's privacy-first and no-discovery guarantees.
---

# Privacy Audit Skill

Use this skill before adding any package dependency, Android permission, network client, external `MusicSourceProvider`, or Home/Search feature.

## Responsibilities

- Enforce every commitment in `PRIVACY.md` and the strict **No Discovery System** rule in `AGENTS.md`.
- Audit transitive and direct Dart/Android dependencies for hidden telemetry, analytics, crash reporters, ad SDKs, or proprietary binaries.
- Verify every network request is strictly opt-in, user-triggered, and documented in `PRIVACY.md`.

## Required Workflow

1. Inspect `pubspec.yaml`, `pubspec.lock`, and `android/app/build.gradle.kts` for newly added packages or native libraries.
2. Check every package's license (`GPL-3.0-only` compatibility) and source repository for analytics/telemetry calls or proprietary native blobs.
3. Inspect `android/app/src/main/AndroidManifest.xml` to verify only strictly necessary permissions are declared.
4. Search new code for HTTP clients, background timers/workers, or endpoints and verify each complies with user opt-in rules.
5. Update `PRIVACY.md`'s service disclosure ledger whenever an external service is introduced or modified.

## Engineering Standards

- **Zero passive telemetry**: No Firebase, Crashlytics, Sentry, Google Analytics, Amplitude, Mixpanel, Facebook SDK, or custom diagnostics pings.
- **Zero hidden network activity**: Local library playback must work seamlessly in Airplane Mode with zero failed background requests.
- **No discovery endpoints**: Reject any endpoint or logic fetching "recommended", "trending", "discover", "related artists", or "radio" payloads.
- **On-device retention**: Keep listening history, playlists, and search history strictly local, with clear user controls to clear local history.

## Common Mistakes to Avoid

- Adding `INTERNET` permission before Milestone 5 requires explicitly user-enabled network sources.
- Bundling third-party plugins whose transitive Android dependencies pull Google Play Services Measurement or proprietary ad identifiers.
- Assuming an "anonymous ping" or "crash metric" is acceptable without consent (it is strictly forbidden).

## Testing and Verification Requirements

- Verify `AndroidManifest.xml` declares zero unneeded permissions.
- Verify tests confirm core startup and local features operate cleanly with zero network dependencies.
- Record privacy review status explicitly in PR descriptions when adding packages or permissions.

## Project-Specific Constraints

- **Product Boundary**: Vynl never recommends music. Any feature resembling algorithmic discovery fails privacy and scope audit immediately.
- **License Boundary**: All shipped dependencies must allow redistribution under `GPL-3.0-only`.
