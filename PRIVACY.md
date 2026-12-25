# PRIVACY.md — Vynl Privacy Commitments

Vynl is built on a simple principle: **a music player should play your music without watching you**.

## 1. Core Privacy Guarantees

- **No accounts required**: Vynl does not require registration, login, phone numbers, or email addresses.
- **No analytics or telemetry**: Vynl collects zero usage metrics, playback telemetry, device fingerprinting, or behavioral events.
- **No crash-reporting SDKs**: Vynl includes no third-party crash reporters that automatically transmit device logs or stack traces.
- **No advertising or tracking SDKs**: Zero ad networks, attribution SDKs, or cross-app identifiers are permitted in the codebase.
- **No discovery or recommendation network traffic**: Because Vynl intentionally excludes music discovery and algorithmic recommendations, it never phones home to fetch trends, suggestions, or personalized feeds.
- **On-device storage by default**: Track indexes, playlists, queues, listening activity (shown on Home), listening statistics (`listening_events`), local profile fields, and preferences remain strictly on your Android device. Users can pause event and history recording at any time via **Private listening session** or permanently wipe all statistics and listening history from **Listening stats**.

## 2. Network & External Service Policy

- **Phase 7 status**: Vynl performs **zero background network requests**. The only integrated online service is **LRCLIB** (`https://lrclib.net`), which is **disabled by default** (`Online lyrics (LRCLIB)` in Settings) and invoked strictly when the user enables it and explicitly taps Search. All MediaStore scanning, tag extraction, artwork caching, SQLite indexing, queue persistence, cached lyrics, manual LRC imports, storage inspection, and local audio playback work offline.
- **Explicit user opt-in rule**: Any external music source or metadata/lyrics lookup must be disabled by default and triggered solely by explicit user configuration or action.
- **Service disclosure**: Every external endpoint or service integrated into Vynl must be documented below before shipping:

| Service / Endpoint | Purpose | Opt-in Required | Data Sent | Status |
| --- | --- | --- | --- | --- |
| LRCLIB (`https://lrclib.net/api/get`, `/api/search`) | User-triggered lyrics & optional track metadata lookup | Yes (off by default) | Track title, artist, album, duration, `User-Agent` (`Vynl/<version>` + repo URL) | Active (Phase 7) |

*(LRCLIB licensing/rate-limit compliance: Vynl sends custom `User-Agent` / `X-User-Agent` headers, caches responses locally for offline reuse, spaces requests >= 500 ms apart, honors HTTP `429 Retry-After`, and always attributes LRCLIB in the UI. GitHub Actions runs purely at build time on source code to compile and ephemerally sign experimental APKs; it has no runtime presence inside the application.)*

## 3. Android Permissions Transparency

Vynl follows least-privilege Android permissions:
- **Current permissions (Phase 10)**:
  - `READ_MEDIA_AUDIO` (Android 13 / API 33+) — read local audio library files and metadata on-device.
  - `READ_EXTERNAL_STORAGE` (`maxSdkVersion="32"`, Android 12L and older) — read local audio library files on older Android releases.
  - `ACCESS_NETWORK_STATE` — read local Wi-Fi / mobile / offline status for no-network states and Wi-Fi-only download gating.
  - `INTERNET` — used strictly for opt-in, user-initiated HTTPS lookups to LRCLIB (`https://lrclib.net`) when enabled in Settings. Zero background traffic or telemetry.
  - `MODIFY_AUDIO_SETTINGS` — normal install-time permission for routing Vynl's equalizer, bass boost, and virtualizer effects.
  - `RECORD_AUDIO` — requested **lazily only if the user explicitly toggles the live playback Visualizer ON** inside **Equalizer & effects**. Used strictly to read real-time FFT magnitudes from Vynl's own playback session while the Visualizer screen is visible in the foreground. Zero microphone recording, audio saving, or network upload ever occurs.
  - `USE_BIOMETRIC` — normal install-time permission used strictly when the user explicitly enables biometric unlock inside **Settings → App lock** via Android's native `BiometricPrompt`.
  - *(Phase 11 Quick Settings tile `VynlQuickTileService`, static app shortcuts, and `vynl://` deep links add **zero** additional `<uses-permission>` entries and **zero** network behavior.)*
  - `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK` — keep local audio playback alive in the background with system media controls.
  - `POST_NOTIFICATIONS` (Android 13 / API 33+) — display media playback notification controls (requested lazily on playback; audio still plays if declined).

## 4. Backup Encryption & Local Security (Phase 10)

- **Portable export/import**: Exports allowlisted non-secret preferences, excluded folders, playlists, playlist folders, cached/edited lyrics, listening history, listening events, and liked/edited track metadata via Android Storage Access Framework (`ACTION_CREATE_DOCUMENT` / `ACTION_OPEN_DOCUMENT`).
- **Real optional encryption**: Encrypted `.vynlbackup` exports use **AES-256-GCM** with **PBKDF2-HMAC-SHA256** (`120,000` iterations, random 16-byte salt, random 12-byte nonce, authenticated GCM tag) via the pure-Dart `cryptography` package (`Apache-2.0`). Wrong passphrases or modified ciphertexts fail authentication cleanly.
- **Secret exclusion**: App lock PIN hashes, salts, and lock toggles are never written to backups.
- **Optional App Lock**: PINs are hashed locally with salted PBKDF2-HMAC-SHA256 (`60,000` iterations) with rate-limited cooldown after 5 failed attempts; biometric unlock uses Android's built-in `BiometricPrompt` (API 28+) with zero third-party SDKs.

## 5. Verifying Privacy Compliance

Every pull request adding dependencies, permissions, or network logic must satisfy `.agents/skills/privacy-audit/SKILL.md` before merging. Automated CI runs a `pubspec.lock` telemetry/ad-SDK check and dumps compiled APK permissions (`aapt2 dump permissions`) on every build. Direct runtime dependencies are limited to `audio_service`, `audio_session`, `cryptography`, `flutter`, `flutter_riverpod`, `just_audio`, `material_ui`, `path`, `shared_preferences`, and `sqflite`.
