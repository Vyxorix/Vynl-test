import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

const TrackSummary _sampleTrack = TrackSummary(
  id: 'track-001',
  title: 'Night Spinning',
  artist: 'Studio Quartet',
  album: 'Warm Paper Sessions',
  duration: Duration(minutes: 4, seconds: 12),
  sourceLabel: 'Local',
);

void main() {
  group('PlaybackController persistence & mini-player lifecycle', () {
    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
    });

    test('starts idle and hides mini-player on first-ever launch', () async {
      final store = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final container = ProviderContainer(
        overrides: [localKeyValueStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final state = container.read(playbackControllerProvider);
      expect(state.status, PlaybackStatus.idle);
      expect(state.track, isNull);
      expect(state.shouldShowMiniPlayer, isFalse);
    });

    test(
      'restores last loaded track after restart without auto-resuming',
      () async {
        final store1 = await SharedPreferencesKeyValueStore.create(
          allowList: StorageKeys.allowList,
        );
        final container1 = ProviderContainer(
          overrides: [localKeyValueStoreProvider.overrideWithValue(store1)],
        );
        addTearDown(container1.dispose);

        container1
            .read(playbackControllerProvider.notifier)
            .loadTrack(
              _sampleTrack,
              autoPlay: true,
              initialPosition: const Duration(minutes: 1, seconds: 15),
            );
        expect(
          container1.read(playbackControllerProvider).status,
          PlaybackStatus.playing,
        );

        // Allow fire-and-forget SharedPreferences write to flush.
        await Future<void>.delayed(Duration.zero);

        final store2 = await SharedPreferencesKeyValueStore.create(
          allowList: StorageKeys.allowList,
        );
        final container2 = ProviderContainer(
          overrides: [localKeyValueStoreProvider.overrideWithValue(store2)],
        );
        addTearDown(container2.dispose);

        final restored = container2.read(playbackControllerProvider);
        expect(restored.track, _sampleTrack);
        expect(restored.status, PlaybackStatus.paused);
        expect(restored.isPlaying, isFalse);
        expect(restored.isPaused, isTrue);
        expect(restored.shouldShowMiniPlayer, isTrue);
        expect(restored.position, const Duration(minutes: 1, seconds: 15));
      },
    );

    test(
      'retains track metadata when completed and persists across restart',
      () async {
        final store1 = await SharedPreferencesKeyValueStore.create(
          allowList: StorageKeys.allowList,
        );
        final container1 = ProviderContainer(
          overrides: [localKeyValueStoreProvider.overrideWithValue(store1)],
        );
        addTearDown(container1.dispose);

        final notifier = container1.read(playbackControllerProvider.notifier);
        notifier.loadTrack(_sampleTrack, autoPlay: true);
        notifier.markCompleted();

        final completed = container1.read(playbackControllerProvider);
        expect(completed.status, PlaybackStatus.completed);
        expect(completed.isCompleted, isTrue);
        expect(completed.track, _sampleTrack);
        expect(completed.position, _sampleTrack.duration);
        expect(completed.shouldShowMiniPlayer, isTrue);

        await Future<void>.delayed(Duration.zero);

        final store2 = await SharedPreferencesKeyValueStore.create(
          allowList: StorageKeys.allowList,
        );
        final container2 = ProviderContainer(
          overrides: [localKeyValueStoreProvider.overrideWithValue(store2)],
        );
        addTearDown(container2.dispose);

        final restored = container2.read(playbackControllerProvider);
        expect(restored.status, PlaybackStatus.completed);
        expect(restored.track, _sampleTrack);
        expect(restored.shouldShowMiniPlayer, isTrue);
      },
    );

    test(
      'hides mini-player when explicitly cleared and persists clear',
      () async {
      final store1 = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final container1 = ProviderContainer(
        overrides: [localKeyValueStoreProvider.overrideWithValue(store1)],
      );
      addTearDown(container1.dispose);

      final notifier = container1.read(playbackControllerProvider.notifier);
      notifier.loadTrack(_sampleTrack, autoPlay: false);
      expect(
        container1.read(playbackControllerProvider).shouldShowMiniPlayer,
        isTrue,
      );

      notifier.clearTrack();
      final cleared = container1.read(playbackControllerProvider);
      expect(cleared.status, PlaybackStatus.idle);
      expect(cleared.track, isNull);
      expect(cleared.shouldShowMiniPlayer, isFalse);

      await Future<void>.delayed(Duration.zero);

      final store2 = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final container2 = ProviderContainer(
        overrides: [localKeyValueStoreProvider.overrideWithValue(store2)],
      );
      addTearDown(container2.dispose);

      final restored = container2.read(playbackControllerProvider);
      expect(restored.isIdle, isTrue);
      expect(restored.shouldShowMiniPlayer, isFalse);
    });

    test(
      'handles play/pause, replay, seek, shuffle, and repeat transitions',
      () async {
      final store = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final container = ProviderContainer(
        overrides: [localKeyValueStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(playbackControllerProvider.notifier);
      notifier.loadTrack(_sampleTrack, autoPlay: false);
      expect(
        container.read(playbackControllerProvider).status,
        PlaybackStatus.paused,
      );

      notifier.togglePlayPause();
      expect(
        container.read(playbackControllerProvider).status,
        PlaybackStatus.playing,
      );

      notifier.seekTo(const Duration(minutes: 2));
      expect(
        container.read(playbackControllerProvider).position,
        const Duration(minutes: 2),
      );

      notifier.markCompleted();
      notifier.togglePlayPause();
      final replayed = container.read(playbackControllerProvider);
      expect(replayed.status, PlaybackStatus.playing);
      expect(replayed.position, Duration.zero);

      notifier.toggleShuffle();
      expect(
        container.read(playbackControllerProvider).isShuffleEnabled,
        isTrue,
      );

      notifier.cycleRepeatMode();
      expect(
        container.read(playbackControllerProvider).repeatMode,
        RepeatMode.all,
      );
      notifier.cycleRepeatMode();
      expect(
        container.read(playbackControllerProvider).repeatMode,
        RepeatMode.one,
      );
      notifier.cycleRepeatMode();
      expect(
        container.read(playbackControllerProvider).repeatMode,
        RepeatMode.off,
      );
    });
  });

  test('formatPlaybackDuration formats minutes and hours cleanly', () {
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
  });
}
