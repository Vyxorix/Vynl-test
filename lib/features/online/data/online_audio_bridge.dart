import 'package:flutter/services.dart';
import 'package:vynl/features/online/domain/online_models.dart';

/// Platform boundary wrapping Kotlin `OnlineAudioBridge` (`NewPipeExtractor`).
abstract interface class OnlineAudioBridge {
  Future<OnlineBridgeStatus> getStatus();

  Future<OnlineBridgeStatus> resetBackoff();

  Future<bool> clearCookies();

  Future<OnlineSearchResult> search(
    String query, {
    String filter = 'music_songs',
  });

  Future<OnlineStreamResolution> resolveStream(String url);

  Future<OnlinePlaylist?> getPlaylist(String url);

  Future<OnlineArtist?> getArtist(String url);

  Future<String?> getInternalDownloadsDir();

  Future<String?> cacheThumbnail(String url, String cacheKey);

  Future<Map<String, Object?>> downloadAudioStream({
    required String streamUrl,
    required String destinationPath,
    required String tempPath,
  });

  Future<void> cancelDownload();

  Future<String?> probeStreamStatus(String streamUrl);
}

/// Android MethodChannel implementation backed by `OnlineAudioBridge.kt`.
final class AndroidOnlineAudioBridge implements OnlineAudioBridge {
  const AndroidOnlineAudioBridge([
    this._channel = const MethodChannel('com.vyxorix.vynl/online_audio'),
  ]);

  final MethodChannel _channel;

  OnlineBridgeStatus _parseStatus(Map<Object?, Object?>? raw) {
    if (raw == null) {
      return const OnlineBridgeStatus();
    }
    return OnlineBridgeStatus(
      extractorVersion: (raw['extractorVersion'] as String?) ?? '0.27.3',
      backoffRemainingSec: (raw['backoffRemainingSec'] as num?)?.toInt() ?? 0,
      backoffReason: raw['backoffReason'] as String?,
    );
  }

  OnlineExtractorException _wrapPlatformException(PlatformException error) {
    var remaining = 0;
    final details = error.details;
    if (details is Map<Object?, Object?>) {
      remaining = (details['backoffRemainingSec'] as num?)?.toInt() ?? 0;
    }
    return OnlineExtractorException(
      code: error.code,
      message: error.message ?? 'Online source unavailable right now.',
      backoffRemainingSec: remaining,
    );
  }

  @override
  Future<OnlineBridgeStatus> getStatus() async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>('getStatus');
      return _parseStatus(raw);
    } on Object {
      return const OnlineBridgeStatus();
    }
  }

  @override
  Future<OnlineBridgeStatus> resetBackoff() async {
    try {
      final raw =
          await _channel.invokeMapMethod<Object?, Object?>('resetBackoff');
      return _parseStatus(raw);
    } on Object {
      return const OnlineBridgeStatus();
    }
  }

  @override
  Future<bool> clearCookies() async {
    try {
      return (await _channel.invokeMethod<bool>('clearCookies')) ?? false;
    } on Object {
      return false;
    }
  }

  @override
  Future<OnlineSearchResult> search(
    String query, {
    String filter = 'music_songs',
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'search',
        <String, Object?>{'query': query, 'filter': filter},
      );
      if (raw == null) {
        return const OnlineSearchResult();
      }
      final tracks = <OnlineTrack>[];
      final rawTracks = raw['tracks'];
      if (rawTracks is List<Object?>) {
        for (final item in rawTracks) {
          if (item is Map<Object?, Object?>) {
            final track = OnlineTrack.fromMap(item);
            if (track != null) {
              tracks.add(track);
            }
          }
        }
      }
      final playlists = <OnlinePlaylist>[];
      final rawPlaylists = raw['playlists'];
      if (rawPlaylists is List<Object?>) {
        for (final item in rawPlaylists) {
          if (item is Map<Object?, Object?>) {
            final playlist = OnlinePlaylist.fromMap(item);
            if (playlist != null) {
              playlists.add(playlist);
            }
          }
        }
      }
      final artists = <OnlineArtist>[];
      final rawArtists = raw['artists'];
      if (rawArtists is List<Object?>) {
        for (final item in rawArtists) {
          if (item is Map<Object?, Object?>) {
            final artist = OnlineArtist.fromMap(item);
            if (artist != null) {
              artists.add(artist);
            }
          }
        }
      }
      return OnlineSearchResult(
        tracks: tracks,
        playlists: playlists,
        artists: artists,
      );
    } on PlatformException catch (error) {
      throw _wrapPlatformException(error);
    } on MissingPluginException {
      return const OnlineSearchResult();
    }
  }

  @override
  Future<OnlineStreamResolution> resolveStream(String url) async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'resolveStream',
        <String, Object?>{'url': url},
      );
      final streamUrl = raw?['streamUrl'] as String?;
      if (streamUrl == null || streamUrl.isEmpty) {
        throw const OnlineExtractorException(
          code: 'NO_STREAM',
          message: 'No playable audio stream found.',
        );
      }
      final relatedTracks = <OnlineTrack>[];
      final rawRelTracks = raw?['relatedTracks'];
      if (rawRelTracks is List<Object?>) {
        for (final item in rawRelTracks) {
          if (item is Map<Object?, Object?>) {
            final parsed = OnlineTrack.fromMap(item);
            if (parsed != null) {
              relatedTracks.add(parsed);
            }
          }
        }
      }
      final relatedPlaylists = <OnlinePlaylist>[];
      final rawRelPlaylists = raw?['relatedPlaylists'];
      if (rawRelPlaylists is List<Object?>) {
        for (final item in rawRelPlaylists) {
          if (item is Map<Object?, Object?>) {
            final parsed = OnlinePlaylist.fromMap(item);
            if (parsed != null) {
              relatedPlaylists.add(parsed);
            }
          }
        }
      }
      final rawHeaders = raw?['headers'];
      final headers = <String, String>{};
      if (rawHeaders is Map<Object?, Object?>) {
        for (final entry in rawHeaders.entries) {
          final k = entry.key?.toString();
          final v = entry.value?.toString();
          if (k != null && k.isNotEmpty && v != null && v.isNotEmpty) {
            headers[k] = v;
          }
        }
      }
      return OnlineStreamResolution(
        streamUrl: streamUrl,
        proxyUrl: raw?['proxyUrl'] as String?,
        fallbackStreamUrl: raw?['fallbackStreamUrl'] as String?,
        fallbackProxyUrl: raw?['fallbackProxyUrl'] as String?,
        headers: headers,
        extension: (raw?['extension'] as String?) ?? 'm4a',
        expiresAtMs: (raw?['expiresAtMs'] as num?)?.toInt() ??
            DateTime.now().add(const Duration(hours: 4)).millisecondsSinceEpoch,
        codec: raw?['codec'] as String?,
        bitrateKbps: (raw?['bitrateKbps'] as num?)?.toInt() ?? 0,
        sampleRateHz: (raw?['sampleRateHz'] as num?)?.toInt() ?? 0,
        relatedTracks: relatedTracks,
        relatedPlaylists: relatedPlaylists,
      );
    } on PlatformException catch (error) {
      throw _wrapPlatformException(error);
    } on MissingPluginException {
      throw const OnlineExtractorException(
        code: 'UNAVAILABLE',
        message: 'Online streaming is unavailable on this platform.',
      );
    }
  }

  @override
  Future<OnlinePlaylist?> getPlaylist(String url) async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'getPlaylist',
        <String, Object?>{'url': url},
      );
      if (raw == null) {
        return null;
      }
      return OnlinePlaylist.fromMap(raw);
    } on PlatformException catch (error) {
      throw _wrapPlatformException(error);
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<OnlineArtist?> getArtist(String url) async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'getArtist',
        <String, Object?>{'url': url},
      );
      if (raw == null) {
        return null;
      }
      return OnlineArtist.fromMap(raw);
    } on PlatformException catch (error) {
      throw _wrapPlatformException(error);
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<String?> getInternalDownloadsDir() async {
    try {
      return await _channel.invokeMethod<String>('getInternalDownloadsDir');
    } on Object {
      return null;
    }
  }

  @override
  Future<String?> cacheThumbnail(String url, String cacheKey) async {
    try {
      return await _channel.invokeMethod<String>(
        'cacheThumbnail',
        <String, Object?>{'url': url, 'cacheKey': cacheKey},
      );
    } on Object {
      return null;
    }
  }

  @override
  Future<Map<String, Object?>> downloadAudioStream({
    required String streamUrl,
    required String destinationPath,
    required String tempPath,
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'downloadAudioStream',
        <String, Object?>{
          'streamUrl': streamUrl,
          'destinationPath': destinationPath,
          'tempPath': tempPath,
        },
      );
      if (raw == null) {
        return const <String, Object?>{'cancelled': true};
      }
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } on PlatformException catch (error) {
      throw _wrapPlatformException(error);
    }
  }

  @override
  Future<void> cancelDownload() async {
    try {
      await _channel.invokeMethod<void>('cancelDownload');
    } on Object {
      // Ignore best-effort cancel errors.
    }
  }

  @override
  Future<String?> probeStreamStatus(String streamUrl) async {
    try {
      return await _channel.invokeMethod<String>(
        'probeStreamStatus',
        <String, Object?>{'streamUrl': streamUrl},
      );
    } on Object {
      return null;
    }
  }
}
