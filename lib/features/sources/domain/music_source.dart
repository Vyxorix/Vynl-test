import 'package:flutter/foundation.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Origin category for an audio source provider.
enum MusicSourceKind {
  local,
  userExternal,
}

/// Explicit capabilities declared by a [MusicSourceProvider].
@immutable
class MusicSourceCapabilities {
  const MusicSourceCapabilities({
    this.supportsOfflinePlayback = true,
    this.supportsDownloads = false,
    this.supportsPauseResume = false,
    this.requiresNetwork = false,
    this.supportsSearch = true,
  });

  final bool supportsOfflinePlayback;
  final bool supportsDownloads;
  final bool supportsPauseResume;
  final bool requiresNetwork;
  final bool supportsSearch;
}

/// Metadata describing an available music source provider.
@immutable
class MusicSourceDescriptor {
  const MusicSourceDescriptor({
    required this.id,
    required this.displayName,
    required this.kind,
    required this.isEnabled,
    this.capabilities = const MusicSourceCapabilities(),
  });

  final String id;
  final String displayName;
  final MusicSourceKind kind;
  final bool isEnabled;
  final MusicSourceCapabilities capabilities;
}

/// Source-agnostic track representation exposed to Library, Search, and Player.
@immutable
class MusicSourceTrack {
  const MusicSourceTrack({
    required this.sourceId,
    required this.trackId,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.sourceLabel,
    this.trackNumber,
    this.genre,
    this.artworkPath,
    this.contentUri,
    this.filePath,
    this.streamUri,
  });

  final String sourceId;
  final String trackId;
  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final String sourceLabel;
  final int? trackNumber;
  final String? genre;
  final String? artworkPath;
  final String? contentUri;
  final String? filePath;
  final String? streamUri;

  TrackSummary toTrackSummary() {
    return TrackSummary(
      id: trackId,
      title: title,
      artist: artist,
      album: album,
      duration: duration,
      artworkPath: artworkPath,
      contentUri: contentUri,
      filePath: filePath,
      streamUri: streamUri,
      sourceLabel: sourceLabel,
    );
  }
}

/// Domain contract implemented by local and future opt-in external sources.
abstract interface class MusicSourceProvider {
  MusicSourceDescriptor get descriptor;

  Future<List<MusicSourceTrack>> loadTracks();

  Future<List<MusicSourceTrack>> search(String query);
}
