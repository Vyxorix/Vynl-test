import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/playback/data/playback_persistence_repository.dart';
import 'package:vynl/features/playback/domain/audio_engine.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/domain/playback_queue.dart';
import 'package:vynl/features/playlists/application/playlists_controller.dart';

final audioEngineProvider = Provider<AudioEngine>((ref) {
  throw UnimplementedError(
    'audioEngineProvider must be overridden at app startup.',
  );
});

final playbackPersistenceRepositoryProvider =
    Provider<PlaybackPersistenceRepository>((ref) {
  final store = ref.watch(localKeyValueStoreProvider);
  final db = ref.watch(libraryDatabaseProvider);
  return PlaybackPersistenceRepository(
    store,
    queueStore: SqlitePlaybackQueueStore(db),
  );
});

final playbackControllerProvider =
    NotifierProvider<PlaybackController, PlaybackSessionState>(
  PlaybackController.new,
);

/// Single authoritative controller coordinating real audio playback, queue
/// edits, listening history, and persistence across app restarts.
class PlaybackController extends Notifier<PlaybackSessionState> {
  StreamSubscription<AudioEngineEvent>? _engineSub;
  bool _engineHasLoadedQueue = false;
  bool _engineWasActive = false;
  bool _requestedNotificationPermission = false;
  DateTime _lastPositionPersistAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastObservedIndex = -1;
  String? _lastRecordedHistoryTrackId;

  @override
  PlaybackSessionState build() {
    final repository = ref.watch(playbackPersistenceRepositoryProvider);
    final engine = ref.watch(audioEngineProvider);
    final restored = repository.load();

    _engineHasLoadedQueue = false;
    _engineWasActive = false;
    _lastObservedIndex = restored.currentIndex;
    _lastRecordedHistoryTrackId = null;

    engine.setOnBeforeTaskRemoved(persistPositionNow);
    _engineSub = engine.events.listen(_onEngineEvent);
    ref.onDispose(() {
      engine.setOnBeforeTaskRemoved(null);
      unawaited(_engineSub?.cancel());
      _engineSub = null;
    });

    if (restored.hasTrack) {
      unawaited(_restorePersistedQueue(repository, restored));
    }
    return restored;
  }

  Future<void> _restorePersistedQueue(
    PlaybackPersistenceRepository repository,
    PlaybackSessionState initial,
  ) async {
    final savedQueue = await repository.loadQueue();
    if (!ref.mounted || _engineHasLoadedQueue || savedQueue.isEmpty) {
      return;
    }

    final safeIndex =
        initial.currentIndex >= 0 && initial.currentIndex < savedQueue.length
            ? initial.currentIndex
            : savedQueue.indexWhere((item) => item.id == initial.track?.id);
    if (safeIndex < 0) {
      return;
    }

    state = state.copyWith(
      queue: savedQueue,
      currentIndex: safeIndex,
      track: savedQueue[safeIndex],
    );
  }

  /// Replaces the queue and immediately starts playing [initialIndex].
  Future<void> playQueue(
    List<TrackSummary> tracks, {
    required int initialIndex,
    Duration initialPosition = Duration.zero,
  }) async {
    if (tracks.isEmpty) {
      return;
    }
    final safeIndex = initialIndex.clamp(0, tracks.length - 1);
    final selected = tracks[safeIndex];
    final playableItems = _buildPlayableItems(tracks);

    if (playableItems.isEmpty || selected.resolvePlayableUri() == null) {
      state = state.copyWith(
        status: PlaybackStatus.error,
        track: selected,
        queue: tracks,
        currentIndex: safeIndex,
        position: Duration.zero,
        bufferedPosition: Duration.zero,
        errorMessage: 'This audio file is no longer accessible.',
      );
      _persistState(saveQueue: true);
      return;
    }

    final mappedIndex = playableItems.indexWhere(
      (item) => item.track.id == selected.id,
    );
    final startIdx = mappedIndex >= 0 ? mappedIndex : 0;
    final cleanQueue =
        playableItems.map((item) => item.track).toList(growable: false);

    // Update UI synchronously on frame 1 before any platform call awaits.
    _engineHasLoadedQueue = true;
    _engineWasActive = false;
    _lastObservedIndex = startIdx;
    _lastRecordedHistoryTrackId = null;
    state = state.copyWith(
      status: PlaybackStatus.loading,
      track: cleanQueue[startIdx],
      queue: cleanQueue,
      currentIndex: startIdx,
      position: initialPosition,
      bufferedPosition: Duration.zero,
      errorMessage: null,
    );
    _persistState(saveQueue: true);

    await _requestNotificationPermissionOnce();
    if (!ref.mounted) {
      return;
    }

    final engine = ref.read(audioEngineProvider);
    await engine.setRepeatMode(state.repeatMode);
    await engine.setShuffleEnabled(state.isShuffleEnabled);
    await engine.setSpeed(state.speed);
    await engine.loadQueue(
      playableItems,
      initialIndex: startIdx,
      initialPosition: initialPosition,
      autoPlay: true,
    );
  }

  /// Inserts [tracks] directly after the active track (or starts playback).
  Future<void> playNext(List<TrackSummary> tracks) async {
    final playable = _buildPlayableItems(tracks);
    if (playable.isEmpty) {
      return;
    }
    if (state.isIdle || state.queue.isEmpty) {
      await playQueue(
        playable.map((e) => e.track).toList(growable: false),
        initialIndex: 0,
      );
      return;
    }

    final insertIndex =
        (state.currentIndex + 1).clamp(0, state.queue.length);
    final updatedQueue = List<TrackSummary>.of(state.queue)
      ..insertAll(insertIndex, playable.map((e) => e.track));
    state = state.copyWith(queue: updatedQueue);
    _persistState(saveQueue: true);

    if (_engineHasLoadedQueue) {
      await ref.read(audioEngineProvider).insertItems(insertIndex, playable);
    }
  }

  /// Appends [tracks] to the end of the active queue (or starts playback).
  Future<void> addToQueue(List<TrackSummary> tracks) async {
    final playable = _buildPlayableItems(tracks);
    if (playable.isEmpty) {
      return;
    }
    if (state.isIdle || state.queue.isEmpty) {
      await playQueue(
        playable.map((e) => e.track).toList(growable: false),
        initialIndex: 0,
      );
      return;
    }

    final insertIndex = state.queue.length;
    final updatedQueue = List<TrackSummary>.of(state.queue)
      ..addAll(playable.map((e) => e.track));
    state = state.copyWith(queue: updatedQueue);
    _persistState(saveQueue: true);

    if (_engineHasLoadedQueue) {
      await ref.read(audioEngineProvider).insertItems(insertIndex, playable);
    }
  }

  /// Removes the entry at [index] from the queue without crashing playback.
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= state.queue.length) {
      return;
    }
    if (state.queue.length == 1) {
      await clearTrack();
      return;
    }
    final updatedQueue = List<TrackSummary>.of(state.queue)..removeAt(index);
    var nextIndex = state.currentIndex;
    if (index < state.currentIndex) {
      nextIndex -= 1;
    } else if (index == state.currentIndex && nextIndex >= updatedQueue.length) {
      nextIndex = updatedQueue.length - 1;
    }
    state = state.copyWith(
      queue: updatedQueue,
      currentIndex: nextIndex,
      track: updatedQueue[nextIndex],
    );
    _lastObservedIndex = nextIndex;
    _persistState(saveQueue: true);

    if (_engineHasLoadedQueue) {
      await ref.read(audioEngineProvider).removeItemAt(index);
    }
  }

  /// Reorders the active queue using `ReorderableListView` semantics.
  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    final length = state.queue.length;
    if (oldIndex < 0 || oldIndex >= length) {
      return;
    }
    var adjustedNew = newIndex;
    if (adjustedNew > oldIndex) {
      adjustedNew -= 1;
    }
    if (adjustedNew < 0 || adjustedNew >= length || oldIndex == adjustedNew) {
      return;
    }

    final updated = List<TrackSummary>.of(state.queue);
    final item = updated.removeAt(oldIndex);
    updated.insert(adjustedNew, item);

    var nextActive = state.currentIndex;
    if (state.currentIndex == oldIndex) {
      nextActive = adjustedNew;
    } else if (oldIndex < state.currentIndex &&
        adjustedNew >= state.currentIndex) {
      nextActive -= 1;
    } else if (oldIndex > state.currentIndex &&
        adjustedNew <= state.currentIndex) {
      nextActive += 1;
    }

    _lastObservedIndex = nextActive;
    state = state.copyWith(
      queue: updated,
      currentIndex: nextActive,
      track: updated[nextActive],
    );
    _persistState(saveQueue: true);

    if (_engineHasLoadedQueue) {
      await ref.read(audioEngineProvider).moveItem(oldIndex, adjustedNew);
    }
  }

  Future<void> skipToQueueIndex(int index) async {
    if (index < 0 || index >= state.queue.length) {
      return;
    }
    if (!_engineHasLoadedQueue) {
      await playQueue(state.queue, initialIndex: index);
      return;
    }
    await ref.read(audioEngineProvider).skipToIndex(index, autoPlay: true);
  }

  /// Toggles real play/pause, lazily reloading a restored queue after restart.
  Future<void> togglePlayPause() async {
    final currentTrack = state.track;
    if (currentTrack == null || state.isIdle) {
      return;
    }

    final engine = ref.read(audioEngineProvider);
    if (state.isPlaying) {
      await engine.pause();
      return;
    }

    await _requestNotificationPermissionOnce();
    if (!ref.mounted) {
      return;
    }

    if (!_engineHasLoadedQueue) {
      final queue =
          state.queue.isNotEmpty ? state.queue : <TrackSummary>[currentTrack];
      final resumePosition = state.isCompleted ? Duration.zero : state.position;
      await playQueue(
        queue,
        initialIndex: state.currentIndex >= 0 ? state.currentIndex : 0,
        initialPosition: resumePosition,
      );
      return;
    }

    if (state.hasError) {
      await playQueue(
        state.queue,
        initialIndex: state.currentIndex >= 0 ? state.currentIndex : 0,
        initialPosition: state.position,
      );
      return;
    }

    await engine.play();
  }

  Future<void> pause() async {
    if (!_engineHasLoadedQueue || !state.isPlaying) {
      return;
    }
    await ref.read(audioEngineProvider).pause();
  }

  Future<void> seekTo(Duration position) async {
    final currentTrack = state.track;
    if (currentTrack == null || state.isIdle) {
      return;
    }
    final clamped = PlaybackQueueMath.clampPosition(
      position,
      currentTrack.duration,
    );
    state = state.copyWith(position: clamped);
    if (_engineHasLoadedQueue) {
      await ref.read(audioEngineProvider).seek(clamped);
    }
    _persistState();
  }

  Future<void> skipToNext() async {
    if (state.queue.isEmpty) {
      return;
    }
    if (!_engineHasLoadedQueue) {
      final nextIdx = PlaybackQueueMath.resolveNextIndex(
        queueLength: state.queue.length,
        currentIndex: state.currentIndex,
        repeatMode: state.repeatMode,
      );
      if (nextIdx != null) {
        await playQueue(state.queue, initialIndex: nextIdx);
      }
      return;
    }
    await ref.read(audioEngineProvider).skipToNext();
  }

  Future<void> skipToPrevious() async {
    if (state.queue.isEmpty) {
      return;
    }
    if (!_engineHasLoadedQueue) {
      final prevIdx = PlaybackQueueMath.resolvePreviousIndex(
        queueLength: state.queue.length,
        currentIndex: state.currentIndex,
        currentPosition: state.position,
        repeatMode: state.repeatMode,
      );
      if (prevIdx != null) {
        await playQueue(state.queue, initialIndex: prevIdx);
      }
      return;
    }
    await ref.read(audioEngineProvider).skipToPrevious();
  }

  Future<void> setSpeed(double speed) async {
    final sanitized = PlaybackQueueMath.sanitizeSpeed(speed);
    state = state.copyWith(speed: sanitized);
    if (_engineHasLoadedQueue) {
      await ref.read(audioEngineProvider).setSpeed(sanitized);
    }
    _persistState();
  }

  Future<void> toggleShuffle() async {
    final next = !state.isShuffleEnabled;
    state = state.copyWith(isShuffleEnabled: next);
    if (_engineHasLoadedQueue) {
      await ref.read(audioEngineProvider).setShuffleEnabled(next);
    }
    _persistState();
  }

  Future<void> cycleRepeatMode() async {
    final next = switch (state.repeatMode) {
      PlaybackRepeatMode.off => PlaybackRepeatMode.all,
      PlaybackRepeatMode.all => PlaybackRepeatMode.one,
      PlaybackRepeatMode.one => PlaybackRepeatMode.off,
    };
    state = state.copyWith(repeatMode: next);
    if (_engineHasLoadedQueue) {
      await ref.read(audioEngineProvider).setRepeatMode(next);
    }
    _persistState();
  }

  Future<void> clearTrack() async {
    if (state.isIdle) {
      return;
    }
    _engineHasLoadedQueue = false;
    _engineWasActive = false;
    _lastObservedIndex = -1;
    _lastRecordedHistoryTrackId = null;
    state = PlaybackSessionState.idle(
      repeatMode: state.repeatMode,
      isShuffleEnabled: state.isShuffleEnabled,
      speed: state.speed,
    );
    await ref.read(audioEngineProvider).stop();
    await ref.read(playbackPersistenceRepositoryProvider).clearTrack(state);
  }

  /// Flushes the latest playback position on background or task removal.
  void persistPositionNow() {
    if (state.hasTrack) {
      _persistState(saveQueue: true);
    }
  }

  void _onEngineEvent(AudioEngineEvent event) {
    if (!ref.mounted) {
      return;
    }
    if (event.status == PlaybackStatus.idle) {
      if (!_engineHasLoadedQueue || !_engineWasActive) {
        return;
      }
      if (state.hasTrack) {
        _engineHasLoadedQueue = false;
        _engineWasActive = false;
        _lastObservedIndex = -1;
        state = PlaybackSessionState.idle(
          repeatMode: state.repeatMode,
          isShuffleEnabled: state.isShuffleEnabled,
          speed: state.speed,
        );
        unawaited(
          ref.read(playbackPersistenceRepositoryProvider).clearTrack(state),
        );
      }
      return;
    }
    _engineWasActive = true;

    var queue = state.queue;
    final idx = event.queueIndex >= 0 && event.queueIndex < queue.length
        ? event.queueIndex
        : state.currentIndex;
    var activeTrack =
        (idx >= 0 && idx < queue.length) ? queue[idx] : state.track;

    if (activeTrack != null &&
        event.duration != null &&
        event.duration! > Duration.zero &&
        activeTrack.duration != event.duration) {
      activeTrack = activeTrack.copyWith(duration: event.duration);
      queue = List<TrackSummary>.of(queue);
      if (idx >= 0 && idx < queue.length) {
        queue[idx] = activeTrack;
      }
    }

    final previousStatus = state.status;
    final indexChanged = idx != _lastObservedIndex;
    _lastObservedIndex = idx;

    state = state.copyWith(
      status: event.status,
      track: activeTrack,
      queue: queue,
      currentIndex: idx,
      position: event.position,
      bufferedPosition: event.bufferedPosition,
      speed: event.speed,
      repeatMode: event.repeatMode,
      isShuffleEnabled: event.isShuffleEnabled,
      errorMessage: event.errorMessage,
    );

    if (event.status == PlaybackStatus.playing &&
        activeTrack != null &&
        activeTrack.id != _lastRecordedHistoryTrackId) {
      _lastRecordedHistoryTrackId = activeTrack.id;
      unawaited(
        ref
            .read(playlistsControllerProvider.notifier)
            .recordPlayedTrack(activeTrack.id),
      );
    }

    final statusChanged = previousStatus != event.status;
    final now = DateTime.now();
    if (statusChanged || indexChanged) {
      _lastPositionPersistAt = now;
      _persistState();
    } else if (event.status == PlaybackStatus.playing &&
        now.difference(_lastPositionPersistAt) >= const Duration(seconds: 5)) {
      _lastPositionPersistAt = now;
      _persistState();
    }
  }

  List<PlayableMediaItem> _buildPlayableItems(List<TrackSummary> tracks) {
    final result = <PlayableMediaItem>[];
    for (final track in tracks) {
      final uri = track.resolvePlayableUri();
      if (uri != null) {
        result.add(PlayableMediaItem(track: track, uri: uri));
      }
    }
    return result;
  }

  Future<void> _requestNotificationPermissionOnce() async {
    if (_requestedNotificationPermission) {
      return;
    }
    _requestedNotificationPermission = true;
    try {
      await ref
          .read(localAudioScannerProvider)
          .requestNotificationPermission();
    } on Object {
      // Optional permission request must never block audio playback.
    }
  }

  void _persistState({bool saveQueue = false}) {
    unawaited(
      ref
          .read(playbackPersistenceRepositoryProvider)
          .save(state, saveQueue: saveQueue),
    );
  }
}
