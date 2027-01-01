import 'package:vynl/features/online/data/online_audio_bridge.dart';
import 'package:vynl/features/online/data/online_cache_repository.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/sources/domain/music_source.dart';

/// Direct YouTube Music source adapter implementing [MusicSourceProvider].
final class OnlineMusicSourceProvider implements MusicSourceProvider {
  const OnlineMusicSourceProvider({
    required this.bridge,
    required this.cacheRepository,
  });

  final OnlineAudioBridge bridge;
  final OnlineCacheRepository cacheRepository;

  static const MusicSourceDescriptor defaultDescriptor = MusicSourceDescriptor(
    id: OnlineSourceConstants.sourceId,
    displayName: OnlineSourceConstants.displayName,
    description: 'Direct on-device streaming via NewPipeExtractor',
    kind: MusicSourceKind.userExternal,
    isEnabled: true,
    capabilities: MusicSourceCapabilities(
      supportsSearch: true,
      supportsStreaming: true,
      supportsMetadata: true,
      supportsArtwork: true,
      supportsDownloads: true,
      supportsPlaylists: true,
      supportsOfflinePlayback: false,
      supportsPauseResume: false,
      requiresNetwork: true,
    ),
  );

  @override
  MusicSourceDescriptor get descriptor => defaultDescriptor;

  @override
  Future<List<MusicSourceTrack>> loadTracks() async =>
      const <MusicSourceTrack>[];

  @override
  Future<List<MusicSourceTrack>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      return const <MusicSourceTrack>[];
    }
    final res = await bridge.search(trimmed, filter: 'music_songs');
    if (res.tracks.isNotEmpty) {
      await cacheRepository.upsertTracks(res.tracks);
    }
    return res.tracks
        .map((t) => t.toMusicSourceTrack())
        .toList(growable: false);
  }

  @override
  Future<List<MusicSourceAlbum>> searchAlbums(String query) async =>
      const <MusicSourceAlbum>[];

  @override
  Future<List<MusicSourceArtist>> searchArtists(String query) async =>
      const <MusicSourceArtist>[];
}
