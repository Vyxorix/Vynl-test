# PROVIDERS.md — Implementing Vynl Music Source Providers

This guide explains how contributors and community developers can build compatible `MusicSourceProvider` integrations for **Vynl** without coupling external logic to the core playback engine.

## 1. Core Principles (Required)

- **Opt-in & disabled by default**: External providers must never activate automatically or trigger background traffic without explicit user consent.
- **No discovery or recommendations**: Providers must only execute explicit user searches or fetch user-selected albums, artists, playlists, or tracks. Never implement trending feeds, charts, autoplay radio, or personalized suggestions.
- **Privacy & zero telemetry**: Zero analytics, tracking IDs, or crash reporters. Document any network endpoint, opt-in requirement, and transmitted data in [PRIVACY.md](PRIVACY.md) before enabling network access.
- **Playback engine isolation**: Providers never import `just_audio`, `audio_service`, or `lib/features/playback/application/`. Return normalized models containing playable URIs (`content://`, `file://`, or `streamUri`).
- **License compatibility**: Providers contributed to Vynl must be compatible with `GPL-3.0-only`.

## 2. Implementing `MusicSourceProvider`

Implement the interface in [lib/features/sources/domain/music_source.dart](lib/features/sources/domain/music_source.dart):

```dart
abstract interface class MusicSourceProvider {
  MusicSourceDescriptor get descriptor;

  Future<List<MusicSourceTrack>> loadTracks();

  Future<List<MusicSourceTrack>> search(String query);

  Future<List<MusicSourceAlbum>> searchAlbums(String query);

  Future<List<MusicSourceArtist>> searchArtists(String query);
}
```

### Descriptor & Capabilities

Always declare exact capabilities truthfully in `MusicSourceCapabilities`:

| Capability Flag | Meaning |
| --- | --- |
| `supportsSearch` | Provider answers `search(query)` |
| `supportsStreaming` | Provider returns playable remote `streamUri` values |
| `supportsMetadata` | Provider supplies normalized title, artist, album, and duration |
| `supportsArtwork` | Provider supplies `artworkPath` or `artworkUri` |
| `supportsDownloads` | Provider supports managed offline downloads via `DownloadAdapter` |
| `supportsPlaylists` | Provider exposes playlist reading/import |
| `supportsAlbums` | Provider answers `searchAlbums(query)` |
| `supportsArtistInfo` | Provider answers `searchArtists(query)` |
| `supportsOfflinePlayback` | Content plays without a live network connection |
| `supportsPauseResume` | Downloads support byte-range pause/resume |
| `requiresNetwork` | Automatically skipped when Vynl `Offline mode` is enabled |

Use `MusicSourceKind.userExternal` and a stable, unique `id` (never `'local_device'`, which is reserved for the protected local library source).

### Safe Identifiers & Duplicate Handling

- Raw provider IDs may contain colons (`:`), slashes (`/`), or Unicode characters. Vynl wraps `(sourceId, itemId)` with `SourceEntityId`, which URI-encodes both segments around `::` to eliminate cross-source collisions.
- Never drop or silently merge tracks that share a title/artist with another source. `UnifiedSearchService` keeps every source-specific entry distinct while flagging `hasDuplicateAcrossSources` when matching recordings appear across multiple providers.

## 3. Error Handling, Timeouts & Availability

- Throw concise, user-readable errors when a provider cannot be reached. `UnifiedSearchService` runs providers concurrently, enforces a per-provider timeout (`6s` by default), isolates failures so healthy sources still return results, and updates live availability status in **Music sources**.
- Return empty lists for unsupported queries (for example, `searchAlbums` when `supportsAlbums == false`).

## 4. Registering & Removing a Provider

Register and remove external providers through `SourceRegistryController`:

```dart
final registry = ref.read(sourceRegistryProvider.notifier);
registry.registerProvider(myProvider);

// Later, when the user removes it:
await registry.unregisterProvider(myProvider.descriptor.id);
```

- Attempting to register over `local_device` or unregister it returns `false` so local device music always remains first-class.
- Persisted user enable/disable toggles and search source filters are cleaned up automatically on removal.

## 5. Testing Checklist

Before submitting a provider:
1. Unit-test `descriptor.capabilities` accuracy.
2. Verify `SourceEntityId` round-tripping with special characters.
3. Verify behavior when offline (`requiresNetwork == true`), failing, and timing out.
4. Confirm zero fake tracks, zero discovery feeds, and `PRIVACY.md` endpoint disclosure.
