import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/downloads/data/android_storage_bridge.dart';
import 'package:vynl/features/downloads/data/download_integrity_service.dart';
import 'package:vynl/features/downloads/data/download_repository.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/sources/domain/music_source.dart';

final deviceStorageBridgeProvider = Provider<DeviceStorageBridge>((ref) {
  return const AndroidStorageBridge();
});

final downloadIntegrityServiceProvider =
    Provider<DownloadIntegrityService>((ref) {
  return const DownloadIntegrityService();
});

final downloadRepositoryProvider = Provider<DownloadRepository>((ref) {
  final db = ref.watch(libraryDatabaseProvider);
  return DownloadRepository(db);
});

final downloadsControllerProvider =
    NotifierProvider<DownloadsController, DownloadsState>(
  DownloadsController.new,
);

/// Immutable view state for offline mode, download policy, storage, and queue.
@immutable
class DownloadsState {
  const DownloadsState({
    this.isInitialized = false,
    this.isBusy = false,
    this.offlineMode = false,
    this.wifiOnlyDownloads = true,
    this.selectedLocationPath,
    this.networkType = NetworkConnectionType.none,
    this.storageUsage = const StorageUsageSnapshot(),
    this.downloads = const <DownloadRecord>[],
    this.completedTrackKeys = const <String>{},
    this.statusMessage,
  });

  final bool isInitialized;
  final bool isBusy;
  final bool offlineMode;
  final bool wifiOnlyDownloads;
  final String? selectedLocationPath;
  final NetworkConnectionType networkType;
  final StorageUsageSnapshot storageUsage;
  final List<DownloadRecord> downloads;
  final Set<String> completedTrackKeys;
  final String? statusMessage;

  bool get hasNetwork =>
      !offlineMode && networkType != NetworkConnectionType.none;

  bool get isWaitingForNetworkState =>
      offlineMode || networkType == NetworkConnectionType.none;

  int get activeCount =>
      downloads.where((record) => record.status.isActive).length;

  DownloadLocationOption? get activeLocation {
    final locations = storageUsage.locations;
    if (locations.isEmpty) {
      return null;
    }
    final selected = selectedLocationPath;
    if (selected != null && selected.isNotEmpty) {
      for (final loc in locations) {
        if (loc.path == selected) {
          return loc;
        }
      }
    }
    return locations.first;
  }

  static const Object _unset = Object();

  DownloadsState copyWith({
    bool? isInitialized,
    bool? isBusy,
    bool? offlineMode,
    bool? wifiOnlyDownloads,
    Object? selectedLocationPath = _unset,
    NetworkConnectionType? networkType,
    StorageUsageSnapshot? storageUsage,
    List<DownloadRecord>? downloads,
    Set<String>? completedTrackKeys,
    Object? statusMessage = _unset,
  }) {
    return DownloadsState(
      isInitialized: isInitialized ?? this.isInitialized,
      isBusy: isBusy ?? this.isBusy,
      offlineMode: offlineMode ?? this.offlineMode,
      wifiOnlyDownloads: wifiOnlyDownloads ?? this.wifiOnlyDownloads,
      selectedLocationPath: identical(selectedLocationPath, _unset)
          ? this.selectedLocationPath
          : selectedLocationPath as String?,
      networkType: networkType ?? this.networkType,
      storageUsage: storageUsage ?? this.storageUsage,
      downloads: downloads ?? this.downloads,
      completedTrackKeys: completedTrackKeys ?? this.completedTrackKeys,
      statusMessage: identical(statusMessage, _unset)
          ? this.statusMessage
          : statusMessage as String?,
    );
  }
}

class _ActiveTransferFlags {
  bool cancelled = false;
  bool paused = false;
}

/// Manages persistent download queue state, offline policy, and storage info.
class DownloadsController extends Notifier<DownloadsState> {
  final Map<int, _ActiveTransferFlags> _activeFlags =
      <int, _ActiveTransferFlags>{};

  @override
  DownloadsState build() {
    final store = ref.watch(localKeyValueStoreProvider);
    final offlineMode = store.getBool(StorageKeys.offlineMode) ?? false;
    final wifiOnly = store.getBool(StorageKeys.wifiOnlyDownloads) ?? true;
    final selectedPath = store.getString(StorageKeys.downloadLocationPath);
    return DownloadsState(
      offlineMode: offlineMode,
      wifiOnlyDownloads: wifiOnly,
      selectedLocationPath: selectedPath,
    );
  }

  /// Refreshes connectivity, app-managed storage metrics, and persisted queue.
  Future<void> refreshEnvironment() async {
    final bridge = ref.read(deviceStorageBridgeProvider);
    final repo = ref.read(downloadRepositoryProvider);

    final results = await Future.wait<Object>(<Future<Object>>[
      bridge.getNetworkStatus(),
      bridge.getStorageInfo(downloadDir: state.selectedLocationPath),
      repo.listAll(),
      repo.listCompletedTrackKeys(),
    ]);
    if (!ref.mounted) {
      return;
    }

    final networkType = results[0] as NetworkConnectionType;
    final storage = results[1] as StorageUsageSnapshot;
    var records = results[2] as List<DownloadRecord>;
    var completedKeys = results[3] as Set<String>;

    final resolvedLocation = _resolveActiveLocationPath(
      storage.locations,
      state.selectedLocationPath,
    );

    final updatedAny = await _reconcileNetworkGatedStatuses(
      records: records,
      offlineMode: state.offlineMode,
      wifiOnly: state.wifiOnlyDownloads,
      networkType: networkType,
    );
    if (updatedAny) {
      records = await repo.listAll();
      completedKeys = await repo.listCompletedTrackKeys();
    }
    if (!ref.mounted) {
      return;
    }

    state = state.copyWith(
      isInitialized: true,
      networkType: networkType,
      storageUsage: storage,
      selectedLocationPath: resolvedLocation,
      downloads: records,
      completedTrackKeys: completedKeys,
    );
  }

  Future<void> setOfflineMode(bool enabled) async {
    final store = ref.read(localKeyValueStoreProvider);
    await store.setBool(StorageKeys.offlineMode, enabled);
    if (!ref.mounted) {
      return;
    }
    if (enabled) {
      for (final entry in _activeFlags.entries) {
        entry.value.paused = true;
      }
    }
    state = state.copyWith(offlineMode: enabled, statusMessage: null);
    await _reconcileNetworkGatedStatuses(
      records: state.downloads,
      offlineMode: enabled,
      wifiOnly: state.wifiOnlyDownloads,
      networkType: state.networkType,
    );
    await _reloadQueueOnly();
  }

  Future<void> setWifiOnlyDownloads(bool enabled) async {
    final store = ref.read(localKeyValueStoreProvider);
    await store.setBool(StorageKeys.wifiOnlyDownloads, enabled);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(wifiOnlyDownloads: enabled, statusMessage: null);
    await _reconcileNetworkGatedStatuses(
      records: state.downloads,
      offlineMode: state.offlineMode,
      wifiOnly: enabled,
      networkType: state.networkType,
    );
    await _reloadQueueOnly();
  }

  Future<void> setDownloadLocation(String path) async {
    final allowed = state.storageUsage.locations.map((loc) => loc.path);
    if (allowed.isNotEmpty && !allowed.contains(path)) {
      return;
    }
    final store = ref.read(localKeyValueStoreProvider);
    await store.setString(StorageKeys.downloadLocationPath, path);
    if (!ref.mounted) {
      return;
    }
    final storage = await ref
        .read(deviceStorageBridgeProvider)
        .getStorageInfo(downloadDir: path);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      selectedLocationPath: path,
      storageUsage: storage,
      statusMessage: null,
    );
  }

  /// Clears extracted cover art cache without modifying user-owned audio files.
  Future<int> clearArtworkCache() async {
    state = state.copyWith(isBusy: true, statusMessage: null);
    final bridge = ref.read(deviceStorageBridgeProvider);
    final freed = await bridge.clearArtworkCache();
    await ref.read(libraryDatabaseProvider).clearArtworkPaths();
    await ref.read(libraryControllerProvider.notifier).refreshFromDatabase();
    final storage =
        await bridge.getStorageInfo(downloadDir: state.selectedLocationPath);
    if (!ref.mounted) {
      return freed;
    }
    state = state.copyWith(
      isBusy: false,
      storageUsage: storage,
      statusMessage: freed > 0
          ? 'Cleared ${formatStorageBytes(freed)} from artwork cache.'
          : 'Artwork cache is already empty.',
    );
    return freed;
  }

  /// Removes incomplete `.part` files inside Vynl-managed download directories.
  Future<int> clearPartialDownloads() async {
    state = state.copyWith(isBusy: true, statusMessage: null);
    final bridge = ref.read(deviceStorageBridgeProvider);
    final freed = await bridge.clearPartialDownloads();
    final storage =
        await bridge.getStorageInfo(downloadDir: state.selectedLocationPath);
    if (!ref.mounted) {
      return freed;
    }
    state = state.copyWith(
      isBusy: false,
      storageUsage: storage,
      statusMessage: freed > 0
          ? 'Removed ${formatStorageBytes(freed)} of incomplete downloads.'
          : 'No incomplete downloads to remove.',
    );
    return freed;
  }

  bool isTrackAvailableOffline(String sourceId, String trackId) {
    return state.completedTrackKeys.contains(
      DownloadRecord.composeTrackKey(sourceId, trackId),
    );
  }

  /// Enqueues a track only when the provider declares download capability.
  Future<EnqueueDownloadResult> enqueueDownload(
    DownloadRequest request, {
    DownloadAdapter? adapter,
  }) async {
    if (!request.source.capabilities.supportsDownloads) {
      return EnqueueDownloadResult.unsupported(
        '${request.source.displayName} does not support downloads.',
      );
    }

    final repo = ref.read(downloadRepositoryProvider);
    final existing = await repo.findBySourceAndTrack(
      request.source.id,
      request.trackId,
    );
    if (existing != null) {
      if (existing.status.preventsDuplicate) {
        return EnqueueDownloadResult.duplicate(existing);
      }
      final retryRecord = await retryDownload(existing.id, adapter: adapter);
      if (retryRecord != null) {
        return EnqueueDownloadResult.added(retryRecord);
      }
      return EnqueueDownloadResult.failed('Could not restart download.');
    }

    final allowedRoots = _managedDownloadRoots();
    final integrity = ref.read(downloadIntegrityServiceProvider);
    final baseDir = state.activeLocation?.path ??
        state.selectedLocationPath ??
        (allowedRoots.isNotEmpty ? allowedRoots.first : '');
    if (baseDir.isEmpty && request.destinationPath == null) {
      return EnqueueDownloadResult.failed(
        'No app-managed download location is available.',
      );
    }

    final destinationPath = request.destinationPath ??
        p.join(
          baseDir,
          integrity.buildSafeFileName(
            sourceId: request.source.id,
            trackId: request.trackId,
            extension: request.fileExtension,
          ),
        );
    if (allowedRoots.isNotEmpty &&
        !integrity.isStrictlyWithinRoots(destinationPath, allowedRoots)) {
      return EnqueueDownloadResult.failed(
        'Download location must stay inside app-managed storage.',
      );
    }
    final tempPath = '$destinationPath.part';
    final initialStatus = _evaluateGateStatus(
      requiresNetwork: request.source.capabilities.requiresNetwork,
      offlineMode: state.offlineMode,
      wifiOnly: state.wifiOnlyDownloads,
      networkType: state.networkType,
    );

    final created = await repo.insertQueued(
      sourceId: request.source.id,
      trackId: request.trackId,
      title: request.title,
      artist: request.artist,
      album: request.album,
      durationMs: request.durationMs,
      destinationPath: destinationPath,
      tempPath: tempPath,
      status: initialStatus,
      supportsPauseResume: request.source.capabilities.supportsPauseResume,
      requiresNetwork: request.source.capabilities.requiresNetwork,
      totalBytes: request.totalBytes,
      expectedSha256: request.expectedSha256,
    );
    if (created == null) {
      final concurrent = await repo.findBySourceAndTrack(
        request.source.id,
        request.trackId,
      );
      if (concurrent != null) {
        return EnqueueDownloadResult.duplicate(concurrent);
      }
      return EnqueueDownloadResult.failed('Could not save download.');
    }

    await _reloadQueueOnly();
    if (initialStatus == DownloadStatus.queued && adapter != null) {
      final finalRecord = await _executeTransfer(
        record: created,
        request: request,
        adapter: adapter,
        resumeFromBytes: 0,
      );
      return EnqueueDownloadResult.added(finalRecord);
    }
    return EnqueueDownloadResult.added(created);
  }

  /// Pauses a download only if the owning source declared pause/resume support.
  Future<bool> pauseDownload(int id) async {
    final repo = ref.read(downloadRepositoryProvider);
    final record = await repo.findById(id);
    if (record == null || !record.supportsPauseResume) {
      return false;
    }
    if (record.status.isTerminal || record.status == DownloadStatus.paused) {
      return false;
    }
    final flags = _activeFlags[id];
    if (flags != null) {
      flags.paused = true;
      return true;
    }
    await repo.updateStatus(id: id, status: DownloadStatus.paused);
    await _reloadQueueOnly();
    return true;
  }

  /// Resumes a paused download, enforcing offline and Wi-Fi-only policy.
  Future<DownloadRecord?> resumeDownload(
    int id, {
    DownloadAdapter? adapter,
  }) async {
    final repo = ref.read(downloadRepositoryProvider);
    final record = await repo.findById(id);
    if (record == null || record.status.isTerminal) {
      return record;
    }
    final nextStatus = _evaluateGateStatus(
      requiresNetwork: record.requiresNetwork,
      offlineMode: state.offlineMode,
      wifiOnly: state.wifiOnlyDownloads,
      networkType: state.networkType,
    );
    await repo.updateStatus(id: id, status: nextStatus, clearError: true);
    await _reloadQueueOnly();
    final updated = await repo.findById(id);
    if (updated != null &&
        nextStatus == DownloadStatus.queued &&
        adapter != null) {
      return _executeTransfer(
        record: updated,
        request: _requestFromRecord(updated),
        adapter: adapter,
        resumeFromBytes: updated.supportsPauseResume
            ? updated.bytesDownloaded
            : 0,
      );
    }
    return updated;
  }

  /// Retries a failed or cancelled download, re-checking connectivity gates.
  Future<DownloadRecord?> retryDownload(
    int id, {
    DownloadAdapter? adapter,
  }) async {
    final repo = ref.read(downloadRepositoryProvider);
    final record = await repo.findById(id);
    if (record == null) {
      return null;
    }
    if (record.status != DownloadStatus.failed &&
        record.status != DownloadStatus.cancelled) {
      return record;
    }
    final nextStatus = _evaluateGateStatus(
      requiresNetwork: record.requiresNetwork,
      offlineMode: state.offlineMode,
      wifiOnly: state.wifiOnlyDownloads,
      networkType: state.networkType,
    );
    final resumeBytes =
        record.supportsPauseResume && record.status == DownloadStatus.failed
            ? record.bytesDownloaded
            : 0;
    await repo.updateStatus(
      id: id,
      status: nextStatus,
      bytesDownloaded: resumeBytes,
      clearError: true,
    );
    await _reloadQueueOnly();
    final updated = await repo.findById(id);
    if (updated != null &&
        nextStatus == DownloadStatus.queued &&
        adapter != null) {
      return _executeTransfer(
        record: updated,
        request: _requestFromRecord(updated),
        adapter: adapter,
        resumeFromBytes: resumeBytes,
      );
    }
    return updated;
  }

  /// Cancels an active or pending download and removes its partial `.part` file.
  Future<void> cancelDownload(int id) async {
    final flags = _activeFlags[id];
    if (flags != null) {
      flags.cancelled = true;
    }
    final repo = ref.read(downloadRepositoryProvider);
    final record = await repo.findById(id);
    if (record == null) {
      return;
    }
    await _deleteIfManaged(record.tempPath);
    await repo.updateStatus(
      id: id,
      status: DownloadStatus.cancelled,
      bytesDownloaded: 0,
      clearError: true,
    );
    await _reloadQueueAndStorage();
  }

  /// Removes a record from history and deletes managed files only if strictly
  /// contained within Vynl-managed download roots.
  Future<bool> removeDownload(
    int id, {
    bool deleteManagedFile = true,
  }) async {
    final flags = _activeFlags[id];
    if (flags != null) {
      flags.cancelled = true;
    }
    final repo = ref.read(downloadRepositoryProvider);
    final record = await repo.findById(id);
    if (record == null) {
      return false;
    }
    var deletedAny = false;
    if (deleteManagedFile) {
      final tempDeleted = await _deleteIfManaged(record.tempPath);
      final destDeleted = await _deleteIfManaged(record.destinationPath);
      deletedAny = tempDeleted || destDeleted;
    }
    await repo.deleteRecord(id);
    await _reloadQueueAndStorage();
    return deletedAny;
  }

  Future<DownloadRecord> _executeTransfer({
    required DownloadRecord record,
    required DownloadRequest request,
    required DownloadAdapter adapter,
    required int resumeFromBytes,
  }) async {
    final repo = ref.read(downloadRepositoryProvider);
    final bridge = ref.read(deviceStorageBridgeProvider);
    final integrity = ref.read(downloadIntegrityServiceProvider);
    final flags = _ActiveTransferFlags();
    _activeFlags[record.id] = flags;

    try {
      await repo.updateStatus(
        id: record.id,
        status: DownloadStatus.downloading,
        clearError: true,
      );
      await _reloadQueueOnly();

      final result = await adapter.transfer(
        request: request,
        tempPath: record.tempPath,
        resumeFromBytes: resumeFromBytes,
        onProgress: (bytes, total) {
          unawaited(
            repo
                .updateProgress(
                  id: record.id,
                  bytesDownloaded: bytes,
                  totalBytes: total,
                )
                .then((_) => _reloadQueueOnly()),
          );
        },
        isCancelled: () => flags.cancelled,
        isPaused: () => flags.paused,
      );

      if (flags.cancelled ||
          result.outcome == DownloadTransferOutcome.cancelled) {
        await _deleteIfManaged(record.tempPath);
        await repo.updateStatus(
          id: record.id,
          status: DownloadStatus.cancelled,
          bytesDownloaded: 0,
        );
      } else if (flags.paused ||
          result.outcome == DownloadTransferOutcome.paused) {
        final nextStatus = state.offlineMode
            ? DownloadStatus.waitingForNetwork
            : DownloadStatus.paused;
        await repo.updateStatus(
          id: record.id,
          status: nextStatus,
          bytesDownloaded: result.bytesDownloaded,
          totalBytes: result.totalBytes,
        );
      } else if (result.outcome == DownloadTransferOutcome.failed) {
        await repo.updateStatus(
          id: record.id,
          status: DownloadStatus.failed,
          bytesDownloaded: result.bytesDownloaded,
          totalBytes: result.totalBytes,
          errorMessage: result.errorMessage ?? 'Download failed.',
        );
      } else {
        await repo.updateStatus(
          id: record.id,
          status: DownloadStatus.verifying,
          bytesDownloaded: result.bytesDownloaded,
          totalBytes: result.totalBytes,
        );
        await _reloadQueueOnly();

        final verification = await integrity.verifyAndPromote(
          tempPath: record.tempPath,
          destinationPath: record.destinationPath,
          allowedRoots: _managedDownloadRoots(),
          computeSha256: bridge.computeFileSha256,
          expectedBytes: record.totalBytes ?? result.totalBytes,
          expectedSha256: record.expectedSha256,
        );
        if (verification.ok) {
          await repo.updateStatus(
            id: record.id,
            status: DownloadStatus.completed,
            bytesDownloaded: verification.actualBytes,
            totalBytes: verification.actualBytes,
            actualSha256: verification.actualSha256,
            clearError: true,
          );
        } else {
          await repo.updateStatus(
            id: record.id,
            status: DownloadStatus.failed,
            bytesDownloaded: 0,
            errorMessage:
                verification.errorMessage ?? 'File integrity check failed.',
          );
        }
      }
    } catch (error) {
      await repo.updateStatus(
        id: record.id,
        status: DownloadStatus.failed,
        errorMessage: error.toString(),
      );
    } finally {
      _activeFlags.remove(record.id);
    }

    await _reloadQueueAndStorage();
    return (await repo.findById(record.id)) ?? record;
  }

  Future<bool> _reconcileNetworkGatedStatuses({
    required List<DownloadRecord> records,
    required bool offlineMode,
    required bool wifiOnly,
    required NetworkConnectionType networkType,
  }) async {
    final repo = ref.read(downloadRepositoryProvider);
    var changed = false;
    for (final record in records) {
      if (!record.requiresNetwork) {
        continue;
      }
      if (record.status == DownloadStatus.queued ||
          record.status == DownloadStatus.waitingForNetwork ||
          record.status == DownloadStatus.waitingForWifi) {
        final desired = _evaluateGateStatus(
          requiresNetwork: true,
          offlineMode: offlineMode,
          wifiOnly: wifiOnly,
          networkType: networkType,
        );
        if (desired != record.status) {
          await repo.updateStatus(id: record.id, status: desired);
          changed = true;
        }
      }
    }
    return changed;
  }

  DownloadStatus _evaluateGateStatus({
    required bool requiresNetwork,
    required bool offlineMode,
    required bool wifiOnly,
    required NetworkConnectionType networkType,
  }) {
    if (!requiresNetwork) {
      return DownloadStatus.queued;
    }
    if (offlineMode || networkType == NetworkConnectionType.none) {
      return DownloadStatus.waitingForNetwork;
    }
    if (wifiOnly && networkType != NetworkConnectionType.wifi) {
      return DownloadStatus.waitingForWifi;
    }
    return DownloadStatus.queued;
  }

  List<String> _managedDownloadRoots() {
    final roots = state.storageUsage.locations
        .map((loc) => loc.path)
        .where((path) => path.isNotEmpty)
        .toList(growable: false);
    if (roots.isNotEmpty) {
      return roots;
    }
    final selected = state.selectedLocationPath;
    if (selected != null && selected.isNotEmpty) {
      return <String>[selected];
    }
    return const <String>[];
  }

  Future<bool> _deleteIfManaged(String filePath) async {
    final roots = _managedDownloadRoots();
    if (roots.isEmpty) {
      return false;
    }
    final integrity = ref.read(downloadIntegrityServiceProvider);
    if (!integrity.isStrictlyWithinRoots(filePath, roots)) {
      return false;
    }
    return ref.read(deviceStorageBridgeProvider).deleteManagedFile(
          filePath: filePath,
          allowedRoots: roots,
        );
  }

  String? _resolveActiveLocationPath(
    List<DownloadLocationOption> locations,
    String? current,
  ) {
    if (locations.isEmpty) {
      return current;
    }
    if (current != null &&
        current.isNotEmpty &&
        locations.any((loc) => loc.path == current)) {
      return current;
    }
    return locations.first.path;
  }

  DownloadRequest _requestFromRecord(DownloadRecord record) {
    return DownloadRequest(
      source: MusicSourceDescriptor(
        id: record.sourceId,
        displayName: record.sourceId,
        kind: MusicSourceKind.userExternal,
        isEnabled: true,
        capabilities: MusicSourceCapabilities(
          supportsDownloads: true,
          supportsPauseResume: record.supportsPauseResume,
          requiresNetwork: record.requiresNetwork,
        ),
      ),
      trackId: record.trackId,
      title: record.title,
      artist: record.artist,
      album: record.album,
      durationMs: record.durationMs,
      destinationPath: record.destinationPath,
      expectedSha256: record.expectedSha256,
      totalBytes: record.totalBytes,
    );
  }

  Future<void> _reloadQueueOnly() async {
    final repo = ref.read(downloadRepositoryProvider);
    final results = await Future.wait<Object>(<Future<Object>>[
      repo.listAll(),
      repo.listCompletedTrackKeys(),
    ]);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      downloads: results[0] as List<DownloadRecord>,
      completedTrackKeys: results[1] as Set<String>,
    );
  }

  Future<void> _reloadQueueAndStorage() async {
    final repo = ref.read(downloadRepositoryProvider);
    final bridge = ref.read(deviceStorageBridgeProvider);
    final results = await Future.wait<Object>(<Future<Object>>[
      repo.listAll(),
      repo.listCompletedTrackKeys(),
      bridge.getStorageInfo(downloadDir: state.selectedLocationPath),
    ]);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      downloads: results[0] as List<DownloadRecord>,
      completedTrackKeys: results[1] as Set<String>,
      storageUsage: results[2] as StorageUsageSnapshot,
    );
  }
}
