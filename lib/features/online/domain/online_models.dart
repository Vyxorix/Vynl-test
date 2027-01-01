import 'package:flutter/foundation.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/sources/domain/music_source.dart';

/// Shared constants identifying the built-in direct online streaming source.
abstract final class OnlineSourceConstants {
  static const String sourceId = 'youtube_music';
  static const String displayName = 'Online';

  static bool isOnlineTrackUrl(String? raw) {
    if (raw == null || raw.isEmpty) {
      return false;
    }
    final lower = raw.toLowerCase();
    return lower.contains('youtube.com/watch') ||
        lower.contains('music.youtube.com/watch') ||
        lower.contains('youtu.be/');
  }
}

/// Normalized track metadata returned by NewPipeExtractor (no stream URL yet).
@immutable
class OnlineTrack {
  const OnlineTrack({
    required this.id,
    required this.url,
    required this.title,
    required this.artist,
    this.artistUrl,
    this.durationMs = 0,
    this.thumbnailUrl,
    this.localThumbPath,
  });

  final String id;
  final String url;
  final String title;
  final String artist;
  final String? artistUrl;
  final int durationMs;
  final String? thumbnailUrl;
  final String? localThumbPath;

  OnlineTrack copyWith({String? localThumbPath, String? artistUrl}) {
    return OnlineTrack(
      id: id,
      url: url,
      title: title,
      artist: artist,
      artistUrl: artistUrl ?? this.artistUrl,
      durationMs: durationMs,
      thumbnailUrl: thumbnailUrl,
      localThumbPath: localThumbPath ?? this.localThumbPath,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'url': url,
        'title': title,
        'artist': artist,
        'artistUrl': artistUrl,
        'durationMs': durationMs,
        'thumbnailUrl': thumbnailUrl,
        'localThumbPath': localThumbPath,
      };

  static OnlineTrack? fromMap(Map<Object?, Object?> raw) {
    final url = (raw['url'] as String?)?.trim();
    final title = (raw['title'] as String?)?.trim();
    if (url == null || url.isEmpty || title == null || title.isEmpty) {
      return null;
    }
    final id = (raw['id'] as String?)?.trim();
    final artist = (raw['artist'] as String?)?.trim();
    final artistUrl = (raw['artistUrl'] as String?)?.trim();
    return OnlineTrack(
      id: (id != null && id.isNotEmpty) ? id : url,
      url: url,
      title: title,
      artist: (artist != null && artist.isNotEmpty)
          ? artist
          : OnlineSourceConstants.displayName,
      artistUrl: (artistUrl != null && artistUrl.isNotEmpty) ? artistUrl : null,
      durationMs: (raw['durationMs'] as num?)?.toInt() ?? 0,
      thumbnailUrl: raw['thumbnailUrl'] as String?,
      localThumbPath: raw['localThumbPath'] as String?,
    );
  }

  MusicSourceTrack toMusicSourceTrack() {
    return MusicSourceTrack(
      sourceId: OnlineSourceConstants.sourceId,
      trackId: id,
      title: title,
      artist: artist,
      album: OnlineSourceConstants.displayName,
      duration: Duration(milliseconds: durationMs),
      sourceLabel: OnlineSourceConstants.displayName,
      artworkPath: localThumbPath,
      artworkUri: thumbnailUrl,
      streamUri: url,
    );
  }

  TrackSummary toTrackSummary({String? localFilePath}) {
    return TrackSummary(
      id: 'yt_$id',
      title: title,
      artist: artist,
      album: OnlineSourceConstants.displayName,
      duration: Duration(milliseconds: durationMs),
      artworkUri: thumbnailUrl,
      artworkPath: localThumbPath,
      filePath: localFilePath,
      streamUri: url,
      sourceLabel: OnlineSourceConstants.displayName,
    );
  }
}

/// Normalized playlist metadata returned by NewPipeExtractor (no pre-fetching).
@immutable
class OnlinePlaylist {
  const OnlinePlaylist({
    required this.id,
    required this.url,
    required this.title,
    required this.uploader,
    this.streamCount = 0,
    this.thumbnailUrl,
    this.localThumbPath,
    this.tracks = const <OnlineTrack>[],
  });

  final String id;
  final String url;
  final String title;
  final String uploader;
  final int streamCount;
  final String? thumbnailUrl;
  final String? localThumbPath;
  final List<OnlineTrack> tracks;

  OnlinePlaylist copyWith({
    String? localThumbPath,
    List<OnlineTrack>? tracks,
  }) {
    return OnlinePlaylist(
      id: id,
      url: url,
      title: title,
      uploader: uploader,
      streamCount: streamCount,
      thumbnailUrl: thumbnailUrl,
      localThumbPath: localThumbPath ?? this.localThumbPath,
      tracks: tracks ?? this.tracks,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'url': url,
        'title': title,
        'uploader': uploader,
        'streamCount': streamCount,
        'thumbnailUrl': thumbnailUrl,
        'localThumbPath': localThumbPath,
      };

  static OnlinePlaylist? fromMap(Map<Object?, Object?> raw) {
    final url = (raw['url'] as String?)?.trim();
    final title = (raw['title'] as String?)?.trim();
    if (url == null || url.isEmpty || title == null || title.isEmpty) {
      return null;
    }
    final id = (raw['id'] as String?)?.trim();
    final uploader = (raw['uploader'] as String?)?.trim();
    final rawTracks = raw['tracks'];
    final parsedTracks = <OnlineTrack>[];
    if (rawTracks is List<Object?>) {
      for (final item in rawTracks) {
        if (item is Map<Object?, Object?>) {
          final track = OnlineTrack.fromMap(item);
          if (track != null) {
            parsedTracks.add(track);
          }
        }
      }
    }
    return OnlinePlaylist(
      id: (id != null && id.isNotEmpty) ? id : url,
      url: url,
      title: title,
      uploader: (uploader != null && uploader.isNotEmpty)
          ? uploader
          : OnlineSourceConstants.displayName,
      streamCount: (raw['streamCount'] as num?)?.toInt() ?? 0,
      thumbnailUrl: raw['thumbnailUrl'] as String?,
      localThumbPath: raw['localThumbPath'] as String?,
      tracks: parsedTracks,
    );
  }
}

/// Normalized online artist metadata and loaded track list.
@immutable
class OnlineArtist {
  const OnlineArtist({
    required this.id,
    required this.url,
    required this.name,
    this.streamCount = 0,
    this.thumbnailUrl,
    this.tracks = const <OnlineTrack>[],
  });

  final String id;
  final String url;
  final String name;
  final int streamCount;
  final String? thumbnailUrl;
  final List<OnlineTrack> tracks;

  static OnlineArtist? fromMap(Map<Object?, Object?> raw) {
    final url = (raw['url'] as String?)?.trim();
    final name = (raw['name'] as String?)?.trim();
    if (url == null || url.isEmpty || name == null || name.isEmpty) {
      return null;
    }
    final id = (raw['id'] as String?)?.trim();
    final rawTracks = raw['tracks'];
    final tracks = <OnlineTrack>[];
    if (rawTracks is List<Object?>) {
      for (final item in rawTracks) {
        if (item is Map<Object?, Object?>) {
          final parsed = OnlineTrack.fromMap(item);
          if (parsed != null) {
            tracks.add(parsed);
          }
        }
      }
    }
    return OnlineArtist(
      id: (id != null && id.isNotEmpty) ? id : url,
      url: url,
      name: name,
      streamCount: (raw['streamCount'] as num?)?.toInt() ?? 0,
      thumbnailUrl: raw['thumbnailUrl'] as String?,
      tracks: tracks,
    );
  }
}

/// User-saved online playlist (custom, saved online mix, or artist playlist).
@immutable
class OnlineSavedPlaylist {
  const OnlineSavedPlaylist({
    required this.id,
    required this.title,
    this.sourceUrl,
    this.uploader = OnlineSourceConstants.displayName,
    this.thumbnailUrl,
    this.customArtworkPath,
    this.isArtistPlaylist = false,
    this.tracks = const <OnlineTrack>[],
    this.createdAtMs = 0,
    this.updatedAtMs = 0,
  });

  final String id;
  final String title;
  final String? sourceUrl;
  final String uploader;
  final String? thumbnailUrl;
  final String? customArtworkPath;
  final bool isArtistPlaylist;
  final List<OnlineTrack> tracks;
  final int createdAtMs;
  final int updatedAtMs;
}

/// Combined online search result (songs + playlists + artists).
@immutable
class OnlineSearchResult {
  const OnlineSearchResult({
    this.tracks = const <OnlineTrack>[],
    this.playlists = const <OnlinePlaylist>[],
    this.artists = const <OnlineArtist>[],
  });

  final List<OnlineTrack> tracks;
  final List<OnlinePlaylist> playlists;
  final List<OnlineArtist> artists;
}

/// Lazily resolved playable direct audio stream URL + related items.
@immutable
class OnlineStreamResolution {
  const OnlineStreamResolution({
    required this.streamUrl,
    required this.extension,
    required this.expiresAtMs,
    this.proxyUrl,
    this.fallbackStreamUrl,
    this.fallbackProxyUrl,
    this.headers = const <String, String>{},
    this.codec,
    this.bitrateKbps = 0,
    this.sampleRateHz = 0,
    this.relatedTracks = const <OnlineTrack>[],
    this.relatedPlaylists = const <OnlinePlaylist>[],
  });

  final String streamUrl;
  final String? proxyUrl;
  final String? fallbackStreamUrl;
  final String? fallbackProxyUrl;
  final Map<String, String> headers;
  final String extension;
  final int expiresAtMs;
  final String? codec;
  final int bitrateKbps;
  final int sampleRateHz;
  final List<OnlineTrack> relatedTracks;
  final List<OnlinePlaylist> relatedPlaylists;

  bool get isExpired =>
      DateTime.now().millisecondsSinceEpoch >= (expiresAtMs - 60000);
}

/// Structured extractor error carrying rate-limit / backoff metadata.
class OnlineExtractorException implements Exception {
  const OnlineExtractorException({
    required this.code,
    required this.message,
    this.backoffRemainingSec = 0,
  });

  final String code;
  final String message;
  final int backoffRemainingSec;

  bool get isBackoff =>
      code == 'BACKOFF_ACTIVE' || code == 'RATE_LIMITED' || code == 'FORBIDDEN';

  @override
  String toString() => message;
}

/// Snapshot of online extractor health and active backoff timer.
@immutable
class OnlineBridgeStatus {
  const OnlineBridgeStatus({
    this.extractorVersion = '0.27.3',
    this.backoffRemainingSec = 0,
    this.backoffReason,
  });

  final String extractorVersion;
  final int backoffRemainingSec;
  final String? backoffReason;

  bool get isBackedOff => backoffRemainingSec > 0;
}

/// Cached recommendations bundle shown on Home and Search (before typing).
@immutable
class OnlineRecommendations {
  const OnlineRecommendations({
    this.songs = const <OnlineTrack>[],
    this.playlists = const <OnlinePlaylist>[],
    this.seedLabel,
    this.updatedAtMs = 0,
  });

  final List<OnlineTrack> songs;
  final List<OnlinePlaylist> playlists;
  final String? seedLabel;
  final int updatedAtMs;

  bool get isEmpty => songs.isEmpty && playlists.isEmpty;

  bool isFresh({Duration maxAge = const Duration(hours: 12)}) {
    if (updatedAtMs <= 0) {
      return false;
    }
    final ageMs = DateTime.now().millisecondsSinceEpoch - updatedAtMs;
    return ageMs >= 0 && ageMs < maxAge.inMilliseconds;
  }
}
