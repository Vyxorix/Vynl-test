import 'package:flutter/services.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';

/// [DeviceStorageBridge] backed by `com.vyxorix.vynl/local_audio`.
final class AndroidStorageBridge implements DeviceStorageBridge {
  const AndroidStorageBridge([
    this._channel = const MethodChannel('com.vyxorix.vynl/local_audio'),
  ]);

  final MethodChannel _channel;

  @override
  Future<NetworkConnectionType> getNetworkStatus() async {
    try {
      final raw = await _channel.invokeMethod<String>('getNetworkStatus');
      return NetworkConnectionType.fromRaw(raw);
    } on MissingPluginException {
      return NetworkConnectionType.none;
    } on PlatformException {
      return NetworkConnectionType.none;
    }
  }

  @override
  Future<StorageUsageSnapshot> getStorageInfo({String? downloadDir}) async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'getStorageInfo',
        <String, Object?>{
          if (downloadDir != null && downloadDir.isNotEmpty)
            'downloadDir': downloadDir,
        },
      );
      if (raw == null) {
        return const StorageUsageSnapshot();
      }
      final rawLocations = raw['downloadLocations'];
      final locations = <DownloadLocationOption>[];
      if (rawLocations is List<Object?>) {
        for (final entry in rawLocations) {
          if (entry is! Map<Object?, Object?>) {
            continue;
          }
          final path = entry['path'] as String?;
          if (path == null || path.isEmpty) {
            continue;
          }
          locations.add(
            DownloadLocationOption(
              id: (entry['id'] as String?) ?? path,
              label: (entry['label'] as String?) ?? 'App storage',
              path: path,
              freeBytes: _asInt(entry['freeBytes']),
              isRemovable: (entry['isRemovable'] as bool?) ?? false,
            ),
          );
        }
      }

      return StorageUsageSnapshot(
        artworkCacheBytes: _asInt(raw['artworkCacheBytes']),
        playlistArtBytes: _asInt(raw['playlistArtBytes']),
        downloadsBytes: _asInt(raw['downloadsBytes']),
        partialDownloadBytes: _asInt(raw['partialDownloadBytes']),
        databaseBytes: _asInt(raw['databaseBytes']),
        freeBytes: _asInt(raw['freeBytes']),
        totalBytes: _asInt(raw['totalBytes']),
        locations: locations,
      );
    } on MissingPluginException {
      return const StorageUsageSnapshot();
    } on PlatformException {
      return const StorageUsageSnapshot();
    }
  }

  @override
  Future<int> clearArtworkCache() async {
    try {
      final freed = await _channel.invokeMethod<num>('clearArtworkCache');
      return freed?.toInt() ?? 0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }

  @override
  Future<int> clearPartialDownloads() async {
    try {
      final freed = await _channel.invokeMethod<num>('clearPartialDownloads');
      return freed?.toInt() ?? 0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }

  @override
  Future<String?> computeFileSha256(String filePath) async {
    try {
      return await _channel.invokeMethod<String>(
        'computeFileSha256',
        <String, Object?>{'filePath': filePath},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<bool> deleteManagedFile({
    required String filePath,
    required List<String> allowedRoots,
  }) async {
    try {
      final deleted = await _channel.invokeMethod<bool>(
        'deleteManagedFile',
        <String, Object?>{
          'filePath': filePath,
          'allowedRoots': allowedRoots,
        },
      );
      return deleted ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static int _asInt(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return 0;
  }
}
