# Vynl Release-Readiness Report (Phase 11)

- **Package ID**: `com.vyxorix.vynl`
- **Version**: `0.1.0` (`pubspec.yaml` `0.1.0+1`; CI overrides `--build-number` per run)
- **License**: `GPL-3.0-only` ([LICENSE](LICENSE))
- **Third-Party Notices**: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)
- **Current Stage**: Experimental design-testing repository (`Vyxorix/Vynl-test`). No public production release has been published.

## 1. Platform Integration Matrix (Honest Status)

| Integration | Status | Details |
| --- | --- | --- |
| Quick Settings tile | **Implemented** | Native `VynlQuickTileService` (`BIND_QUICK_SETTINGS_TILE`), opens Now Playing directly; never fakes active state |
| App shortcuts | **Implemented** | Static launcher shortcuts (`Search`, `Library`, `Now Playing`) in `res/xml/shortcuts.xml` |
| Deep links (`vynl://`) | **Implemented** | `vynl://home`, `search`, `library`, `player`, `settings`, `stats`, `equalizer`, `backup`, `downloads`, `sources` |
| Adaptive & monochrome icon | **Implemented** | Vector foreground + background + Android 13+ `<monochrome>` themed icon (`mipmap-anydpi-v26/ic_launcher.xml`) + PNG fallbacks |
| Bluetooth / headset controls | **Implemented** | Full `MediaSession` actions + `becomingNoisyEventStream` pause on disconnect (needs on-device BT confirmation) |
| Tablet & foldable layouts | **Implemented** | `NavigationRail` at `>= 600dp`, 2-column `FullPlayerScreen` at `>= 840dp`, responsive `maxContentWidth` |
| Android Auto | **Not started (deferred)** | Requires car-app manifest metadata, browsable SQLite media tree & DHU/head-unit testing |
| Home-screen widgets | **Not started (deferred)** | Requires `AppWidgetProvider` + `RemoteViews` + launcher verification |
| Cast / DLNA | **Not started (deferred)** | Google Cast requires proprietary Play Services SDK; DLNA requires SSDP/AVTransport stack |
| Android TV | **Not started (deferred)** | Requires Leanback banner, D-pad focus choreography & TV testing |

## 2. Release Engineering Audit Summary

- **Codebase dead-code check**: `0` unreferenced Dart files across all `93` files in `lib/`.
- **Performance optimizations**: `LibraryScreen` watches `playbackControllerProvider.select((s) => s.track?.id)` (avoiding rebuilds on every 200ms position tick), `FullPlayerScreen` selects `isLiked` cleanly, and `HomeScreen` wraps `_ContinueListeningPanel` in `RepaintBoundary`.
- **Dependencies**: Automated CI `pubspec.lock` audit verifies `10` direct main packages (`95` total) with `0` telemetry/analytics/crash/ad SDKs.
- **Permissions (`aapt2 dump permissions`)**: Only `READ_MEDIA_AUDIO`, `READ_EXTERNAL_STORAGE` (`maxSdkVersion=32`), `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `POST_NOTIFICATIONS`, `ACCESS_NETWORK_STATE`, `INTERNET` (LRCLIB opt-in only, off by default), `MODIFY_AUDIO_SETTINGS`, `RECORD_AUDIO` (lazy, live Visualizer only), `USE_BIOMETRIC` (optional app lock), and AndroidX internal `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`.
- **Network behavior**: Only `https://lrclib.net` inside `lrclib_client.dart` (strictly opt-in, off by default). Zero background requests.
- **No Discovery**: Zero Discover tab, zero recommendation engines, zero endless radio.
- **Checksums**: CI generates and uploads `<apk>.sha256` alongside every signed release APK.

## 3. Known Limitations & Pending Verification

- Phases 6–11 are marked `Implemented` awaiting physical Android device verification.
- Full visual UI redesign is deferred pending owner-supplied reference images.
- Temporary CI builds sign with ephemeral per-build keys (requiring uninstall before installing newer builds).
- No external streaming source provider (e.g. Spotify/YouTube) is shipped; only local storage + optional LRCLIB lyrics.
- Audio effects (`DynamicsProcessing` / `BassBoost` / `Virtualizer` / `Visualizer`) depend on device OEM/API capabilities.
- Localization currently ships `en` (complete) and `ar` (core shell/settings RTL proof); community translation coverage is future work.

## 4. Production Signing Migration Guide (`Vyxorix/Vynl`)

Do **not** replace temporary experimental signing until the UI redesign is finalized and the repo migrates to `https://github.com/Vyxorix/Vynl`:

1. Generate a permanent offline upload keystore on a trusted machine:
   `keytool -genkeypair -v -keystore vynl-release.jks -keyalg RSA -keysize 4096 -validity 9125 -alias vynl-release`
2. Store **base64-encoded keystore + credentials** strictly inside **GitHub Repository Secrets** (`VYNL_SIGNING_STORE_BASE64`, `VYNL_SIGNING_STORE_PASSWORD`, `VYNL_SIGNING_KEY_ALIAS`, `VYNL_SIGNING_KEY_PASSWORD`) — never in git history.
3. Replace the ephemeral keystore step in the production workflow with decoding `VYNL_SIGNING_STORE_BASE64` into `${{ runner.temp }}/vynl-release.jks`, wiring `VYNL_SIGNING_*` environment variables into `android/app/build.gradle.kts` (already supported!), keeping `rm -rf` cleanup (`if: always()`), and publishing tagged GitHub Releases with `.apk` + `.sha256` only on explicit owner tag approval.
4. Keep an encrypted offline backup of `vynl-release.jks` and passwords.

## 5. Draft Release Notes (`v0.1.0` — Experimental Pre-Release)

- Local-first Android music player (`GPL-3.0-only`) with zero accounts, ads, telemetry, or algorithmic discovery.
- Incremental MediaStore indexing, folder exclusions, queue management, playlists, folders, and multi-select batch actions.
- Background `MediaSession` playback, audio focus/ducking, headphone disconnect pause, and persistent session restore.
- Opt-in LRCLIB synced/plain lyrics with offline cache, manual `.lrc` import, and protected metadata editing.
- 10-band EQ (`DynamicsProcessing` API 28+ / legacy fallback), bass boost, virtualizer, per-device profiles, and foreground-only FFT visualizer.
- On-device statistics, 12-week heatmap, monthly recap, local profile, private listening sessions, and full reset.
- Searchable settings, live network/offline status, plain JSON & AES-256-GCM encrypted backup/restore, optional PIN/biometric app lock, RTL (`ar`) layout support, Quick Settings tile, app shortcuts, and `vynl://` deep links.
