import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/features/lyrics/domain/lyrics_models.dart';

/// Pure-Dart HTTPS client for the documented LRCLIB public API.
///
/// Honors LRCLIB's mandatory client identification (`User-Agent` /
/// `X-User-Agent`), timeouts, HTTP `429 Retry-After`, and polite spacing
/// between requests. Never sends telemetry, accounts, or device identifiers.
final class LrclibClient implements LyricsLookupService {
  LrclibClient({
    this.baseUrl = 'https://lrclib.net',
    this.timeout = const Duration(seconds: 8),
    this.minRequestInterval = const Duration(milliseconds: 500),
    HttpClient Function()? httpClientFactory,
  }) : _httpClientFactory = httpClientFactory ?? HttpClient.new;

  static const String sourceDisplayName = 'LRCLIB';
  static const String clientUserAgent = '${AppInfo.appName}/${AppInfo.version} '
      '(https://github.com/Vyxorix/Vynl-test)';

  final String baseUrl;
  final Duration timeout;
  final Duration minRequestInterval;
  final HttpClient Function() _httpClientFactory;

  DateTime? _lastRequestAt;

  @override
  Future<LyricsLookupResult> lookupExact({
    required String title,
    required String artist,
    required String album,
    required Duration duration,
  }) async {
    final cleanTitle = title.trim();
    final cleanArtist = artist.trim();
    if (cleanTitle.isEmpty || cleanArtist.isEmpty) {
      return const LyricsLookupResult(status: LyricsLookupStatus.notFound);
    }

    final params = <String, String>{
      'track_name': cleanTitle,
      'artist_name': cleanArtist,
      if (album.trim().isNotEmpty) 'album_name': album.trim(),
      if (duration.inSeconds > 0) 'duration': duration.inSeconds.toString(),
    };
    final uri = Uri.parse('$baseUrl/api/get').replace(queryParameters: params);
    final response = await _performGet(uri);
    if (response.status != LyricsLookupStatus.found) {
      return LyricsLookupResult(
        status: response.status,
        errorMessage: response.errorMessage,
        retryAfter: response.retryAfter,
      );
    }

    final decoded = _tryDecodeJson(response.body);
    if (decoded is! Map<String, Object?>) {
      return const LyricsLookupResult(
        status: LyricsLookupStatus.error,
        errorMessage: 'Unexpected response from lyrics service.',
      );
    }
    final candidate = _parseCandidate(decoded);
    if (candidate == null) {
      return const LyricsLookupResult(status: LyricsLookupStatus.notFound);
    }
    return LyricsLookupResult(
      status: LyricsLookupStatus.found,
      candidates: <LyricsLookupCandidate>[candidate],
    );
  }

  @override
  Future<LyricsLookupResult> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const LyricsLookupResult(status: LyricsLookupStatus.notFound);
    }

    final uri = Uri.parse('$baseUrl/api/search').replace(
      queryParameters: <String, String>{'q': trimmed},
    );
    final response = await _performGet(uri);
    if (response.status != LyricsLookupStatus.found) {
      return LyricsLookupResult(
        status: response.status,
        errorMessage: response.errorMessage,
        retryAfter: response.retryAfter,
      );
    }

    final decoded = _tryDecodeJson(response.body);
    if (decoded is! List<Object?>) {
      return const LyricsLookupResult(
        status: LyricsLookupStatus.error,
        errorMessage: 'Unexpected response from lyrics service.',
      );
    }
    final candidates = decoded
        .whereType<Map<String, Object?>>()
        .map(_parseCandidate)
        .whereType<LyricsLookupCandidate>()
        .toList(growable: false);
    if (candidates.isEmpty) {
      return const LyricsLookupResult(status: LyricsLookupStatus.notFound);
    }
    return LyricsLookupResult(
      status: LyricsLookupStatus.found,
      candidates: candidates,
    );
  }

  Future<_RawHttpResponse> _performGet(Uri uri) async {
    final last = _lastRequestAt;
    if (last != null) {
      final elapsed = DateTime.now().difference(last);
      if (elapsed < minRequestInterval) {
        await Future<void>.delayed(minRequestInterval - elapsed);
      }
    }
    _lastRequestAt = DateTime.now();

    final client = _httpClientFactory()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(HttpHeaders.userAgentHeader, clientUserAgent);
      request.headers.set('X-User-Agent', clientUserAgent);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');

      final response = await request.close().timeout(timeout);
      final body = await response.transform(utf8.decoder).join().timeout(
            timeout,
          );

      if (response.statusCode == HttpStatus.ok) {
        return _RawHttpResponse(
          status: LyricsLookupStatus.found,
          body: body,
        );
      }
      if (response.statusCode == HttpStatus.notFound) {
        return const _RawHttpResponse(status: LyricsLookupStatus.notFound);
      }
      if (response.statusCode == HttpStatus.tooManyRequests) {
        final retryRaw = response.headers.value(HttpHeaders.retryAfterHeader);
        final retrySeconds = retryRaw == null ? null : int.tryParse(retryRaw);
        return _RawHttpResponse(
          status: LyricsLookupStatus.rateLimited,
          retryAfter:
              retrySeconds != null ? Duration(seconds: retrySeconds) : null,
          errorMessage: 'Lyrics service busy. Try again shortly.',
        );
      }
      return _RawHttpResponse(
        status: LyricsLookupStatus.error,
        errorMessage: 'Lyrics service returned HTTP ${response.statusCode}.',
      );
    } on TimeoutException {
      return const _RawHttpResponse(
        status: LyricsLookupStatus.error,
        errorMessage: 'Lyrics lookup timed out.',
      );
    } on SocketException {
      return const _RawHttpResponse(
        status: LyricsLookupStatus.offline,
        errorMessage: 'Could not connect to lyrics service.',
      );
    } on HttpException {
      return const _RawHttpResponse(
        status: LyricsLookupStatus.error,
        errorMessage: 'Connection error while loading lyrics.',
      );
    } finally {
      client.close(force: false);
    }
  }

  static Object? _tryDecodeJson(String body) {
    if (body.trim().isEmpty) {
      return null;
    }
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  static LyricsLookupCandidate? _parseCandidate(Map<String, Object?> json) {
    final trackName = (json['trackName'] as String?)?.trim() ?? '';
    final artistName = (json['artistName'] as String?)?.trim() ?? '';
    if (trackName.isEmpty && artistName.isEmpty) {
      return null;
    }
    final synced = json['syncedLyrics'] as String?;
    final plain = json['plainLyrics'] as String?;
    final instrumental = (json['instrumental'] as bool?) ?? false;
    final rawId = json['id'];
    final rawDuration = json['duration'];
    final durationSec = rawDuration is num ? rawDuration.round() : 0;
    return LyricsLookupCandidate(
      sourceName: sourceDisplayName,
      sourceId: rawId?.toString(),
      trackName: trackName,
      artistName: artistName,
      albumName: (json['albumName'] as String?)?.trim() ?? '',
      duration:
          durationSec > 0 ? Duration(seconds: durationSec) : Duration.zero,
      syncedLrc: synced,
      plainLyrics: plain,
      isInstrumental: instrumental,
    );
  }
}

final class _RawHttpResponse {
  const _RawHttpResponse({
    required this.status,
    this.body = '',
    this.errorMessage,
    this.retryAfter,
  });

  final LyricsLookupStatus status;
  final String body;
  final String? errorMessage;
  final Duration? retryAfter;
}
