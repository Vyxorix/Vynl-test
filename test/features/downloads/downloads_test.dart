import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/core/theme/vynl_theme.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/data/download_integrity_service.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/downloads/presentation/downloads_screen.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/sources/application/sources_providers.dart';
import 'package:vynl/features/sources/data/local_music_source_provider.dart';
import 'package:vynl/features/sources/domain/music_source.dart';

const MusicSourceDescriptor _downloadableSource = MusicSourceDescriptor(
  id: 'ext_test',
  displayName: 'Test Downloadable Source',
  kind: MusicSourceKind.userExternal,
  isEnabled: true,
  capabilities: MusicSourceCapabilities(
    supportsDownloads: true,
    supportsPauseResume: true,
    requiresNetwork: true,
  ),
);

const MusicSourceDescriptor _noPauseSource = MusicSourceDescriptor(
  id: 'ext_simple',
  displayName: 'Simple Source',
  kind: MusicSourceKind.userExternal,
  isEnabled: true,
  capabilities: MusicSourceCapabilities(
    supportsDownloads: true,
    requiresNetwork: true,
  ),
);

final class _FakeStorageBridge implements DeviceStorageBridge {
  _FakeStorageBridge({
    required this.managedRoot,
    this.networkType = NetworkConnectionType.wifi,
  });

  final String managedRoot;
  NetworkConnectionType networkType;
  int artworkBytes = 4096;
  int partialBytes = 1024;
  final List<String> deletedFiles = <String>[];
  final Map<String, String> hashesByContent = <String, String>{};
  int clearArtworkCalls = 0;
  int clearPartialCalls = 0;

  @override
  Future<NetworkConnectionType> getNetworkStatus() async => networkType;

  @override
  Future<StorageUsageSnapshot> getStorageInfo({String? downloadDir}) async {
    return StorageUsageSnapshot(
      artworkCacheBytes: artworkBytes,
      playlistArtBytes: 512,
      downloadsBytes: 2048,
      partialDownloadBytes: partialBytes,
      databaseBytes: 1024,
      freeBytes: 1024 * 1024 * 100,
      totalBytes: 1024 * 1024 * 500,
      locations: <DownloadLocationOption>[
        DownloadLocationOption(
          id: 'app_internal',
          label: 'App internal storage',
          path: managedRoot,
          freeBytes: 1024 * 1024 * 100,
          isRemovable: false,
        ),
      ],
    );
  }

  @override
  Future<int> clearArtworkCache() async {
    clearArtworkCalls++;
    final freed = artworkBytes;
    artworkBytes = 0;
    return freed;
  }

  @override
  Future<int> clearPartialDownloads() async {
    clearPartialCalls++;
    final freed = partialBytes;
    partialBytes = 0;
    return freed;
  }

  @override
  Future<String?> computeFileSha256(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return null;
    }
    final content = await file.readAsString();
    return hashesByContent[content] ?? 'unknown-digest';
  }

  @override
  Future<bool> deleteManagedFile({
    required String filePath,
    required List<String> allowedRoots,
  }) async {
    const integrity = DownloadIntegrityService();
    if (!integrity.isStrictlyWithinRoots(filePath, allowedRoots)) {
      return false;
    }
    deletedFiles.add(filePath);
    final file = File(filePath);
    if (await file.exists()) {
      await file.delete();
      return true;
    }
    return false;
  }
}

final class _FakeDownloadAdapter implements DownloadAdapter {
  _FakeDownloadAdapter({
    this.payload = 'valid-audio-bytes',
    this.outcome = DownloadTransferOutcome.completed,
    this.errorMessage,
    this.progressSteps = const <int>[],
  });

  final String payload;
  final DownloadTransferOutcome outcome;
  final String? errorMessage;
  final List<int> progressSteps;
  int lastResumeFromBytes = -1;

  @override
  Future<DownloadTransferResult> transfer({
    required DownloadRequest request,
    required String tempPath,
    required int resumeFromBytes,
    required void Function(int bytesDownloaded, int? totalBytes) onProgress,
    required bool Function() isCancelled,
    required bool Function() isPaused,
  }) async {
    lastResumeFromBytes = resumeFromBytes;
    final file = File(tempPath);
    await file.parent.create(recursive: true);

    if (outcome == DownloadTransferOutcome.failed) {
      return DownloadTransferResult(
        outcome: DownloadTransferOutcome.failed,
        bytesDownloaded: resumeFromBytes,
        totalBytes: payload.length,
        errorMessage: errorMessage ?? 'Network interrupted.',
      );
    }

    if (outcome == DownloadTransferOutcome.paused) {
      await file.writeAsString(payload.substring(0, 5));
      return DownloadTransferResult(
        outcome: DownloadTransferOutcome.paused,
        bytesDownloaded: 5,
        totalBytes: payload.length,
      );
    }

    if (isCancelled()) {
      return const DownloadTransferResult(
        outcome: DownloadTransferOutcome.cancelled,
        bytesDownloaded: 0,
      );
    }

    for (final step in progressSteps) {
      onProgress(step, payload.length);
    }

    await file.writeAsString(payload);
    final total = await file.length();
    onProgress(total, total);
    return DownloadTransferResult(
      outcome: DownloadTransferOutcome.completed,
      bytesDownloaded: total,
      totalBytes: total,
    );
  }
}

final class _NoopScanner implements LocalAudioScanner {
  @override
  Future<MediaPermissionStatus> checkPermission() async {
    return MediaPermissionStatus.granted;
  }

  @override
  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<RawAudioInventoryItem> items,
  ) async =>
      const <ExtractedAudioMetadata>[];

  @override
  Future<bool> openAppSettings() async => false;

  @override
  Future<String?> pickPlaylistArtwork() async => null;

  @override
  Future<void> requestNotificationPermission() async {}

  @override
  Future<MediaPermissionStatus> requestPermission() async {
    return MediaPermissionStatus.granted;
  }

  @override
  Future<List<RawAudioInventoryItem>> scanInventory({
    int minDurationMs = 5000,
  }) async =>
      const <RawAudioInventoryItem>[];
}

Future<ProviderContainer> _createContainer({
  required LibraryDatabase db,
  required _FakeStorageBridge bridge,
}) async {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  final store = await SharedPreferencesKeyValueStore.create(
    allowList: StorageKeys.allowList,
  );
  return ProviderContainer(
    overrides: [
      localKeyValueStoreProvider.overrideWithValue(store),
      libraryDatabaseProvider.overrideWithValue(db),
      localAudioScannerProvider.overrideWithValue(_NoopScanner()),
      deviceStorageBridgeProvider.overrideWithValue(bridge),
    ],
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  test('formatStorageBytes formats units cleanly', () {
    expect(formatStorageBytes(0), '0 B');
    expect(formatStorageBytes(512), '512 B');
    expect(formatStorageBytes(1024), '1.00 KB');
    expect(formatStorageBytes(15 * 1024 * 1024), '15.0 MB');
  });

  test('rejects enqueue for non-downloadable local source', () async {
    final tempDir = await Directory.systemTemp.createTemp('vynl_dl_local_');
    final db = await LibraryDatabase.openInMemory();
    final bridge = _FakeStorageBridge(managedRoot: tempDir.path);
    final container = await _createContainer(db: db, bridge: bridge);
    addTearDown(() async {
      container.dispose();
      await db.close();
      await tempDir.delete(recursive: true);
    });

    final notifier = container.read(downloadsControllerProvider.notifier);
    await notifier.refreshEnvironment();

    final localSource = LocalMusicSourceProvider(
      container.read(localLibraryRepositoryProvider),
    );
    expect(localSource.descriptor.capabilities.supportsDownloads, isFalse);

    final result = await notifier.enqueueDownload(
      DownloadRequest(
        source: localSource.descriptor,
        trackId: 'local-1',
        title: 'Local Track',
        artist: 'Artist',
      ),
    );
    expect(result.added, isFalse);
    expect(result.unsupported, isTrue);
    expect(container.read(downloadsControllerProvider).downloads, isEmpty);
  });

  test(
      'enforces duplicate prevention, SHA-256 verification, offline badge, '
      'and safe deletion boundaries', () async {
    final tempDir = await Directory.systemTemp.createTemp('vynl_dl_verify_');
    final userMusicDir =
        await Directory.systemTemp.createTemp('vynl_user_music_');
    final userTrackFile = File(p.join(userMusicDir.path, 'owned.flac'));
    await userTrackFile.writeAsString('user-owned-audio');

    final db = await LibraryDatabase.openInMemory();
    final bridge = _FakeStorageBridge(managedRoot: tempDir.path)
      ..hashesByContent['valid-audio-bytes'] = 'sha256-good'
      ..hashesByContent['corrupt-bytes'] = 'sha256-bad';
    final container = await _createContainer(db: db, bridge: bridge);
    addTearDown(() async {
      container.dispose();
      await db.close();
      await tempDir.delete(recursive: true);
      await userMusicDir.delete(recursive: true);
    });

    final notifier = container.read(downloadsControllerProvider.notifier);
    await notifier.refreshEnvironment();

    // Corrupt payload fails integrity verification and removes temp file.
    final badResult = await notifier.enqueueDownload(
      const DownloadRequest(
        source: _downloadableSource,
        trackId: 'track-bad',
        title: 'Corrupt Song',
        artist: 'Artist',
        expectedSha256: 'sha256-good',
        totalBytes: 13,
      ),
      adapter: _FakeDownloadAdapter(payload: 'corrupt-bytes'),
    );
    expect(badResult.added, isTrue);
    expect(badResult.record?.status, DownloadStatus.failed);
    expect(await File(badResult.record!.tempPath).exists(), isFalse);
    expect(await File(badResult.record!.destinationPath).exists(), isFalse);

    // Retry failed download with valid payload of matching length/hash succeeds.
    final retrySource = await notifier.enqueueDownload(
      const DownloadRequest(
        source: _downloadableSource,
        trackId: 'track-retry',
        title: 'Retry Song',
        artist: 'Artist',
        expectedSha256: 'sha256-good',
        totalBytes: 17,
      ),
      adapter: _FakeDownloadAdapter(
        outcome: DownloadTransferOutcome.failed,
        errorMessage: 'Transient drop',
      ),
    );
    expect(retrySource.record?.status, DownloadStatus.failed);
    final retried = await notifier.retryDownload(
      retrySource.record!.id,
      adapter: _FakeDownloadAdapter(
        progressSteps: const <int>[4, 10],
      ),
    );
    expect(retried?.status, DownloadStatus.completed);
    expect(retried?.bytesDownloaded, 17);

    // Enqueue clean valid track.
    final goodResult = await notifier.enqueueDownload(
      const DownloadRequest(
        source: _downloadableSource,
        trackId: 'track-good',
        title: 'Valid Song',
        artist: 'Artist',
        expectedSha256: 'sha256-good',
        totalBytes: 17,
      ),
      adapter: _FakeDownloadAdapter(
        progressSteps: const <int>[8],
      ),
    );
    expect(goodResult.added, isTrue);
    expect(goodResult.record?.status, DownloadStatus.completed);
    expect(goodResult.record?.actualSha256, 'sha256-good');
    expect(await File(goodResult.record!.destinationPath).exists(), isTrue);
    expect(
      notifier.isTrackAvailableOffline(_downloadableSource.id, 'track-good'),
      isTrue,
    );

    // Duplicate enqueue is prevented without adding a second row.
    final duplicate = await notifier.enqueueDownload(
      const DownloadRequest(
        source: _downloadableSource,
        trackId: 'track-good',
        title: 'Valid Song',
        artist: 'Artist',
      ),
    );
    expect(duplicate.added, isFalse);
    expect(duplicate.duplicate, isTrue);

    // Safety guard refuses deleting user-owned files outside managed root.
    const integrity = DownloadIntegrityService();
    expect(
      integrity
          .isStrictlyWithinRoots(userTrackFile.path, <String>[tempDir.path]),
      isFalse,
    );
    expect(
      await bridge.deleteManagedFile(
        filePath: userTrackFile.path,
        allowedRoots: <String>[tempDir.path],
      ),
      isFalse,
    );
    expect(await userTrackFile.exists(), isTrue);

    // Removing managed download deletes only managed copy.
    final removedManaged = await notifier.removeDownload(goodResult.record!.id);
    expect(removedManaged, isTrue);
    expect(await File(goodResult.record!.destinationPath).exists(), isFalse);
    expect(await userTrackFile.exists(), isTrue);
  });

  test('offline mode, Wi-Fi-only gating, pause/resume, cancel & cache cleanup',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('vynl_dl_policy_');
    final db = await LibraryDatabase.openInMemory();
    final bridge = _FakeStorageBridge(
      managedRoot: tempDir.path,
      networkType: NetworkConnectionType.cellular,
    );
    final container = await _createContainer(db: db, bridge: bridge);
    addTearDown(() async {
      container.dispose();
      await db.close();
      await tempDir.delete(recursive: true);
    });

    final notifier = container.read(downloadsControllerProvider.notifier);
    await notifier.refreshEnvironment();

    // Wi-Fi-only is true by default -> cellular queues as waitingForWifi.
    final wifiGated = await notifier.enqueueDownload(
      const DownloadRequest(
        source: _downloadableSource,
        trackId: 't-wifi',
        title: 'Cellular Track',
        artist: 'Artist',
      ),
    );
    expect(wifiGated.record?.status, DownloadStatus.waitingForWifi);

    // Pause respects capability: allowed on _downloadableSource, denied on _noPauseSource.
    expect(await notifier.pauseDownload(wifiGated.record!.id), isTrue);
    expect(
      container
          .read(downloadsControllerProvider)
          .downloads
          .firstWhere((r) => r.id == wifiGated.record!.id)
          .status,
      DownloadStatus.paused,
    );

    final noPause = await notifier.enqueueDownload(
      const DownloadRequest(
        source: _noPauseSource,
        trackId: 't-nopause',
        title: 'No Pause Track',
        artist: 'Artist',
      ),
    );
    expect(await notifier.pauseDownload(noPause.record!.id), isFalse);

    // Switching to offline mode gates queued/waiting network tracks and updates sources.
    await notifier.setOfflineMode(true);
    expect(
      container
          .read(downloadsControllerProvider)
          .downloads
          .firstWhere((r) => r.id == noPause.record!.id)
          .status,
      DownloadStatus.waitingForNetwork,
    );
    final enabledInOffline = container.read(enabledMusicSourcesProvider);
    expect(
      enabledInOffline.every((s) => !s.descriptor.capabilities.requiresNetwork),
      isTrue,
    );

    // Reconnect on Wi-Fi and disable offline mode -> transitions back to queued.
    bridge.networkType = NetworkConnectionType.wifi;
    await notifier.setOfflineMode(false);
    await notifier.refreshEnvironment();
    expect(
      container
          .read(downloadsControllerProvider)
          .downloads
          .firstWhere((r) => r.id == noPause.record!.id)
          .status,
      DownloadStatus.queued,
    );

    // Resume passes persisted bytesDownloaded to adapter when supported.
    final resumeAdapter = _FakeDownloadAdapter(
      outcome: DownloadTransferOutcome.paused,
    );
    final pausedOnce = await notifier.resumeDownload(
      wifiGated.record!.id,
      adapter: resumeAdapter,
    );
    expect(pausedOnce?.status, DownloadStatus.paused);
    expect(pausedOnce?.bytesDownloaded, 5);
    expect(resumeAdapter.lastResumeFromBytes, 0);

    final resumedSecond = _FakeDownloadAdapter();
    await notifier.resumeDownload(wifiGated.record!.id, adapter: resumedSecond);
    expect(resumedSecond.lastResumeFromBytes, 5);

    // Cancel removes partial file and marks cancelled.
    await notifier.cancelDownload(noPause.record!.id);
    expect(
      container
          .read(downloadsControllerProvider)
          .downloads
          .firstWhere((r) => r.id == noPause.record!.id)
          .status,
      DownloadStatus.cancelled,
    );

    // Artwork cache clear and partial download clear invoke bridge safely.
    await notifier.clearArtworkCache();
    await notifier.clearPartialDownloads();
    expect(bridge.clearArtworkCalls, 1);
    expect(bridge.clearPartialCalls, 1);
    expect(
      container
          .read(downloadsControllerProvider)
          .storageUsage
          .artworkCacheBytes,
      0,
    );
    expect(
      container
          .read(downloadsControllerProvider)
          .storageUsage
          .partialDownloadBytes,
      0,
    );
  });

  testWidgets('DownloadsScreen shows honest empty state and offline banners',
      (tester) async {
    final tempDir = await Directory.systemTemp.createTemp('vynl_dl_ui_');
    final db = await LibraryDatabase.openInMemory();
    final bridge = _FakeStorageBridge(
      managedRoot: tempDir.path,
      networkType: NetworkConnectionType.none,
    );
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    addTearDown(() async {
      await db.close();
      await tempDir.delete(recursive: true);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_NoopScanner()),
          deviceStorageBridgeProvider.overrideWithValue(bridge),
        ],
        child: MaterialApp(
          theme: VynlTheme.dark(),
          home: const DownloadsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No network connection'), findsOneWidget);
    expect(find.text('Downloads & offline'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('No downloads'),
      200,
    );
    expect(find.text('No downloads'), findsOneWidget);

    // Enable Offline mode switch and confirm banner updates cleanly.
    await tester.scrollUntilVisible(
      find.text('Offline mode'),
      -200,
    );
    await tester.tap(find.text('Offline mode'));
    await tester.pumpAndSettle();
    expect(find.text('Offline mode is on'), findsOneWidget);
  });
}
