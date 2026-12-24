import 'package:vynl/features/library/data/local_library_repository.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/sources/domain/music_source.dart';

/// First-class [MusicSourceProvider] exposing indexed on-device audio files.
final class LocalMusicSourceProvider implements MusicSourceProvider {
  const LocalMusicSourceProvider(this._repository);

  static const String sourceId = 'local_device';
  static const String sourceDisplayName = 'Local library';

  final LocalLibraryRepository _repository;

  @override
  MusicSourceDescriptor get descriptor => const MusicSourceDescriptor(
        id: sourceId,
        displayName: sourceDisplayName,
        description: 'Music stored on this device',
        kind: MusicSourceKind.local,
        isEnabled: true,
        capabilities: MusicSourceCapabilities(
          supportsSearch: true,
          supportsStreaming: false,
          supportsMetadata: true,
          supportsArtwork: true,
          supportsDownloads: false,
          supportsPlaylists: true,
          supportsAlbums: true,
          supportsArtistInfo: true,
          supportsOfflinePlayback: true,
          supportsPauseResume: false,
          requiresNetwork: false,
        ),
      );

  @override
  Future<List<MusicSourceTrack>> loadTracks() async {
    final tracks = await _repository.queryTracks(const LibraryQueryFilter());
    return tracks
        .map((track) => track.toMusicSourceTrack())
        .toList(growable: false);
  }

  @override
  Future<List<MusicSourceTrack>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const <MusicSourceTrack>[];
    }
    final tracks = await _repository.queryTracks(
      LibraryQueryFilter(searchQuery: trimmed),
    );
    return tracks
        .map((track) => track.toMusicSourceTrack())
        .toList(growable: false);
  }

  @override
  Future<List<MusicSourceAlbum>> searchAlbums(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const <MusicSourceAlbum>[];
    }
    final albums = await _repository.queryAlbums(searchQuery: trimmed);
    return albums
        .map(
          (album) => MusicSourceAlbum(
            sourceId: sourceId,
            albumId: album.albumKey,
            title: album.name,
            artist: album.artist,
            sourceLabel: sourceDisplayName,
            trackCount: album.trackCount,
            totalDuration: album.totalDuration,
            artworkPath: album.artworkPath,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<List<MusicSourceArtist>> searchArtists(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const <MusicSourceArtist>[];
    }
    final artists = await _repository.queryArtists(searchQuery: trimmed);
    return artists
        .map(
          (artist) => MusicSourceArtist(
            sourceId: sourceId,
            artistId: artist.name.toLowerCase(),
            name: artist.name,
            sourceLabel: sourceDisplayName,
            albumCount: artist.albumCount,
            trackCount: artist.trackCount,
            artworkPath: artist.artworkPath,
          ),
        )
        .toList(growable: false);
  }
}
