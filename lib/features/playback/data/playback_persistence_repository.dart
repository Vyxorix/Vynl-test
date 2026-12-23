import 'dart:convert';

import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Persists the last loaded track and non-playing session state locally.
final class PlaybackPersistenceRepository {
  const PlaybackPersistenceRepository(this._store);

  final LocalKeyValueStore _store;

  PlaybackSessionState load() {
    final rawJson = _store.getString(StorageKeys.playbackSession);
    if (rawJson == null || rawJson.isEmpty) {
      return const PlaybackSessionState.idle();
    }

    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<Object?, Object?>) {
        return const PlaybackSessionState.idle();
      }

      final repeatMode = PlaybackRepeatMode.values.firstWhere(
        (mode) => mode.name == decoded['repeatMode'],
        orElse: () => PlaybackRepeatMode.off,
      );
      final isShuffleEnabled = decoded['isShuffleEnabled'] == true;
      final track = TrackSummary.fromJson(decoded['track']);
      if (track == null) {
        return PlaybackSessionState.idle(
          repeatMode: repeatMode,
          isShuffleEnabled: isShuffleEnabled,
        );
      }

      final rawStatus = decoded['status'];
      final persistedStatus = PlaybackStatus.values.firstWhere(
        (value) => value.name == rawStatus,
        orElse: () => PlaybackStatus.paused,
      );

      // Never automatically resume audio playback after app restart.
      final restoredStatus = switch (persistedStatus) {
        PlaybackStatus.idle => PlaybackStatus.idle,
        PlaybackStatus.completed => PlaybackStatus.completed,
        PlaybackStatus.playing ||
        PlaybackStatus.paused =>
          PlaybackStatus.paused,
      };

      if (restoredStatus == PlaybackStatus.idle) {
        return PlaybackSessionState.idle(
          repeatMode: repeatMode,
          isShuffleEnabled: isShuffleEnabled,
        );
      }

      final rawPositionMs = decoded['positionMs'];
      final maxMs = track.duration.inMilliseconds;
      final clampedMs =
          rawPositionMs is int ? rawPositionMs.clamp(0, maxMs) : 0;
      final restoredPosition = restoredStatus == PlaybackStatus.completed
          ? track.duration
          : Duration(milliseconds: clampedMs);

      return PlaybackSessionState(
        status: restoredStatus,
        track: track,
        position: restoredPosition,
        repeatMode: repeatMode,
        isShuffleEnabled: isShuffleEnabled,
      );
    } on FormatException {
      return const PlaybackSessionState.idle();
    }
  }

  Future<void> save(PlaybackSessionState state) async {
    final track = state.track;
    final payload = <String, Object?>{
      'status': state.isIdle ? PlaybackStatus.idle.name : state.status.name,
      'track': track?.toJson(),
      'positionMs': state.position.inMilliseconds,
      'repeatMode': state.repeatMode.name,
      'isShuffleEnabled': state.isShuffleEnabled,
    };
    await _store.setString(StorageKeys.playbackSession, jsonEncode(payload));
  }

  Future<void> clearTrack(PlaybackSessionState currentState) async {
    await save(
      PlaybackSessionState.idle(
        repeatMode: currentState.repeatMode,
        isShuffleEnabled: currentState.isShuffleEnabled,
      ),
    );
  }
}
