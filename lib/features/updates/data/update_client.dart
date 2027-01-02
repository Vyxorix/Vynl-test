import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/features/updates/domain/update_models.dart';

/// Lightweight pure-Dart client for GitHub Releases and `announcements.json`.
/// Zero telemetry: sends only standard `User-Agent` and `Accept` headers.
class UpdateClient {
  UpdateClient({HttpClient Function()? httpClientFactory})
      : _httpClientFactory = httpClientFactory ?? HttpClient.new;

  final HttpClient Function() _httpClientFactory;

  Future<AppUpdateInfo?> fetchLatestRelease({
    String url = AppInfo.latestReleaseApiUrl,
    bool bypassCache = false,
  }) async {
    final body = await _getText(
      url,
      accept: 'application/vnd.github+json',
      bypassCache: bypassCache,
    );
    if (body == null) {
      return null;
    }
    final decoded = jsonDecode(body);
    if (decoded is! Map<Object?, Object?>) {
      return null;
    }
    return AppUpdateInfo.fromGitHubReleaseJson(decoded);
  }

  Future<List<AppAnnouncement>> fetchAnnouncements({
    String url = AppInfo.announcementsUrl,
    bool bypassCache = false,
  }) async {
    final body = await _getText(
      url,
      accept: 'application/json',
      bypassCache: bypassCache,
    );
    if (body == null) {
      return const <AppAnnouncement>[];
    }
    final decoded = jsonDecode(body);
    if (decoded is! Map<Object?, Object?>) {
      return const <AppAnnouncement>[];
    }
    final rawList = decoded['announcements'];
    if (rawList is! List<Object?>) {
      return const <AppAnnouncement>[];
    }
    final parsed = <AppAnnouncement>[];
    for (final item in rawList) {
      if (item is Map<Object?, Object?>) {
        final ann = AppAnnouncement.fromJson(item);
        if (ann != null) {
          parsed.add(ann);
        }
      }
    }
    return parsed;
  }

  Future<String?> fetchExpectedSha256(String sha256AssetUrl) async {
    final text = await _getText(sha256AssetUrl, accept: 'text/plain');
    if (text == null) {
      return null;
    }
    final match = RegExp(r'\b([0-9a-fA-F]{64})\b').firstMatch(text);
    return match?.group(1)?.toLowerCase();
  }

  Future<({String path, String sha256})> downloadAndHashApk({
    required String apkUrl,
    required String destinationPath,
    required void Function(double progress) onProgress,
    String? expectedSha256,
    int expectedBytes = 0,
  }) async {
    final uri = Uri.tryParse(apkUrl);
    if (uri == null || uri.scheme.toLowerCase() != 'https') {
      throw const FormatException('Invalid update link.');
    }
    final client = _httpClientFactory()
      ..connectionTimeout = const Duration(seconds: 12);
    final file = File(destinationPath);
    final tempFile = File('$destinationPath.part');
    await file.parent.create(recursive: true);
    try {
      final request = await client.getUrl(uri);
      request.headers.set(
        HttpHeaders.userAgentHeader,
        '${AppInfo.appName}/${AppInfo.version}',
      );
      request.followRedirects = true;
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('Update download failed (${response.statusCode}).');
      }
      final total =
          response.contentLength > 0 ? response.contentLength : expectedBytes;
      final sink = tempFile.openWrite();
      var received = 0;
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            onProgress((received / total).clamp(0.0, 1.0));
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (received <= 0) {
        throw const HttpException('Downloaded update file was empty.');
      }
      final bytes = await tempFile.readAsBytes();
      final digest = await Sha256().hash(bytes);
      final actualHex = digest.bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join()
          .toLowerCase();
      if (expectedSha256 != null &&
          expectedSha256.isNotEmpty &&
          actualHex != expectedSha256.toLowerCase()) {
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
        throw const FormatException(
          'Update file check failed. Please try again or download from GitHub.',
        );
      }
      if (await file.exists()) {
        await file.delete();
      }
      await tempFile.rename(file.path);
      return (path: file.path, sha256: actualHex);
    } catch (_) {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  Future<String?> _getText(
    String rawUrl, {
    required String accept,
    bool bypassCache = false,
  }) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.scheme.toLowerCase() != 'https') {
      return null;
    }
    final client = _httpClientFactory()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.acceptHeader, accept);
      request.headers.set(
        HttpHeaders.userAgentHeader,
        '${AppInfo.appName}/${AppInfo.version}',
      );
      if (bypassCache) {
        request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
        request.headers.set('Pragma', 'no-cache');
      }
      request.followRedirects = true;
      final response = await request.close().timeout(
            const Duration(seconds: 10),
          );
      if (response.statusCode == 404) {
        return null;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('Request failed (${response.statusCode}).');
      }
      return await utf8.decodeStream(response);
    } finally {
      client.close(force: true);
    }
  }
}
