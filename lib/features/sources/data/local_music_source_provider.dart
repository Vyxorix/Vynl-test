import 'package:vynl/features/library/data/local_library_repository.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/sources/domain/music_source.dart';

/// [MusicSourceProvider] exposing locally indexed tracks to Library and Search.
final class LocalMusicSourceProvider implements MusicSourceProvider {
  const LocalMusicSourceProvider(this._repository);

  final LocalLibraryRepository _repository;

  @override
  MusicSourceDescriptor get descriptor => const MusicSourceDescriptor(
        id: 'local_device',
        displayName: 'Local library',
        kind: MusicSourceKind.local,
        isEnabled: true,
        capabilities: MusicSourceCapabilities(
          supportsOfflinePlayback: true,
          supportsDownloads: false,
          supportsPauseResume: false,
          requiresNetwork: false,
          supportsSearch: true,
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
}
