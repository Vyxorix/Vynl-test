import 'package:flutter/services.dart';
import 'package:vynl/features/library/domain/library_models.dart';

/// Android MediaStore & MediaMetadataRetriever implementation of [LocalAudioScanner].
final class AndroidLocalAudioScanner implements LocalAudioScanner {
  const AndroidLocalAudioScanner([
    this._channel = const MethodChannel('com.vyxorix.vynl/local_audio'),
  ]);

  final MethodChannel _channel;

  @override
  Future<MediaPermissionStatus> checkPermission() async {
    final raw = await _channel.invokeMethod<String>('checkPermission');
    return _parsePermission(raw);
  }

  @override
  Future<MediaPermissionStatus> requestPermission() async {
    final raw = await _channel.invokeMethod<String>('requestPermission');
    return _parsePermission(raw);
  }

  @override
  Future<void> requestNotificationPermission() async {
    try {
      await _channel.invokeMethod<bool>('requestNotificationPermission');
    } on PlatformException {
      // Non-fatal: notifications are optional for playback.
    }
  }

  @override
  Future<bool> openAppSettings() async {
    final opened = await _channel.invokeMethod<bool>('openAppSettings');
    return opened ?? false;
  }

  @override
  Future<String?> pickPlaylistArtwork() async {
    try {
      return await _channel.invokeMethod<String>('pickPlaylistArtwork');
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<List<RawAudioInventoryItem>> scanInventory({
    int minDurationMs = 5000,
  }) async {
    final rawItems = await _channel.invokeListMethod<Object?>(
      'scanMediaInventory',
      <String, Object?>{'minDurationMs': minDurationMs},
    );
    if (rawItems == null || rawItems.isEmpty) {
      return const <RawAudioInventoryItem>[];
    }

    final parsed = <RawAudioInventoryItem>[];
    for (final raw in rawItems) {
      if (raw is! Map<Object?, Object?>) {
        continue;
      }
      final filePath = raw['filePath'];
      final contentUri = raw['contentUri'];
      if (filePath is! String ||
          filePath.isEmpty ||
          contentUri is! String ||
          contentUri.isEmpty) {
        continue;
      }

      parsed.add(
        RawAudioInventoryItem(
          mediaStoreId: _toInt(raw['mediaStoreId']) ?? 0,
          contentUri: contentUri,
          filePath: filePath,
          folderPath: (raw['folderPath'] as String?) ?? '/',
          title: raw['title'] as String?,
          artist: raw['artist'] as String?,
          album: raw['album'] as String?,
          durationMs: _toInt(raw['durationMs']),
          trackNumber: _toInt(raw['trackNumber']),
          genre: raw['genre'] as String?,
          dateAddedMs: _toInt(raw['dateAddedMs']) ?? 0,
          dateModifiedMs: _toInt(raw['dateModifiedMs']) ?? 0,
          fileSizeBytes: _toInt(raw['fileSizeBytes']) ?? 0,
        ),
      );
    }
    return parsed;
  }

  @override
  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<RawAudioInventoryItem> items,
  ) async {
    if (items.isEmpty) {
      return const <ExtractedAudioMetadata>[];
    }

    final payload = items
        .map(
          (item) => <String, Object?>{
            'mediaStoreId': item.mediaStoreId,
            'contentUri': item.contentUri,
            'filePath': item.filePath,
          },
        )
        .toList(growable: false);

    final rawList = await _channel.invokeListMethod<Object?>(
      'extractMetadataBatch',
      <String, Object?>{'items': payload},
    );
    if (rawList == null || rawList.isEmpty) {
      return const <ExtractedAudioMetadata>[];
    }

    final extracted = <ExtractedAudioMetadata>[];
    for (final raw in rawList) {
      if (raw is! Map<Object?, Object?>) {
        continue;
      }
      final filePath = raw['filePath'];
      if (filePath is! String || filePath.isEmpty) {
        continue;
      }
      extracted.add(
        ExtractedAudioMetadata(
          filePath: filePath,
          title: raw['title'] as String?,
          artist: raw['artist'] as String?,
          album: raw['album'] as String?,
          durationMs: _toInt(raw['durationMs']),
          trackNumber: _toInt(raw['trackNumber']),
          genre: raw['genre'] as String?,
          artworkPath: raw['artworkPath'] as String?,
        ),
      );
    }
    return extracted;
  }

  static MediaPermissionStatus _parsePermission(String? raw) {
    return switch (raw) {
      'granted' => MediaPermissionStatus.granted,
      'permanentlyDenied' => MediaPermissionStatus.permanentlyDenied,
      'denied' => MediaPermissionStatus.denied,
      _ => MediaPermissionStatus.unknown,
    };
  }

  static int? _toInt(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return null;
  }
}
