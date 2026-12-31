import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:vynl/features/playback/domain/audio_engine.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/domain/playback_queue.dart';

/// Deterministic in-memory [AudioEngine] fake for unit and widget tests.
final class FakeAudioEngine implements AudioEngine {
  final StreamController<AudioEngineEvent> _controller =
      StreamController<AudioEngineEvent>.broadcast();
  final StreamController<int?> _sessionIdController =
      StreamController<int?>.broadcast();

  List<PlayableMediaItem> loadedItems = const <PlayableMediaItem>[];
  int currentIndex = -1;
  Duration position = Duration.zero;
  Duration bufferedPosition = Duration.zero;
  double speed = 1.0;
  double volume = 1.0;
  bool skipSilenceEnabled = false;
  PlaybackRepeatMode repeatMode = PlaybackRepeatMode.off;
  bool isShuffleEnabled = false;
  PlaybackStatus status = PlaybackStatus.idle;
  String? errorMessage;

  int loadQueueCalls = 0;
  Duration? lastInitialPosition;
  bool? lastAutoPlay;
  VoidCallback? onBeforeTaskRemoved;

  @override
  Stream<AudioEngineEvent> get events => _controller.stream;

  @override
  Stream<int?> get audioSessionIdStream => _sessionIdController.stream;

  @override
  void setOnBeforeTaskRemoved(VoidCallback? callback) {
    onBeforeTaskRemoved = callback;
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<void> loadQueue(
    List<PlayableMediaItem> items, {
    required int initialIndex,
    Duration initialPosition = Duration.zero,
    bool autoPlay = true,
  }) async {
    loadQueueCalls++;
    lastInitialPosition = initialPosition;
    lastAutoPlay = autoPlay;
    loadedItems = List<PlayableMediaItem>.unmodifiable(items);
    currentIndex = items.isEmpty ? -1 : initialIndex.clamp(0, items.length - 1);
    position = initialPosition;
    bufferedPosition = Duration.zero;
    errorMessage = null;
    status = autoPlay ? PlaybackStatus.playing : PlaybackStatus.paused;
    _emit();
  }

  @override
  Future<void> insertItems(int index, List<PlayableMediaItem> items) async {
    final safeIndex = index.clamp(0, loadedItems.length);
    final updated = List<PlayableMediaItem>.of(loadedItems)
      ..insertAll(safeIndex, items);
    loadedItems = List<PlayableMediaItem>.unmodifiable(updated);
    if (currentIndex >= safeIndex) {
      currentIndex += items.length;
    }
    _emit();
  }

  @override
  Future<void> removeItemAt(int index) async {
    if (index < 0 || index >= loadedItems.length) {
      return;
    }
    if (loadedItems.length == 1) {
      await stop();
      return;
    }
    final updated = List<PlayableMediaItem>.of(loadedItems)..removeAt(index);
    loadedItems = List<PlayableMediaItem>.unmodifiable(updated);
    if (index < currentIndex) {
      currentIndex -= 1;
    } else if (currentIndex >= loadedItems.length) {
      currentIndex = loadedItems.length - 1;
    }
    _emit();
  }

  @override
  Future<void> moveItem(int oldIndex, int newIndex) async {
    if (oldIndex < 0 ||
        oldIndex >= loadedItems.length ||
        newIndex < 0 ||
        newIndex >= loadedItems.length ||
        oldIndex == newIndex) {
      return;
    }
    final updated = List<PlayableMediaItem>.of(loadedItems);
    final moved = updated.removeAt(oldIndex);
    updated.insert(newIndex, moved);
    loadedItems = List<PlayableMediaItem>.unmodifiable(updated);
    if (currentIndex == oldIndex) {
      currentIndex = newIndex;
    } else if (oldIndex < currentIndex && newIndex >= currentIndex) {
      currentIndex -= 1;
    } else if (oldIndex > currentIndex && newIndex <= currentIndex) {
      currentIndex += 1;
    }
    _emit();
  }

  @override
  Future<void> play() async {
    if (loadedItems.isEmpty) {
      return;
    }
    if (status == PlaybackStatus.completed) {
      position = Duration.zero;
    }
    errorMessage = null;
    status = PlaybackStatus.playing;
    _emit();
  }

  @override
  Future<void> pause() async {
    if (loadedItems.isEmpty) {
      return;
    }
    status = PlaybackStatus.paused;
    _emit();
  }

  @override
  Future<void> stop() async {
    loadedItems = const <PlayableMediaItem>[];
    currentIndex = -1;
    position = Duration.zero;
    bufferedPosition = Duration.zero;
    errorMessage = null;
    status = PlaybackStatus.idle;
    _emit();
  }

  @override
  Future<void> seek(Duration position) async {
    final duration = _activeDuration ?? Duration.zero;
    this.position = PlaybackQueueMath.clampPosition(position, duration);
    if (status == PlaybackStatus.completed && this.position < duration) {
      status = PlaybackStatus.paused;
    }
    _emit();
  }

  @override
  Future<void> skipToNext() async {
    final next = PlaybackQueueMath.resolveNextIndex(
      queueLength: loadedItems.length,
      currentIndex: currentIndex,
      repeatMode: repeatMode == PlaybackRepeatMode.one
          ? PlaybackRepeatMode.off
          : repeatMode,
    );
    if (next == null) {
      return;
    }
    currentIndex = next;
    position = Duration.zero;
    errorMessage = null;
    _emit();
  }

  @override
  Future<void> skipToPrevious() async {
    final prev = PlaybackQueueMath.resolvePreviousIndex(
      queueLength: loadedItems.length,
      currentIndex: currentIndex,
      currentPosition: position,
      repeatMode: repeatMode,
    );
    if (prev == null) {
      return;
    }
    currentIndex = prev;
    position = Duration.zero;
    errorMessage = null;
    _emit();
  }

  @override
  Future<void> skipToIndex(
    int index, {
    Duration initialPosition = Duration.zero,
    bool autoPlay = true,
  }) async {
    if (index < 0 || index >= loadedItems.length) {
      return;
    }
    currentIndex = index;
    position = initialPosition;
    errorMessage = null;
    status = autoPlay ? PlaybackStatus.playing : PlaybackStatus.paused;
    _emit();
  }

  @override
  Future<void> setSpeed(double speed) async {
    this.speed = PlaybackQueueMath.sanitizeSpeed(speed);
    _emit();
  }

  @override
  Future<void> setVolume(double volume) async {
    this.volume = volume.clamp(0.0, 1.0);
  }

  @override
  Future<void> setSkipSilenceEnabled(bool enabled) async {
    skipSilenceEnabled = enabled;
  }

  @override
  Future<void> setRepeatMode(PlaybackRepeatMode mode) async {
    repeatMode = mode;
    _emit();
  }

  @override
  Future<void> setShuffleEnabled(bool enabled) async {
    isShuffleEnabled = enabled;
    _emit();
  }

  void emitCompleted() {
    if (loadedItems.isEmpty) {
      return;
    }
    status = PlaybackStatus.completed;
    position = _activeDuration ?? position;
    _emit();
  }

  void emitError(String message) {
    status = PlaybackStatus.error;
    errorMessage = message;
    _emit();
  }

  void emitPosition(Duration nextPosition) {
    position = nextPosition;
    _emit();
  }

  void emitIdle() {
    status = PlaybackStatus.idle;
    _emit();
  }

  Duration? get _activeDuration {
    if (currentIndex < 0 || currentIndex >= loadedItems.length) {
      return null;
    }
    return loadedItems[currentIndex].track.duration;
  }

  void _emit() {
    if (_controller.isClosed) {
      return;
    }
    _controller.add(
      AudioEngineEvent(
        status: status,
        queueIndex: currentIndex,
        position: position,
        bufferedPosition: bufferedPosition,
        duration: _activeDuration,
        speed: speed,
        repeatMode: repeatMode,
        isShuffleEnabled: isShuffleEnabled,
        errorMessage: errorMessage,
      ),
    );
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
    await _sessionIdController.close();
  }
}
