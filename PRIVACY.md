# PRIVACY.md — Vynl Privacy Commitments

Vynl is built on a simple principle: **a music player should play your music without watching you**.

## 1. Core Privacy Guarantees

- **No accounts required**: Vynl does not require registration, login, phone numbers, or email addresses.
- **No analytics or telemetry**: Vynl collects zero usage metrics, playback telemetry, device fingerprinting, or behavioral events.
- **No crash-reporting SDKs**: Vynl includes no third-party crash reporters that automatically transmit device logs or stack traces.
- **No advertising or tracking SDKs**: Zero ad networks, attribution SDKs, or cross-app identifiers are permitted in the codebase.
- **No discovery or recommendation network traffic**: Because Vynl intentionally excludes music discovery and algorithmic recommendations, it never phones home to fetch trends, suggestions, or personalized feeds.
- **On-device storage by default**: Track indexes, playlists, queues, listening activity (shown on Home), and preferences remain strictly on your Android device.

## 2. Network & External Service Policy

- **Milestone 0 status**: Vynl makes **zero runtime network requests** and declares no internet or storage permissions yet.
- **Explicit user opt-in rule**: Any future external music source or metadata lookup must be disabled by default and triggered solely by explicit user configuration or action.
- **Service disclosure**: Every external endpoint or service integrated into Vynl must be documented below before shipping:

| Service / Endpoint | Purpose | Opt-in Required | Data Sent | Status |
| --- | --- | --- | --- | --- |
| *None* | No runtime network services integrated | N/A | None | Active (Milestone 0) |

*(Note: GitHub Actions runs purely at build time on source code to compile and ephemerally sign experimental APKs; it has no runtime presence inside the application.)*

## 3. Android Permissions Transparency

Vynl follows least-privilege Android permissions:
- **Current permissions (Milestone 0)**: None.
- **Future planned permissions**: Audio library read access (`READ_MEDIA_AUDIO` on Android 13+ / `READ_EXTERNAL_STORAGE` on older versions) and media foreground service permissions solely to index local audio files and maintain background playback controls.

## 4. Verifying Privacy Compliance

Every pull request adding dependencies, permissions, or network logic must satisfy `.agents/skills/privacy-audit/SKILL.md` before merging.
