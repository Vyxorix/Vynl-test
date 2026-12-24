import 'dart:convert';

import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/domain/playback_queue.dart';

/// Persistence contract for storing large playback queues off preferences XML.
abstract interface class PlaybackQueueStore {
  Future<List<TrackSummary>> loadQueue();

  Future<void> saveQueue(List<TrackSummary> tracks);

  Future<void> clearQueue();
}

/// SQLite-backed queue snapshot storage living in [LibraryDatabase].
final class SqlitePlaybackQueueStore implements PlaybackQueueStore {
  const SqlitePlaybackQueueStore(this._database);

  final LibraryDatabase _database;

  @override
  Future<List<TrackSummary>> loadQueue() async {
    final encodedItems = await _database.loadQueueSnapshot();
    final tracks = <TrackSummary>[];
    for (final rawJson in encodedItems) {
      try {
        final decoded = jsonDecode(rawJson);
        final parsed = TrackSummary.fromJson(decoded);
        if (parsed != null) {
          tracks.add(parsed);
        }
      } on FormatException {
        continue;
      }
    }
    return tracks;
  }

  @override
  Future<void> saveQueue(List<TrackSummary> tracks) {
    final encoded = tracks
        .map((track) => jsonEncode(track.toJson()))
        .toList(growable: false);
    return _database.saveQueueSnapshot(encoded);
  }

  @override
  Future<void> clearQueue() => _database.clearQueueSnapshot();
}

/// Persists session scalars in [LocalKeyValueStore] and queue items in SQLite.
final class PlaybackPersistenceRepository {
  const PlaybackPersistenceRepository(
    this._store, {
    PlaybackQueueStore? queueStore,
  }) : _queueStore = queueStore;

  final LocalKeyValueStore _store;
  final PlaybackQueueStore? _queueStore;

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
      final rawSpeed = decoded['speed'];
      final speed = rawSpeed is num
          ? PlaybackQueueMath.sanitizeSpeed(rawSpeed.toDouble())
          : 1.0;

      final track = TrackSummary.fromJson(decoded['track']);
      if (track == null) {
        return PlaybackSessionState.idle(
          repeatMode: repeatMode,
          isShuffleEnabled: isShuffleEnabled,
          speed: speed,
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
        PlaybackStatus.paused ||
        PlaybackStatus.loading ||
        PlaybackStatus.ready ||
        PlaybackStatus.error =>
          PlaybackStatus.paused,
      };

      if (restoredStatus == PlaybackStatus.idle) {
        return PlaybackSessionState.idle(
          repeatMode: repeatMode,
          isShuffleEnabled: isShuffleEnabled,
          speed: speed,
        );
      }

      final rawPositionMs = decoded['positionMs'];
      final maxMs = track.duration.inMilliseconds;
      final clampedMs = rawPositionMs is int
          ? (maxMs > 0 ? rawPositionMs.clamp(0, maxMs) : rawPositionMs)
          : 0;
      final restoredPosition = restoredStatus == PlaybackStatus.completed
          ? track.duration
          : Duration(milliseconds: clampedMs < 0 ? 0 : clampedMs);
      final rawIndex = decoded['currentIndex'];
      final restoredIndex = rawIndex is int && rawIndex >= 0 ? rawIndex : 0;

      return PlaybackSessionState(
        status: restoredStatus,
        track: track,
        queue: <TrackSummary>[track],
        currentIndex: restoredIndex,
        position: restoredPosition,
        speed: speed,
        repeatMode: repeatMode,
        isShuffleEnabled: isShuffleEnabled,
      );
    } on FormatException {
      return const PlaybackSessionState.idle();
    }
  }

  Future<List<TrackSummary>> loadQueue() async {
    final queueStore = _queueStore;
    if (queueStore == null) {
      return const <TrackSummary>[];
    }
    return queueStore.loadQueue();
  }

  Future<void> save(
    PlaybackSessionState state, {
    bool saveQueue = false,
  }) async {
    final track = state.track;
    final payload = <String, Object?>{
      'status': state.isIdle ? PlaybackStatus.idle.name : state.status.name,
      'track': track?.toJson(),
      'currentIndex': state.currentIndex,
      'positionMs': state.position.inMilliseconds,
      'speed': state.speed,
      'repeatMode': state.repeatMode.name,
      'isShuffleEnabled': state.isShuffleEnabled,
    };
    await _store.setString(StorageKeys.playbackSession, jsonEncode(payload));
    if (saveQueue) {
      final queueStore = _queueStore;
      if (queueStore != null) {
        if (state.queue.isEmpty) {
          await queueStore.clearQueue();
        } else {
          await queueStore.saveQueue(state.queue);
        }
      }
    }
  }

  Future<void> clearTrack(PlaybackSessionState currentState) async {
    await save(
      PlaybackSessionState.idle(
        repeatMode: currentState.repeatMode,
        isShuffleEnabled: currentState.isShuffleEnabled,
        speed: currentState.speed,
      ),
      saveQueue: true,
    );
  }
}
