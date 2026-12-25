# Third-Party Notices — Vynl

Vynl is licensed under **GNU GPL v3.0 (`GPL-3.0-only`)**. See [LICENSE](LICENSE) for full license terms.

## Direct Runtime Dependencies (`pubspec.yaml`)

Versions below match the resolved dependency audit from GitHub Actions CI (`pubspec.lock`, 95 total packages including transitive dependencies, 0 telemetry/ad/analytics SDKs).

| Package | Version | License | Purpose |
| --- | --- | --- | --- |
| `audio_service` | `0.18.19` | MIT | Android `MediaSession`, notification & Bluetooth controls |
| `audio_session` | `0.2.4` | MIT | Audio focus, ducking & becoming-noisy disconnect handling |
| `cryptography` | `2.9.0` | Apache-2.0 | AES-256-GCM & PBKDF2-HMAC-SHA256 for encrypted backups & PIN hashing |
| `flutter` | SDK | BSD-3-Clause | Core UI framework |
| `flutter_riverpod` | `3.5.0` | MIT | Compile-safe state management & DI |
| `just_audio` | `0.10.6` | Apache-2.0 | Local & stream audio decoding engine |
| `material_ui` | `1.14.0` | BSD-3-Clause | Decoupled Flutter Material UI & localization delegates |
| `path` | `1.9.1` | BSD-3-Clause | Cross-platform path utilities |
| `shared_preferences` | `2.5.6` | BSD-3-Clause | On-device preference persistence |
| `sqflite` | `2.4.8` | BSD-2-Clause | On-device SQLite library, playlists, lyrics, downloads & stats |

*(Full transitive package license texts are embedded directly into the app and viewable under **Settings → Licenses & acknowledgements → View compiled package licenses**.)*

## External Services

- **LRCLIB** (`https://lrclib.net`) — Optional, user-initiated lyrics and metadata lookup service. Disabled by default and attributed inside the lyrics UI and [PRIVACY.md](PRIVACY.md).

## Development / Test-Only Dependencies

- `flutter_lints` (`BSD-3-Clause`)
- `flutter_test` (SDK, `BSD-3-Clause`)
- `shared_preferences_platform_interface` (`BSD-3-Clause`)
- `sqflite_common_ffi` (`BSD-2-Clause`)
