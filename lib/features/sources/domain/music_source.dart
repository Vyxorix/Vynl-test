import 'package:flutter/foundation.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Origin category for an audio source provider.
enum MusicSourceKind {
  local,
  userExternal,
}

/// Live availability status reported to Search and Sources management UI.
enum MusicSourceAvailability {
  available,
  offline,
  disabled,
  unavailable,
  error;

  String get displayLabel => switch (this) {
        MusicSourceAvailability.available => 'Ready',
        MusicSourceAvailability.offline => 'Offline',
        MusicSourceAvailability.disabled => 'Disabled',
        MusicSourceAvailability.unavailable => 'Unavailable',
        MusicSourceAvailability.error => 'Error',
      };
}

/// Collision-safe composite identifier scoping a provider's raw entity ID.
@immutable
final class SourceEntityId {
  const SourceEntityId({
    required this.sourceId,
    required this.itemId,
  });

  final String sourceId;
  final String itemId;

  /// URI-encoded separator key preventing collisions even when IDs contain `:`.
  String get key =>
      '${Uri.encodeComponent(sourceId)}::${Uri.encodeComponent(itemId)}';

  static SourceEntityId? tryParse(String raw) {
    final sepIndex = raw.indexOf('::');
    if (sepIndex <= 0 || sepIndex + 2 >= raw.length) {
      return null;
    }
    try {
      return SourceEntityId(
        sourceId: Uri.decodeComponent(raw.substring(0, sepIndex)),
        itemId: Uri.decodeComponent(raw.substring(sepIndex + 2)),
      );
    } on ArgumentError {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SourceEntityId &&
          other.sourceId == sourceId &&
          other.itemId == itemId);

  @override
  int get hashCode => Object.hash(sourceId, itemId);

  @override
  String toString() => key;
}

/// Explicit capabilities declared by a [MusicSourceProvider].
@immutable
class MusicSourceCapabilities {
  const MusicSourceCapabilities({
    this.supportsSearch = true,
    this.supportsStreaming = false,
    this.supportsMetadata = true,
    this.supportsArtwork = false,
    this.supportsDownloads = false,
    this.supportsPlaylists = false,
    this.supportsAlbums = false,
    this.supportsArtistInfo = false,
    this.supportsOfflinePlayback = true,
    this.supportsPauseResume = false,
    this.requiresNetwork = false,
  });

  final bool supportsSearch;
  final bool supportsStreaming;
  final bool supportsMetadata;
  final bool supportsArtwork;
  final bool supportsDownloads;
  final bool supportsPlaylists;
  final bool supportsAlbums;
  final bool supportsArtistInfo;
  final bool supportsOfflinePlayback;
  final bool supportsPauseResume;
  final bool requiresNetwork;

  /// Concise capability labels for display in provider settings.
  List<String> get activeLabels {
    final labels = <String>[];
    if (supportsSearch) labels.add('Search');
    if (supportsStreaming) labels.add('Streaming');
    if (supportsMetadata) labels.add('Metadata');
    if (supportsArtwork) labels.add('Artwork');
    if (supportsDownloads) labels.add('Downloads');
    if (supportsPlaylists) labels.add('Playlists');
    if (supportsAlbums) labels.add('Albums');
    if (supportsArtistInfo) labels.add('Artists');
    if (supportsOfflinePlayback) labels.add('Offline');
    return labels;
  }
}

/// Metadata describing a registered music source provider.
@immutable
class MusicSourceDescriptor {
  const MusicSourceDescriptor({
    required this.id,
    required this.displayName,
    required this.kind,
    required this.isEnabled,
    this.description = '',
    this.capabilities = const MusicSourceCapabilities(),
  });

  final String id;
  final String displayName;
  final String description;
  final MusicSourceKind kind;
  final bool isEnabled;
  final MusicSourceCapabilities capabilities;

  bool get isRemovable => kind != MusicSourceKind.local;
}

/// Normalized track model exposed by any [MusicSourceProvider].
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
    this.albumId,
    this.artistId,
    this.trackNumber,
    this.genre,
    this.artworkPath,
    this.artworkUri,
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
  final String? albumId;
  final String? artistId;
  final int? trackNumber;
  final String? genre;
  final String? artworkPath;
  final String? artworkUri;
  final String? contentUri;
  final String? filePath;
  final String? streamUri;

  /// Safe composite identity scoped by [sourceId] and [trackId].
  SourceEntityId get entityId =>
      SourceEntityId(sourceId: sourceId, itemId: trackId);

  /// Normalized title + artist key used to detect matching recordings across
  /// distinct sources (compared with a duration tolerance in search) without
  /// merging or discarding source-specific entries.
  String get duplicateGroupKey {
    final normTitle = _normalizeToken(title);
    final normArtist = _normalizeToken(artist);
    return '$normTitle|$normArtist';
  }

  TrackSummary toTrackSummary({String? localFilePath}) {
    return TrackSummary(
      id: trackId,
      title: title,
      artist: artist,
      album: album,
      duration: duration,
      artworkUri: artworkUri,
      artworkPath: artworkPath,
      contentUri: contentUri,
      filePath: localFilePath ?? filePath,
      streamUri: streamUri,
      sourceLabel: sourceLabel,
    );
  }

  static String _normalizeToken(String raw) {
    return raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  }
}

/// Normalized album model exposed by any [MusicSourceProvider].
@immutable
class MusicSourceAlbum {
  const MusicSourceAlbum({
    required this.sourceId,
    required this.albumId,
    required this.title,
    required this.artist,
    required this.sourceLabel,
    this.trackCount = 0,
    this.totalDuration = Duration.zero,
    this.year,
    this.artworkPath,
    this.artworkUri,
  });

  final String sourceId;
  final String albumId;
  final String title;
  final String artist;
  final String sourceLabel;
  final int trackCount;
  final Duration totalDuration;
  final int? year;
  final String? artworkPath;
  final String? artworkUri;

  SourceEntityId get entityId =>
      SourceEntityId(sourceId: sourceId, itemId: albumId);
}

/// Normalized artist model exposed by any [MusicSourceProvider].
@immutable
class MusicSourceArtist {
  const MusicSourceArtist({
    required this.sourceId,
    required this.artistId,
    required this.name,
    required this.sourceLabel,
    this.albumCount = 0,
    this.trackCount = 0,
    this.bio,
    this.artworkPath,
    this.artworkUri,
  });

  final String sourceId;
  final String artistId;
  final String name;
  final String sourceLabel;
  final int albumCount;
  final int trackCount;
  final String? bio;
  final String? artworkPath;
  final String? artworkUri;

  SourceEntityId get entityId =>
      SourceEntityId(sourceId: sourceId, itemId: artistId);
}

/// Unified domain contract implemented by local and opt-in external sources.
///
/// Providers stay completely isolated from the core playback engine: they only
/// return normalized metadata models and playable URIs.
abstract interface class MusicSourceProvider {
  MusicSourceDescriptor get descriptor;

  Future<List<MusicSourceTrack>> loadTracks();

  Future<List<MusicSourceTrack>> search(String query);

  Future<List<MusicSourceAlbum>> searchAlbums(String query);

  Future<List<MusicSourceArtist>> searchArtists(String query);
}
