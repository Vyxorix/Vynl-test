import 'dart:io';

import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/data/local_library_repository.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/domain/metadata_sanitizer.dart';

/// Coordinates incremental local audio discovery, deduplication, and SQLite sync.
final class LibrarySyncService {
  LibrarySyncService({
    required LocalAudioScanner scanner,
    required LocalLibraryRepository repository,
    this.batchSize = 40,
    this.minDurationMs = 5000,
    this.autoSyncCooldown = const Duration(minutes: 5),
    bool Function(String path)? fileExists,
  })  : _scanner = scanner,
        _repository = repository,
        _fileExists = fileExists ?? _defaultFileExists;

  final LocalAudioScanner _scanner;
  final LocalLibraryRepository _repository;
  final int batchSize;
  final int minDurationMs;
  final Duration autoSyncCooldown;
  final bool Function(String path) _fileExists;

  static bool _defaultFileExists(String path) => File(path).existsSync();

  Future<LibrarySyncSummary>? _inFlightSync;
  Set<String> _lastDiscoveredFolders = const <String>{};

  Set<String> get lastDiscoveredFolders => _lastDiscoveredFolders;

  Future<bool> shouldAutoSync({int? nowMs}) async {
    final lastScanMs = await _repository.getLastScanTimeMs();
    if (lastScanMs == null) {
      return true;
    }
    final currentMs = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return currentMs - lastScanMs >= autoSyncCooldown.inMilliseconds;
  }

  Future<LibrarySyncSummary> sync({
    bool forceFullRescan = false,
    void Function(LibraryScanProgress progress)? onProgress,
    int? nowMs,
  }) {
    final active = _inFlightSync;
    if (active != null) {
      return active;
    }

    final future = _runSync(
      forceFullRescan: forceFullRescan,
      onProgress: onProgress,
      nowMs: nowMs,
    ).whenComplete(() {
      _inFlightSync = null;
    });
    _inFlightSync = future;
    return future;
  }

  Future<LibrarySyncSummary> _runSync({
    required bool forceFullRescan,
    required void Function(LibraryScanProgress progress)? onProgress,
    required int? nowMs,
  }) async {
    final permission = await _scanner.checkPermission();
    if (permission != MediaPermissionStatus.granted) {
      return const LibrarySyncSummary(permissionDenied: true);
    }

    onProgress?.call(
      const LibraryScanProgress(
        isScanning: true,
        phaseLabel: 'Scanning device media index...',
      ),
    );

    final rawInventory = await _scanner.scanInventory(
      minDurationMs: minDurationMs,
    );
    final excludedFolders = await _repository.getExcludedFolders();
    final existingByPath = await _repository.fetchFingerprints();

    final seenPaths = <String>{};
    final discoveredFolders = <String>{};
    final activeItems = <RawAudioInventoryItem>[];

    for (final item in rawInventory) {
      final normalizedPath = MetadataSanitizer.normalizePath(item.filePath);
      if (normalizedPath.isEmpty || !seenPaths.add(normalizedPath)) {
        continue;
      }
      final normalizedFolder = MetadataSanitizer.normalizeFolderPath(
        item.folderPath,
      );
      discoveredFolders.add(normalizedFolder);
      if (!MetadataSanitizer.isPathExcluded(
          normalizedFolder, excludedFolders)) {
        activeItems.add(item);
      }
    }
    _lastDiscoveredFolders = Set<String>.unmodifiable(discoveredFolders);

    final activePathSet = <String>{
      for (final item in activeItems)
        MetadataSanitizer.normalizePath(item.filePath),
    };

    final toInsertItems = <RawAudioInventoryItem>[];
    final toUpdateItems = <RawAudioInventoryItem>[];
    var skippedCount = 0;

    for (final item in activeItems) {
      final normalizedPath = MetadataSanitizer.normalizePath(item.filePath);
      final existing = existingByPath[normalizedPath];
      if (existing == null) {
        toInsertItems.add(item);
        continue;
      }

      if (!forceFullRescan && _isUnchanged(item, existing, _fileExists)) {
        skippedCount++;
      } else {
        toUpdateItems.add(item);
      }
    }

    final removals = existingByPath.keys
        .where((existingPath) => !activePathSet.contains(existingPath))
        .toList(growable: false);

    final pendingExtraction = <RawAudioInventoryItem>[
      ...toInsertItems,
      ...toUpdateItems,
    ];
    final extractedByPath = <String, ExtractedAudioMetadata>{};

    if (pendingExtraction.isNotEmpty) {
      final total = pendingExtraction.length;
      for (var offset = 0; offset < total; offset += batchSize) {
        final end = (offset + batchSize).clamp(0, total);
        final chunk = pendingExtraction.sublist(offset, end);
        onProgress?.call(
          LibraryScanProgress(
            isScanning: true,
            phaseLabel: 'Indexing metadata ($end of $total)...',
            processedItems: end,
            totalItems: total,
          ),
        );

        final results = await _scanner.extractMetadataBatch(chunk);
        for (final meta in results) {
          final key = MetadataSanitizer.normalizePath(meta.filePath);
          if (key.isNotEmpty) {
            extractedByPath[key] = meta;
          }
        }
      }
    }

    final inserts = toInsertItems
        .map(
          (item) => MetadataSanitizer.buildTrack(
            inventory: item,
            extracted: extractedByPath[MetadataSanitizer.normalizePath(
              item.filePath,
            )],
          ),
        )
        .toList(growable: false);

    final updates = toUpdateItems.map((item) {
      final path = MetadataSanitizer.normalizePath(item.filePath);
      final existing = existingByPath[path];
      return MetadataSanitizer.buildTrack(
        inventory: item,
        extracted: extractedByPath[path],
        isLiked: existing?.isLiked ?? false,
      );
    }).toList(growable: false);

    final protectedFieldsByPath = <String, Set<String>>{};
    for (final item in toUpdateItems) {
      final path = MetadataSanitizer.normalizePath(item.filePath);
      final edited = existingByPath[path]?.userEditedFields;
      if (edited != null && edited.isNotEmpty) {
        protectedFieldsByPath[path] = edited;
      }
    }

    final scanMs = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    await _repository.applySyncDelta(
      inserts: inserts,
      updates: updates,
      removals: removals,
      scanTimeMs: scanMs,
      protectedFieldsByPath: protectedFieldsByPath,
    );

    onProgress?.call(const LibraryScanProgress(isScanning: false));

    return LibrarySyncSummary(
      addedCount: inserts.length,
      updatedCount: updates.length,
      removedCount: removals.length,
      skippedCount: skippedCount,
      totalTracks: activeItems.length,
      permissionDenied: false,
    );
  }

  static bool _isUnchanged(
    RawAudioInventoryItem item,
    DbTrackFingerprint existing,
    bool Function(String path) fileExists,
  ) {
    if (item.dateModifiedMs != existing.dateModifiedMs ||
        item.fileSizeBytes != existing.fileSizeBytes) {
      return false;
    }
    final artwork = existing.artworkPath;
    if (artwork != null && artwork.isNotEmpty && !fileExists(artwork)) {
      return false;
    }
    return true;
  }
}
