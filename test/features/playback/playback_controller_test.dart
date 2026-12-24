import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

import '../../helpers/fake_audio_engine.dart';

const TrackSummary _trackA = TrackSummary(
  id: 'track-001',
  title: 'Night Spinning',
  artist: 'Studio Quartet',
  album: 'Warm Paper Sessions',
  duration: Duration(minutes: 4, seconds: 12),
  contentUri: 'content://media/external/audio/media/1',
  filePath: '/music/night.flac',
);

const TrackSummary _trackB = TrackSummary(
  id: 'track-002',
  title: 'Side Two',
  artist: 'Studio Quartet',
  album: 'Warm Paper Sessions',
  duration: Duration(minutes: 3, seconds: 30),
  contentUri: 'content://media/external/audio/media/2',
  filePath: '/music/side_two.flac',
);

final class _NoopScanner implements LocalAudioScanner {
  @override
  Future<MediaPermissionStatus> checkPermission() async {
    return MediaPermissionStatus.granted;
  }

  @override
  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<RawAudioInventoryItem> items,
  ) async {
    return const <ExtractedAudioMetadata>[];
  }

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
  }) async {
    return const <RawAudioInventoryItem>[];
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  group('PlaybackController real engine coordination', () {
    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
    });

    test('starts idle on first launch', () async {
      final store = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final db = await LibraryDatabase.openInMemory();
      final engine = FakeAudioEngine();
      addTearDown(engine.dispose);
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_NoopScanner()),
          audioEngineProvider.overrideWithValue(engine),
        ],
      );
      addTearDown(container.dispose);

      final state = container.read(playbackControllerProvider);
      expect(state.status, PlaybackStatus.idle);
      expect(state.track, isNull);
      expect(state.shouldShowMiniPlayer, isFalse);
    });

    test('persists queue across restart without auto-resuming', () async {
      final store1 = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final db1 = await LibraryDatabase.openInMemory();
      final engine1 = FakeAudioEngine();
      addTearDown(engine1.dispose);
      addTearDown(db1.close);

      final container1 = ProviderContainer(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store1),
          libraryDatabaseProvider.overrideWithValue(db1),
          localAudioScannerProvider.overrideWithValue(_NoopScanner()),
          audioEngineProvider.overrideWithValue(engine1),
        ],
      );
      addTearDown(container1.dispose);

      final notifier1 = container1.read(playbackControllerProvider.notifier);
      await notifier1.playQueue(
        const <TrackSummary>[_trackA, _trackB],
        initialIndex: 1,
        initialPosition: const Duration(seconds: 42),
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        container1.read(playbackControllerProvider).status,
        PlaybackStatus.playing,
      );
      expect(container1.read(playbackControllerProvider).track, _trackB);

      // Recreate controller sharing the same persisted store + SQLite DB.
      final store2 = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final engine2 = FakeAudioEngine();
      addTearDown(engine2.dispose);

      final container2 = ProviderContainer(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store2),
          libraryDatabaseProvider.overrideWithValue(db1),
          localAudioScannerProvider.overrideWithValue(_NoopScanner()),
          audioEngineProvider.overrideWithValue(engine2),
        ],
      );
      addTearDown(container2.dispose);

      container2.read(playbackControllerProvider);
      await Future<void>.delayed(Duration.zero);

      final restored = container2.read(playbackControllerProvider);
      expect(restored.status, PlaybackStatus.paused);
      expect(restored.track, _trackB);
      expect(restored.queue.length, 2);
      expect(restored.currentIndex, 1);
      expect(restored.position, const Duration(seconds: 42));
      expect(engine2.loadQueueCalls, 0);

      // Resuming lazily loads the restored queue from saved position.
      await container2
          .read(playbackControllerProvider.notifier)
          .togglePlayPause();
      expect(engine2.loadQueueCalls, 1);
      expect(engine2.lastInitialPosition, const Duration(seconds: 42));
      expect(engine2.currentIndex, 1);
      expect(
        container2.read(playbackControllerProvider).status,
        PlaybackStatus.playing,
      );
    });

    test('drives next, previous, speed, repeat, shuffle, completion, and clear',
        () async {
      final store = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final db = await LibraryDatabase.openInMemory();
      final engine = FakeAudioEngine();
      addTearDown(engine.dispose);
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_NoopScanner()),
          audioEngineProvider.overrideWithValue(engine),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(playbackControllerProvider.notifier);
      await notifier.playQueue(
        const <TrackSummary>[_trackA, _trackB],
        initialIndex: 0,
      );

      await notifier.skipToNext();
      await Future<void>.delayed(Duration.zero);
      expect(container.read(playbackControllerProvider).track, _trackB);

      await notifier.skipToPrevious();
      await Future<void>.delayed(Duration.zero);
      expect(container.read(playbackControllerProvider).track, _trackA);

      await notifier.setSpeed(1.5);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(playbackControllerProvider).speed, 1.5);

      await notifier.toggleShuffle();
      await notifier.cycleRepeatMode();
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(playbackControllerProvider).isShuffleEnabled,
        isTrue,
      );
      expect(
        container.read(playbackControllerProvider).repeatMode,
        PlaybackRepeatMode.all,
      );

      engine.emitCompleted();
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(playbackControllerProvider).status,
        PlaybackStatus.completed,
      );

      await notifier.clearTrack();
      await Future<void>.delayed(Duration.zero);
      expect(container.read(playbackControllerProvider).isIdle, isTrue);
      expect(await db.loadQueueSnapshot(), isEmpty);
    });

    test('surfaces error state cleanly when URI missing or engine fails',
        () async {
      final store = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final db = await LibraryDatabase.openInMemory();
      final engine = FakeAudioEngine();
      addTearDown(engine.dispose);
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_NoopScanner()),
          audioEngineProvider.overrideWithValue(engine),
        ],
      );
      addTearDown(container.dispose);

      const unplayable = TrackSummary(
        id: 'missing-1',
        title: 'Deleted Song',
        artist: 'Unknown',
        duration: Duration(minutes: 2),
      );
      final notifier = container.read(playbackControllerProvider.notifier);
      await notifier
          .playQueue(const <TrackSummary>[unplayable], initialIndex: 0);

      expect(
        container.read(playbackControllerProvider).status,
        PlaybackStatus.error,
      );
      expect(
        container.read(playbackControllerProvider).errorMessage,
        isNotNull,
      );

      await notifier.playQueue(
        const <TrackSummary>[_trackA],
        initialIndex: 0,
      );
      engine.emitError('File could not be decoded.');
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(playbackControllerProvider).status,
        PlaybackStatus.error,
      );
      expect(
        container.read(playbackControllerProvider).errorMessage,
        'File could not be decoded.',
      );
    });

    test('supports playNext, addToQueue, removeFromQueue, and reorderQueue',
        () async {
      final store = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final db = await LibraryDatabase.openInMemory();
      final engine = FakeAudioEngine();
      addTearDown(engine.dispose);
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_NoopScanner()),
          audioEngineProvider.overrideWithValue(engine),
        ],
      );
      addTearDown(container.dispose);

      const trackC = TrackSummary(
        id: 'track-003',
        title: 'Third Cut',
        artist: 'Studio Quartet',
        album: 'Warm Paper Sessions',
        duration: Duration(minutes: 2, seconds: 10),
        contentUri: 'content://media/external/audio/media/3',
      );

      final notifier = container.read(playbackControllerProvider.notifier);
      await notifier.playQueue(
        const <TrackSummary>[_trackA],
        initialIndex: 0,
      );
      await notifier.addToQueue(const <TrackSummary>[trackC]);
      await notifier.playNext(const <TrackSummary>[_trackB]);

      expect(
        container
            .read(playbackControllerProvider)
            .queue
            .map((t) => t.id)
            .toList(),
        <String>[_trackA.id, _trackB.id, trackC.id],
      );

      await notifier.reorderQueue(2, 1);
      expect(
        container
            .read(playbackControllerProvider)
            .queue
            .map((t) => t.id)
            .toList(),
        <String>[_trackA.id, trackC.id, _trackB.id],
      );

      await notifier.removeFromQueue(1);
      await Future<void>.delayed(Duration.zero);
      expect(
        container
            .read(playbackControllerProvider)
            .queue
            .map((t) => t.id)
            .toList(),
        <String>[_trackA.id, _trackB.id],
      );
    });
  });

  test('formatPlaybackDuration and formatPlaybackSpeed format cleanly', () {
    expect(formatPlaybackDuration(Duration.zero), '0:00');
    expect(formatPlaybackDuration(const Duration(seconds: 9)), '0:09');
    expect(
      formatPlaybackDuration(const Duration(minutes: 4, seconds: 5)),
      '4:05',
    );
    expect(
      formatPlaybackDuration(const Duration(hours: 1, minutes: 3, seconds: 7)),
      '1:03:07',
    );
    expect(formatPlaybackSpeed(1.0), '1×');
    expect(formatPlaybackSpeed(1.25), '1.25×');
    expect(formatPlaybackSpeed(1.5), '1.5×');
  });
}
