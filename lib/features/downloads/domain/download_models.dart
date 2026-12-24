import 'package:flutter/foundation.dart';
import 'package:vynl/features/sources/domain/music_source.dart';

/// Real device network connectivity category used for offline/Wi-Fi gating.
enum NetworkConnectionType {
  none,
  wifi,
  cellular,
  other;

  String get displayLabel => switch (this) {
        NetworkConnectionType.none => 'Offline',
        NetworkConnectionType.wifi => 'Wi-Fi',
        NetworkConnectionType.cellular => 'Mobile data',
        NetworkConnectionType.other => 'Connected',
      };

  static NetworkConnectionType fromRaw(String? value) {
    return switch (value) {
      'wifi' => NetworkConnectionType.wifi,
      'cellular' => NetworkConnectionType.cellular,
      'other' => NetworkConnectionType.other,
      _ => NetworkConnectionType.none,
    };
  }
}

/// Lifecycle state of a persisted download entry.
enum DownloadStatus {
  queued,
  downloading,
  paused,
  waitingForNetwork,
  waitingForWifi,
  verifying,
  completed,
  failed,
  cancelled;

  bool get isActive =>
      this == DownloadStatus.queued ||
      this == DownloadStatus.downloading ||
      this == DownloadStatus.verifying;

  bool get isTerminal =>
      this == DownloadStatus.completed ||
      this == DownloadStatus.failed ||
      this == DownloadStatus.cancelled;

  bool get preventsDuplicate =>
      this != DownloadStatus.cancelled && this != DownloadStatus.failed;

  String get displayLabel => switch (this) {
        DownloadStatus.queued => 'Queued',
        DownloadStatus.downloading => 'Downloading',
        DownloadStatus.paused => 'Paused',
        DownloadStatus.waitingForNetwork => 'Waiting for network',
        DownloadStatus.waitingForWifi => 'Waiting for Wi-Fi',
        DownloadStatus.verifying => 'Verifying file',
        DownloadStatus.completed => 'Available offline',
        DownloadStatus.failed => 'Failed',
        DownloadStatus.cancelled => 'Cancelled',
      };

  static DownloadStatus fromStorage(String? value) {
    for (final status in DownloadStatus.values) {
      if (status.name == value) {
        return status;
      }
    }
    return DownloadStatus.failed;
  }
}

/// Persisted record representing one track download in SQLite.
@immutable
class DownloadRecord {
  const DownloadRecord({
    required this.id,
    required this.sourceId,
    required this.trackId,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.destinationPath,
    required this.tempPath,
    required this.bytesDownloaded,
    required this.status,
    required this.supportsPauseResume,
    required this.requiresNetwork,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.totalBytes,
    this.expectedSha256,
    this.actualSha256,
    this.errorMessage,
  });

  final int id;
  final String sourceId;
  final String trackId;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String destinationPath;
  final String tempPath;
  final int bytesDownloaded;
  final int? totalBytes;
  final String? expectedSha256;
  final String? actualSha256;
  final DownloadStatus status;
  final String? errorMessage;
  final bool supportsPauseResume;
  final bool requiresNetwork;
  final int createdAtMs;
  final int updatedAtMs;

  String get compositeKey => composeTrackKey(sourceId, trackId);

  double? get progressFraction {
    final total = totalBytes;
    if (total == null || total <= 0) {
      return status == DownloadStatus.completed ? 1.0 : null;
    }
    return (bytesDownloaded / total).clamp(0.0, 1.0);
  }

  static String composeTrackKey(String sourceId, String trackId) =>
      '$sourceId::$trackId';

  static const Object _unset = Object();

  DownloadRecord copyWith({
    int? id,
    String? destinationPath,
    String? tempPath,
    int? bytesDownloaded,
    Object? totalBytes = _unset,
    Object? expectedSha256 = _unset,
    Object? actualSha256 = _unset,
    DownloadStatus? status,
    Object? errorMessage = _unset,
    bool? supportsPauseResume,
    bool? requiresNetwork,
    int? createdAtMs,
    int? updatedAtMs,
  }) {
    return DownloadRecord(
      id: id ?? this.id,
      sourceId: sourceId,
      trackId: trackId,
      title: title,
      artist: artist,
      album: album,
      durationMs: durationMs,
      destinationPath: destinationPath ?? this.destinationPath,
      tempPath: tempPath ?? this.tempPath,
      bytesDownloaded: bytesDownloaded ?? this.bytesDownloaded,
      totalBytes: identical(totalBytes, _unset)
          ? this.totalBytes
          : totalBytes as int?,
      expectedSha256: identical(expectedSha256, _unset)
          ? this.expectedSha256
          : expectedSha256 as String?,
      actualSha256: identical(actualSha256, _unset)
          ? this.actualSha256
          : actualSha256 as String?,
      status: status ?? this.status,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      supportsPauseResume: supportsPauseResume ?? this.supportsPauseResume,
      requiresNetwork: requiresNetwork ?? this.requiresNetwork,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }
}

/// Request metadata submitted to enqueue a download.
@immutable
class DownloadRequest {
  const DownloadRequest({
    required this.source,
    required this.trackId,
    required this.title,
    required this.artist,
    this.album = '',
    this.durationMs = 0,
    this.fileExtension = 'audio',
    this.destinationPath,
    this.expectedSha256,
    this.totalBytes,
  });

  final MusicSourceDescriptor source;
  final String trackId;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String fileExtension;
  final String? destinationPath;
  final String? expectedSha256;
  final int? totalBytes;
}

/// Outcome returned when attempting to enqueue a download.
@immutable
class EnqueueDownloadResult {
  const EnqueueDownloadResult._({
    required this.added,
    this.record,
    this.duplicate = false,
    this.unsupported = false,
    this.errorMessage,
  });

  factory EnqueueDownloadResult.added(DownloadRecord record) =>
      EnqueueDownloadResult._(added: true, record: record);

  factory EnqueueDownloadResult.duplicate(DownloadRecord existing) =>
      EnqueueDownloadResult._(
        added: false,
        record: existing,
        duplicate: true,
        errorMessage: 'Track is already in your downloads.',
      );

  factory EnqueueDownloadResult.unsupported(String message) =>
      EnqueueDownloadResult._(
        added: false,
        unsupported: true,
        errorMessage: message,
      );

  factory EnqueueDownloadResult.failed(String message) =>
      EnqueueDownloadResult._(
        added: false,
        errorMessage: message,
      );

  final bool added;
  final DownloadRecord? record;
  final bool duplicate;
  final bool unsupported;
  final String? errorMessage;
}

/// Android-permitted app-managed directory usable for offline downloads.
@immutable
class DownloadLocationOption {
  const DownloadLocationOption({
    required this.id,
    required this.label,
    required this.path,
    required this.freeBytes,
    required this.isRemovable,
  });

  final String id;
  final String label;
  final String path;
  final int freeBytes;
  final bool isRemovable;
}

/// Live breakdown of Vynl-managed on-device storage and available free space.
@immutable
class StorageUsageSnapshot {
  const StorageUsageSnapshot({
    this.artworkCacheBytes = 0,
    this.playlistArtBytes = 0,
    this.downloadsBytes = 0,
    this.partialDownloadBytes = 0,
    this.databaseBytes = 0,
    this.freeBytes = 0,
    this.totalBytes = 0,
    this.locations = const <DownloadLocationOption>[],
  });

  final int artworkCacheBytes;
  final int playlistArtBytes;
  final int downloadsBytes;
  final int partialDownloadBytes;
  final int databaseBytes;
  final int freeBytes;
  final int totalBytes;
  final List<DownloadLocationOption> locations;

  int get totalAppManagedBytes =>
      artworkCacheBytes +
      playlistArtBytes +
      downloadsBytes +
      partialDownloadBytes +
      databaseBytes;
}

/// Human-readable binary byte formatter (e.g. `42.5 MB`, `1.8 GB`).
String formatStorageBytes(int bytes) {
  if (bytes <= 0) {
    return '0 B';
  }
  const units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  if (unitIndex == 0) {
    return '$bytes B';
  }
  final formatted = value >= 100
      ? value.toStringAsFixed(0)
      : value >= 10
          ? value.toStringAsFixed(1)
          : value.toStringAsFixed(2);
  return '$formatted ${units[unitIndex]}';
}

/// Outcome returned by a [DownloadAdapter] transfer attempt.
enum DownloadTransferOutcome {
  completed,
  paused,
  cancelled,
  failed,
}

/// Result produced by a [DownloadAdapter] transfer execution.
@immutable
class DownloadTransferResult {
  const DownloadTransferResult({
    required this.outcome,
    required this.bytesDownloaded,
    this.totalBytes,
    this.errorMessage,
  });

  final DownloadTransferOutcome outcome;
  final int bytesDownloaded;
  final int? totalBytes;
  final String? errorMessage;
}

/// Transfer contract implemented by future downloadable sources and tests.
abstract interface class DownloadAdapter {
  Future<DownloadTransferResult> transfer({
    required DownloadRequest request,
    required String tempPath,
    required int resumeFromBytes,
    required void Function(int bytesDownloaded, int? totalBytes) onProgress,
    required bool Function() isCancelled,
    required bool Function() isPaused,
  });
}

/// Platform boundary for connectivity checks, storage usage, and safe file ops.
abstract interface class DeviceStorageBridge {
  Future<NetworkConnectionType> getNetworkStatus();

  Future<StorageUsageSnapshot> getStorageInfo({String? downloadDir});

  Future<int> clearArtworkCache();

  Future<int> clearPartialDownloads();

  Future<String?> computeFileSha256(String filePath);

  Future<bool> deleteManagedFile({
    required String filePath,
    required List<String> allowedRoots,
  });
}
