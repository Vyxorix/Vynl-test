import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/features/playback/data/playback_persistence_repository.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

final playbackPersistenceRepositoryProvider =
    Provider<PlaybackPersistenceRepository>((ref) {
  final store = ref.watch(localKeyValueStoreProvider);
  return PlaybackPersistenceRepository(store);
});

final playbackControllerProvider =
    NotifierProvider<PlaybackController, PlaybackSessionState>(
  PlaybackController.new,
);

/// Coordinates active playback session state and local mini-player persistence.
class PlaybackController extends Notifier<PlaybackSessionState> {
  @override
  PlaybackSessionState build() {
    return ref.watch(playbackPersistenceRepositoryProvider).load();
  }

  void loadTrack(
    TrackSummary track, {
    bool autoPlay = false,
    Duration initialPosition = Duration.zero,
  }) {
    final clampedMs = initialPosition.inMilliseconds.clamp(
      0,
      track.duration.inMilliseconds,
    );
    state = state.copyWith(
      status: autoPlay ? PlaybackStatus.playing : PlaybackStatus.paused,
      track: track,
      position: Duration(milliseconds: clampedMs),
    );
    _persistCurrentState();
  }

  void togglePlayPause() {
    final currentTrack = state.track;
    if (currentTrack == null || state.isIdle) {
      return;
    }

    if (state.isPlaying) {
      state = state.copyWith(status: PlaybackStatus.paused);
    } else if (state.isCompleted) {
      state = state.copyWith(
        status: PlaybackStatus.playing,
        position: Duration.zero,
      );
    } else {
      state = state.copyWith(status: PlaybackStatus.playing);
    }
    _persistCurrentState();
  }

  void pause() {
    if (!state.isPlaying) {
      return;
    }
    state = state.copyWith(status: PlaybackStatus.paused);
    _persistCurrentState();
  }

  void markCompleted() {
    final currentTrack = state.track;
    if (currentTrack == null || state.isIdle) {
      return;
    }
    state = state.copyWith(
      status: PlaybackStatus.completed,
      position: currentTrack.duration,
    );
    _persistCurrentState();
  }

  void seekTo(Duration position) {
    final currentTrack = state.track;
    if (currentTrack == null || state.isIdle) {
      return;
    }
    final clampedMs = position.inMilliseconds.clamp(
      0,
      currentTrack.duration.inMilliseconds,
    );
    final nextPosition = Duration(milliseconds: clampedMs);
    final nextStatus = state.isCompleted && nextPosition < currentTrack.duration
        ? PlaybackStatus.paused
        : state.status;
    state = state.copyWith(position: nextPosition, status: nextStatus);
    _persistCurrentState();
  }

  void toggleShuffle() {
    state = state.copyWith(isShuffleEnabled: !state.isShuffleEnabled);
    _persistCurrentState();
  }

  void cycleRepeatMode() {
    final next = switch (state.repeatMode) {
      PlaybackRepeatMode.off => PlaybackRepeatMode.all,
      PlaybackRepeatMode.all => PlaybackRepeatMode.one,
      PlaybackRepeatMode.one => PlaybackRepeatMode.off,
    };
    state = state.copyWith(repeatMode: next);
    _persistCurrentState();
  }

  void clearTrack() {
    if (state.isIdle) {
      return;
    }
    state = PlaybackSessionState.idle(
      repeatMode: state.repeatMode,
      isShuffleEnabled: state.isShuffleEnabled,
    );
    unawaited(
      ref.read(playbackPersistenceRepositoryProvider).clearTrack(state),
    );
  }

  void _persistCurrentState() {
    unawaited(ref.read(playbackPersistenceRepositoryProvider).save(state));
  }
}
