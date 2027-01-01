import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/core/diagnostics/local_log.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/lyrics/application/lyrics_controller.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/playback/application/playback_enhancements.dart';
import 'package:vynl/features/playback/data/playback_persistence_repository.dart';
import 'package:vynl/features/playback/data/replay_gain_reader.dart';
import 'package:vynl/features/playback/domain/audio_engine.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/domain/playback_queue.dart';
import 'package:vynl/features/playlists/application/playlists_controller.dart';
import 'package:vynl/features/shell/data/android_platform_actions_bridge.dart';
import 'package:vynl/features/stats/application/stats_controller.dart';
import 'package:vynl/features/stats/domain/stats_models.dart';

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

final showContinueListeningProvider =
    NotifierProvider<ContinueListeningPrefController, bool>(
  ContinueListeningPrefController.new,
);

/// Persists whether Home shows the Option A Continue listening card on reopen.
class ContinueListeningPrefController extends Notifier<bool> {
  @override
  bool build() {
    return ref
            .watch(localKeyValueStoreProvider)
            .getBool(StorageKeys.showContinueListening) ??
        true;
  }

  Future<void> setEnabled(bool enabled) async {
    await ref
        .read(localKeyValueStoreProvider)
        .setBool(StorageKeys.showContinueListening, enabled);
    if (ref.mounted) {
      state = enabled;
    }
  }
}

/// Persisted snapshot of a user-saved named playback queue.
@immutable
class SavedQueueSnapshot {
  const SavedQueueSnapshot({
    required this.id,
    required this.name,
    required this.tracks,
    required this.currentIndex,
    required this.positionMs,
  });

  final String id;
  final String name;
  final List<TrackSummary> tracks;
  final int currentIndex;
  final int positionMs;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'name': name,
      'currentIndex': currentIndex,
      'positionMs': positionMs,
      'tracks': tracks.map((t) => t.toJson()).toList(growable: false),
    };
  }

  static SavedQueueSnapshot? fromJson(Object? raw) {
    if (raw is! Map<Object?, Object?>) return null;
    final id = raw['id'];
    final name = raw['name'];
    final rawTracks = raw['tracks'];
    if (id is! String || name is! String || rawTracks is! List<Object?>) {
      return null;
    }
    final tracks = rawTracks
        .map(TrackSummary.fromJson)
        .whereType<TrackSummary>()
        .toList(growable: false);
    if (tracks.isEmpty) return null;
    return SavedQueueSnapshot(
      id: id,
      name: name,
      tracks: tracks,
      currentIndex:
          ((raw['currentIndex'] as int?) ?? 0).clamp(0, tracks.length - 1),
      positionMs: ((raw['positionMs'] as int?) ?? 0).clamp(0, 86400000),
    );
  }
}

final savedQueuesProvider =
    NotifierProvider<SavedQueuesController, List<SavedQueueSnapshot>>(
  SavedQueuesController.new,
);

/// Manages up to 5 named local queues persisted in [StorageKeys.savedQueues].
class SavedQueuesController extends Notifier<List<SavedQueueSnapshot>> {
  static const int maxSavedQueues = 5;

  @override
  List<SavedQueueSnapshot> build() {
    final raw = ref.watch(localKeyValueStoreProvider).getString(
          StorageKeys.savedQueues,
        );
    if (raw == null || raw.isEmpty) return const <SavedQueueSnapshot>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<Object?>) return const <SavedQueueSnapshot>[];
      return decoded
          .map(SavedQueueSnapshot.fromJson)
          .whereType<SavedQueueSnapshot>()
          .take(maxSavedQueues)
          .toList(growable: false);
    } on FormatException {
      return const <SavedQueueSnapshot>[];
    }
  }

  Future<void> saveQueue({
    required String name,
    required List<TrackSummary> tracks,
    required int currentIndex,
    required Duration position,
  }) async {
    if (tracks.isEmpty) return;
    final trimmed = name.trim();
    final safeName = trimmed.isEmpty ? 'Saved queue' : trimmed;
    final snap = SavedQueueSnapshot(
      id: 'q_${DateTime.now().millisecondsSinceEpoch}',
      name: safeName,
      tracks: tracks,
      currentIndex: currentIndex.clamp(0, tracks.length - 1),
      positionMs: position.isNegative ? 0 : position.inMilliseconds,
    );
    final next = <SavedQueueSnapshot>[snap, ...state]
        .take(maxSavedQueues)
        .toList(growable: false);
    await _persist(next);
  }

  Future<void> deleteQueue(String id) async {
    final next = state.where((q) => q.id != id).toList(growable: false);
    await _persist(next);
  }

  Future<void> _persist(List<SavedQueueSnapshot> next) async {
    final encoded = jsonEncode(
      next.map((q) => q.toJson()).toList(growable: false),
    );
    await ref
        .read(localKeyValueStoreProvider)
        .setString(StorageKeys.savedQueues, encoded);
    if (ref.mounted) {
      state = next;
    }
  }
}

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
  bool _isResolvingOnlineTrack = false;
  int _playGeneration = 0;
  String? _activePrimaryStreamUrl;
  String? _activeFallbackStreamUrl;
  String? _activeEngineUriLabel;
  Map<String, String> _activeStreamHeaders = const <String, String>{};
  String? _retriedFallbackTrackId;
  bool _requestedNotificationPermission = false;
  DateTime _lastPositionPersistAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastObservedIndex = -1;
  String? _lastRecordedHistoryTrackId;
  TrackSummary? _activeStatTrack;
  int _activeStatStartedAtMs = 0;
  int _activeStatListenedMs = 0;
  DateTime? _activeStatTickAt;
  String _activeStatSessionId = '';
  int _lastStatEndedAtMs = 0;
  double _replayGainMultiplier = 1.0;
  double _sleepFadeMultiplier = 1.0;
  String? _lastWidgetSignature;
  bool _seekingAbLoop = false;
  bool _crossfadeInActive = false;
  (List<TrackSummary>, int)? _undoQueueBackup;

  bool get canUndoQueueEdit => _undoQueueBackup != null;

  static const Duration _longAudioThreshold = Duration(minutes: 15);
  static const int _maxLongAudioEntries = 40;

  @override
  PlaybackSessionState build() {
    final repository = ref.watch(playbackPersistenceRepositoryProvider);
    final engine = ref.watch(audioEngineProvider);
    final restored = repository.load();

    _playGeneration++;
    _isResolvingOnlineTrack = false;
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
      VynlLocalLog.record(
        'playback',
        'Track URI inaccessible: ${selected.title}',
      );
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
    final activeSelected = cleanQueue[startIdx];
    final isOnlineTrack =
        OnlineSourceConstants.isOnlineTrackUrl(activeSelected.streamUri);
    final generation = ++_playGeneration;

    // Save current long-audio (>15m) progress before switching tracks.
    _saveLongAudioPosition(state.track, state.position);
    var resolvedInitialPos = initialPosition;
    if (resolvedInitialPos == Duration.zero) {
      final remembered = _loadLongAudioPosition(activeSelected);
      if (remembered != null) {
        resolvedInitialPos = remembered;
      }
    }

    // Update UI synchronously on frame 1 before any platform call awaits.
    _engineHasLoadedQueue = !isOnlineTrack;
    _isResolvingOnlineTrack = isOnlineTrack;
    _engineWasActive = false;
    _lastObservedIndex = startIdx;
    _lastRecordedHistoryTrackId = null;
    if (isOnlineTrack) {
      ref
          .read(onlineControllerProvider.notifier)
          .recordSessionTrack(activeSelected.id);
    }
    state = state.copyWith(
      status: PlaybackStatus.loading,
      track: activeSelected,
      queue: cleanQueue,
      currentIndex: startIdx,
      position: resolvedInitialPos,
      bufferedPosition: Duration.zero,
      hasStartedPlaybackInSession: true,
      continueListeningDismissed: false,
      errorMessage: null,
    );
    _persistState(saveQueue: true);

    final engine = ref.read(audioEngineProvider);
    // Pause any previously playing track immediately so stale position/index
    // events never overwrite the newly selected track while resolving.
    if (isOnlineTrack) {
      try {
        await engine.pause();
      } on Object {
        // Ignore best-effort pause before switching online track.
      }
      if (!ref.mounted || generation != _playGeneration) {
        return;
      }
    }

    await _requestNotificationPermissionOnce();
    if (!ref.mounted || generation != _playGeneration) {
      return;
    }

    List<PlayableMediaItem> engineItems = playableItems;
    var engineStartIdx = startIdx;
    _activePrimaryStreamUrl = null;
    _activeFallbackStreamUrl = null;
    _activeEngineUriLabel = null;
    _activeStreamHeaders = const <String, String>{};
    _retriedFallbackTrackId = null;

    if (isOnlineTrack) {
      final onlineCtrl = ref.read(onlineControllerProvider.notifier);
      // 1. Prefer an explicit local file path on the track (e.g. from Saved
      //    offline), 2. memory index, 3. direct SQLite fallback so offline
      //    copies ALWAYS play locally even with zero internet connection.
      final explicitLocal = activeSelected.filePath;
      final String? localDownload = (explicitLocal != null &&
              explicitLocal.isNotEmpty &&
              File(explicitLocal).existsSync())
          ? explicitLocal
          : await onlineCtrl.lookupOfflineFileFromDb(
              trackId: activeSelected.id,
              url: activeSelected.streamUri,
            );
      if (!ref.mounted || generation != _playGeneration) {
        return;
      }
      if (localDownload != null) {
        engineItems = <PlayableMediaItem>[
          PlayableMediaItem(
            track: activeSelected,
            uri: Uri.file(localDownload),
          ),
        ];
        engineStartIdx = 0;
      } else {
        final resolved = await onlineCtrl.resolveStreamUrl(
          activeSelected.streamUri!,
        );
        if (!ref.mounted ||
            generation != _playGeneration ||
            state.track?.id != activeSelected.id) {
          return;
        }
        final resolvedUri = resolved != null
            ? Uri.tryParse(resolved.proxyUrl ?? resolved.streamUrl)
            : null;
        if (resolved == null || resolvedUri == null) {
          _isResolvingOnlineTrack = false;
          final onlineErr = ref.read(onlineControllerProvider).errorMessage;
          state = state.copyWith(
            status: PlaybackStatus.error,
            errorMessage: onlineErr ?? 'Unable to resolve online audio stream.',
          );
          return;
        }
        final useProxy =
            resolved.proxyUrl != null && resolved.proxyUrl!.isNotEmpty;
        _activePrimaryStreamUrl = resolved.streamUrl;
        _activeFallbackStreamUrl =
            resolved.fallbackProxyUrl ?? resolved.fallbackStreamUrl;
        _activeEngineUriLabel = _safeUriLabel(resolvedUri);
        _activeStreamHeaders =
            useProxy ? const <String, String>{} : resolved.headers;
        engineItems = <PlayableMediaItem>[
          PlayableMediaItem(
            track: activeSelected,
            uri: resolvedUri,
            headers: !useProxy && resolved.headers.isNotEmpty
                ? resolved.headers
                : null,
          ),
        ];
        engineStartIdx = 0;
      }
    }

    _isResolvingOnlineTrack = false;
    if (!ref.mounted || generation != _playGeneration) {
      return;
    }
    final enhancements = ref.read(playbackEnhancementsProvider);
    await engine.setRepeatMode(state.repeatMode);
    await engine.setShuffleEnabled(state.isShuffleEnabled);
    await engine.setSpeed(state.speed);
    await engine.setSkipSilenceEnabled(enhancements.skipSilence);
    await refreshReplayGain();
    await engine.loadQueue(
      engineItems,
      initialIndex: engineStartIdx,
      initialPosition: resolvedInitialPos,
      autoPlay: true,
    );
    // Start fetching lyrics & preloading next 1–2 tracks silently right away.
    unawaited(
      ref.read(lyricsControllerProvider.notifier).prefetchForTrack(
            activeSelected,
          ),
    );
    if (isOnlineTrack) {
      ref
          .read(onlineControllerProvider.notifier)
          .preloadUpcomingTracks(cleanQueue, startIdx);
    }
  }

  static String _safeUriLabel(Uri uri) {
    final portPart = uri.hasPort ? ':${uri.port}' : '';
    return '${uri.scheme}://${uri.host}$portPart';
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

    final insertIndex = (state.currentIndex + 1).clamp(0, state.queue.length);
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
    _undoQueueBackup = (List<TrackSummary>.of(state.queue), state.currentIndex);
    final updatedQueue = List<TrackSummary>.of(state.queue)..removeAt(index);
    var nextIndex = state.currentIndex;
    if (index < state.currentIndex) {
      nextIndex -= 1;
    } else if (index == state.currentIndex &&
        nextIndex >= updatedQueue.length) {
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

  /// Reorders the active queue using already-adjusted `onReorderItem` indexes.
  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    final length = state.queue.length;
    if (oldIndex < 0 ||
        oldIndex >= length ||
        newIndex < 0 ||
        newIndex >= length ||
        oldIndex == newIndex) {
      return;
    }

    final updated = List<TrackSummary>.of(state.queue);
    final item = updated.removeAt(oldIndex);
    updated.insert(newIndex, item);

    var nextActive = state.currentIndex;
    if (state.currentIndex == oldIndex) {
      nextActive = newIndex;
    } else if (oldIndex < state.currentIndex &&
        newIndex >= state.currentIndex) {
      nextActive -= 1;
    } else if (oldIndex > state.currentIndex &&
        newIndex <= state.currentIndex) {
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
      await ref.read(audioEngineProvider).moveItem(oldIndex, newIndex);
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

  /// Dismisses the Continue listening card for this launch without clearing
  /// saved session state.
  void dismissContinueListening() {
    if (state.shouldShowContinueListening) {
      state = state.copyWith(continueListeningDismissed: true);
    }
  }

  /// Sets A–B loop start point at current playback position.
  void setLoopPointA() {
    if (!state.hasTrack) {
      return;
    }
    final pos = state.position;
    final end = state.loopEnd;
    state = state.copyWith(
      loopStart: pos,
      loopEnd: end != null && end <= pos ? null : end,
    );
  }

  /// Sets A–B loop end point at current playback position (if after A).
  void setLoopPointB() {
    if (!state.hasTrack) {
      return;
    }
    final pos = state.position;
    final start = state.loopStart ?? Duration.zero;
    if (pos <= start) {
      return;
    }
    state = state.copyWith(loopStart: start, loopEnd: pos);
  }

  /// Clears any active A–B loop bounds.
  void clearAbLoop() {
    if (state.loopStart != null || state.loopEnd != null) {
      state = state.copyWith(loopStart: null, loopEnd: null);
    }
  }

  /// Re-reads embedded ReplayGain tags for the current track when enabled.
  Future<void> refreshReplayGain() async {
    final mode = ref.read(playbackEnhancementsProvider).replayGainMode;
    final track = state.track;
    if (mode == ReplayGainMode.off || track == null) {
      _replayGainMultiplier = 1.0;
      await _pushEffectiveVolume(crossfadeFactor: 1.0);
      return;
    }
    final info = await readReplayGainFromFile(track.filePath);
    if (!ref.mounted) {
      return;
    }
    _replayGainMultiplier = info.computeVolume(mode);
    await _pushEffectiveVolume(crossfadeFactor: 1.0);
  }

  /// Updates the sleep-timer fade multiplier composed with ReplayGain.
  Future<void> applyEffectiveGain(double sleepFade) async {
    _sleepFadeMultiplier = sleepFade.clamp(0.05, 1.0);
    await _pushEffectiveVolume(crossfadeFactor: 1.0);
  }

  Future<void> _pushEffectiveVolume({required double crossfadeFactor}) async {
    final effective =
        (_replayGainMultiplier * _sleepFadeMultiplier * crossfadeFactor)
            .clamp(0.0, 1.0);
    await ref.read(audioEngineProvider).setVolume(effective);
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

    state = state.copyWith(hasStartedPlaybackInSession: true);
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
    _flushActiveStatEvent(completed: false, allowSkip: true);
    _playGeneration++;
    _isResolvingOnlineTrack = false;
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
    _lastWidgetSignature = null;
    unawaited(
      ref.read(platformActionsBridgeProvider).updateNowPlayingWidget(
            title: null,
            artist: null,
            isPlaying: false,
          ),
    );
  }

  /// Removes tracks earlier than [state.currentIndex] from the active queue.
  Future<void> removePlayedFromQueue() async {
    final activeIdx = state.currentIndex;
    if (activeIdx <= 0 || state.queue.isEmpty) {
      return;
    }
    _undoQueueBackup = (List<TrackSummary>.of(state.queue), activeIdx);
    final remaining = state.queue.sublist(activeIdx);
    _lastObservedIndex = 0;
    state = state.copyWith(
      queue: remaining,
      currentIndex: 0,
      track: remaining.first,
    );
    _persistState(saveQueue: true);
    if (_engineHasLoadedQueue) {
      final engine = ref.read(audioEngineProvider);
      for (var i = 0; i < activeIdx; i++) {
        await engine.removeItemAt(0);
      }
    }
  }

  /// Restores the queue from before the most recent remove/prune action.
  Future<void> undoLastQueueEdit() async {
    final backup = _undoQueueBackup;
    if (backup == null) {
      return;
    }
    _undoQueueBackup = null;
    await playQueue(
      backup.$1,
      initialIndex: backup.$2.clamp(0, backup.$1.length - 1),
      initialPosition: state.position,
    );
  }

  /// Flushes the latest playback position on background or task removal.
  void persistPositionNow() {
    if (state.hasTrack) {
      _saveLongAudioPosition(state.track, state.position);
      _flushActiveStatEvent(completed: false, allowSkip: false);
      _persistState(saveQueue: true);
    }
  }

  Duration? _loadLongAudioPosition(TrackSummary track) {
    if (track.duration < _longAudioThreshold) {
      return null;
    }
    final raw = ref.read(localKeyValueStoreProvider).getString(
          StorageKeys.longAudioPositions,
        );
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<Object?, Object?>) return null;
      final savedMs = decoded[track.id];
      if (savedMs is! int || savedMs < 5000) return null;
      final maxMs = (track.duration.inMilliseconds * 0.97).round();
      if (savedMs >= maxMs) return null;
      return Duration(milliseconds: savedMs);
    } on FormatException {
      return null;
    }
  }

  void _saveLongAudioPosition(TrackSummary? track, Duration position) {
    if (track == null || track.duration < _longAudioThreshold) {
      return;
    }
    final store = ref.read(localKeyValueStoreProvider);
    Map<String, int> map = <String, int>{};
    final raw = store.getString(StorageKeys.longAudioPositions);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<Object?, Object?>) {
          for (final entry in decoded.entries) {
            if (entry.key is String && entry.value is int) {
              map[entry.key! as String] = entry.value! as int;
            }
          }
        }
      } on FormatException {
        map = <String, int>{};
      }
    }
    final maxMs = (track.duration.inMilliseconds * 0.97).round();
    if (position.inMilliseconds < 5000 || position.inMilliseconds >= maxMs) {
      map.remove(track.id);
    } else {
      map.remove(track.id);
      map[track.id] = position.inMilliseconds;
      while (map.length > _maxLongAudioEntries) {
        map.remove(map.keys.first);
      }
    }
    unawaited(
      store.setString(StorageKeys.longAudioPositions, jsonEncode(map)),
    );
  }

  void _onEngineEvent(AudioEngineEvent event) {
    if (!ref.mounted) {
      return;
    }
    if (_isResolvingOnlineTrack) {
      return;
    }
    if (event.status == PlaybackStatus.idle) {
      if (!_engineHasLoadedQueue || !_engineWasActive) {
        return;
      }
      if (state.hasTrack) {
        _playGeneration++;
        _isResolvingOnlineTrack = false;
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
    // When playing a single lazily resolved online track inside a multi-track
    // queue, the engine only holds 1 item (queueIndex == 0). Never let that
    // snap state.currentIndex or state.track back to queue[0].
    final idx = _engineHasLoadedQueue
        ? (event.queueIndex >= 0 && event.queueIndex < queue.length
            ? event.queueIndex
            : state.currentIndex)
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
    final previousError = state.errorMessage;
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
      hasStartedPlaybackInSession: state.hasStartedPlaybackInSession ||
          event.status == PlaybackStatus.playing,
      loopStart: indexChanged ? null : state.loopStart,
      loopEnd: indexChanged ? null : state.loopEnd,
      errorMessage: event.errorMessage,
    );

    if (event.status == PlaybackStatus.error &&
        event.errorMessage != null &&
        event.errorMessage!.isNotEmpty &&
        event.errorMessage != previousError) {
      // Automatically retry once using the ranked fallback progressive stream
      // before surfacing a playback error to the user.
      if (!_engineHasLoadedQueue &&
          activeTrack != null &&
          _activeFallbackStreamUrl != null &&
          _retriedFallbackTrackId != activeTrack.id) {
        final fallbackUri = Uri.tryParse(_activeFallbackStreamUrl!);
        if (fallbackUri != null) {
          _retriedFallbackTrackId = activeTrack.id;
          _activeFallbackStreamUrl = null;
          _activeEngineUriLabel = _safeUriLabel(fallbackUri);
          unawaited(
            ref.read(audioEngineProvider).loadQueue(
              <PlayableMediaItem>[
                PlayableMediaItem(
                  track: activeTrack,
                  uri: fallbackUri,
                  headers: _activeStreamHeaders.isNotEmpty
                      ? _activeStreamHeaders
                      : null,
                ),
              ],
              initialIndex: 0,
              initialPosition: Duration.zero,
              autoPlay: true,
            ),
          );
          return;
        }
      }
      if (!_engineHasLoadedQueue && activeTrack != null) {
        final onlineCtrl = ref.read(onlineControllerProvider.notifier);
        final watchUrl = activeTrack.streamUri;
        if (watchUrl != null && watchUrl.isNotEmpty) {
          onlineCtrl.evictStreamCache(watchUrl);
        }
        final failedUrl = _activePrimaryStreamUrl;
        final uriLabel = _activeEngineUriLabel ?? 'unknown';
        if (failedUrl != null && failedUrl.isNotEmpty) {
          _activePrimaryStreamUrl = null;
          unawaited(
            onlineCtrl.probeStreamStatus(failedUrl).then((summary) {
              if (summary != null && summary.isNotEmpty) {
                VynlLocalLog.record(
                  'online',
                  'Stream probe uri=$uriLabel: $summary',
                );
              }
            }),
          );
        }
      }
      VynlLocalLog.record('playback', event.errorMessage!);
    }

    if (indexChanged && activeTrack != null) {
      unawaited(refreshReplayGain());
    }

    // Enforce A–B loop jump seamlessly while playing.
    if (event.status == PlaybackStatus.playing &&
        state.hasAbLoop &&
        !_seekingAbLoop &&
        event.position >= state.loopEnd!) {
      _seekingAbLoop = true;
      unawaited(
        seekTo(state.loopStart!).whenComplete(() => _seekingAbLoop = false),
      );
    }

    // Optional crossfade volume taper near track transition boundary.
    final fadeSeconds = ref.read(playbackEnhancementsProvider).crossfadeSeconds;
    if (indexChanged && previousStatus == PlaybackStatus.playing) {
      _crossfadeInActive = fadeSeconds > 0;
    }
    if (fadeSeconds > 0 &&
        event.status == PlaybackStatus.playing &&
        activeTrack != null &&
        activeTrack.duration > Duration(seconds: fadeSeconds * 2)) {
      final remainingMs =
          (activeTrack.duration - event.position).inMilliseconds;
      final fadeMs = fadeSeconds * 1000;
      if (state.hasNext && remainingMs >= 0 && remainingMs < fadeMs) {
        _crossfadeInActive = false;
        final factor = (remainingMs / fadeMs).clamp(0.08, 1.0);
        unawaited(_pushEffectiveVolume(crossfadeFactor: factor));
      } else if (_crossfadeInActive && event.position.inMilliseconds < fadeMs) {
        final factor = (event.position.inMilliseconds / fadeMs).clamp(0.2, 1.0);
        unawaited(_pushEffectiveVolume(crossfadeFactor: factor));
      } else {
        _crossfadeInActive = false;
        unawaited(_pushEffectiveVolume(crossfadeFactor: 1.0));
      }
    } else if (_crossfadeInActive) {
      _crossfadeInActive = false;
      unawaited(_pushEffectiveVolume(crossfadeFactor: 1.0));
    }

    // Lazily pre-resolve at most ONE upcoming online track near track end.
    if (event.status == PlaybackStatus.playing &&
        activeTrack != null &&
        activeTrack.duration.inSeconds > 30 &&
        state.currentIndex + 1 < state.queue.length) {
      final remainingSec = (activeTrack.duration - event.position).inSeconds;
      final ratio =
          event.position.inMilliseconds / activeTrack.duration.inMilliseconds;
      if (ratio >= 0.8 || remainingSec <= 25) {
        final next = state.queue[state.currentIndex + 1];
        ref
            .read(onlineControllerProvider.notifier)
            .prefetchNextIfNeeded(next.streamUri);
      }
    }

    // Handle repeat-one, queue advance, and language-aware auto-play next.
    if (event.status == PlaybackStatus.completed &&
        previousStatus != PlaybackStatus.completed) {
      if (!_engineHasLoadedQueue &&
          state.repeatMode == PlaybackRepeatMode.one &&
          activeTrack != null) {
        unawaited(
          playQueue(
            state.queue,
            initialIndex: state.currentIndex >= 0 ? state.currentIndex : 0,
          ),
        );
      } else if (!_engineHasLoadedQueue && state.hasNext) {
        final nextIdx = PlaybackQueueMath.resolveNextIndex(
          queueLength: state.queue.length,
          currentIndex: state.currentIndex,
          repeatMode: state.repeatMode,
        );
        if (nextIdx != null) {
          unawaited(playQueue(state.queue, initialIndex: nextIdx));
        }
      } else if (state.repeatMode == PlaybackRepeatMode.off &&
          !state.hasNext &&
          activeTrack != null) {
        final picked = ref
            .read(onlineControllerProvider.notifier)
            .pickAutoPlayNext(activeTrack);
        if (picked != null) {
          final nextTrack = picked.toTrackSummary(
            localFilePath: ref
                .read(onlineControllerProvider.notifier)
                .localFilePathForUrl(picked.url),
          );
          final extended = <TrackSummary>[...state.queue, nextTrack];
          unawaited(playQueue(extended, initialIndex: extended.length - 1));
        }
      }
    }

    // Stop cleanly at end-of-track when Sleep Timer end-of-track mode is armed.
    if ((indexChanged && previousStatus == PlaybackStatus.playing) ||
        (event.status == PlaybackStatus.completed &&
            previousStatus != PlaybackStatus.completed)) {
      unawaited(ref.read(sleepTimerProvider.notifier).onTrackBoundaryReached());
    }

    // Push lightweight widget snapshot only when metadata or play state changes.
    final widgetSig = '${activeTrack?.id}|${activeTrack?.title}|'
        '${activeTrack?.artist}|${activeTrack?.artworkPath}|'
        '${event.status == PlaybackStatus.playing}';
    if (widgetSig != _lastWidgetSignature) {
      _lastWidgetSignature = widgetSig;
      unawaited(
        ref.read(platformActionsBridgeProvider).updateNowPlayingWidget(
              title: activeTrack?.title,
              artist: activeTrack?.artist,
              artworkPath: activeTrack?.artworkPath,
              isPlaying: event.status == PlaybackStatus.playing,
            ),
      );
    }

    if (event.status == PlaybackStatus.playing &&
        activeTrack != null &&
        activeTrack.id != _lastRecordedHistoryTrackId) {
      _lastRecordedHistoryTrackId = activeTrack.id;
      final isPrivate = ref.read(statsControllerProvider).privateSessionEnabled;
      if (!isPrivate) {
        unawaited(
          ref
              .read(playlistsControllerProvider.notifier)
              .recordPlayedTrack(activeTrack.id),
        );
      }
    }

    _updateStatTracker(
      previousStatus: previousStatus,
      nextStatus: event.status,
      activeTrack: activeTrack,
      indexChanged: indexChanged,
    );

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
      await ref.read(localAudioScannerProvider).requestNotificationPermission();
    } on Object {
      // Optional permission request must never block audio playback.
    }
  }

  void _updateStatTracker({
    required PlaybackStatus previousStatus,
    required PlaybackStatus nextStatus,
    required TrackSummary? activeTrack,
    required bool indexChanged,
  }) {
    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final tracked = _activeStatTrack;

    if (previousStatus == PlaybackStatus.playing && _activeStatTickAt != null) {
      final delta = now.difference(_activeStatTickAt!).inMilliseconds;
      if (delta > 0 && delta < 30000) {
        _activeStatListenedMs += delta;
      }
      _activeStatTickAt = null;
    }

    final trackChanged = tracked != null &&
        (activeTrack == null || tracked.id != activeTrack.id);
    if (trackChanged || (indexChanged && tracked != null)) {
      _flushActiveStatEvent(completed: false, allowSkip: true);
    } else if (nextStatus == PlaybackStatus.completed && tracked != null) {
      _flushActiveStatEvent(completed: true, allowSkip: false);
    } else if (nextStatus == PlaybackStatus.paused &&
        tracked != null &&
        previousStatus == PlaybackStatus.playing) {
      _activeStatTickAt = null;
      return;
    }

    if (nextStatus == PlaybackStatus.playing && activeTrack != null) {
      if (_activeStatTrack == null || _activeStatTrack!.id != activeTrack.id) {
        const sessionGapMs = 30 * 60 * 1000;
        if (_activeStatSessionId.isEmpty ||
            nowMs - _lastStatEndedAtMs > sessionGapMs) {
          _activeStatSessionId = 'session_$nowMs';
        }
        _activeStatTrack = activeTrack;
        _activeStatStartedAtMs = nowMs;
        _activeStatListenedMs = 0;
      }
      _activeStatTickAt = now;
    } else {
      _activeStatTickAt = null;
    }
  }

  void _flushActiveStatEvent({
    required bool completed,
    required bool allowSkip,
  }) {
    final tracked = _activeStatTrack;
    if (tracked == null) {
      return;
    }
    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    if (_activeStatTickAt != null) {
      final delta = now.difference(_activeStatTickAt!).inMilliseconds;
      if (delta > 0 && delta < 30000) {
        _activeStatListenedMs += delta;
      }
    }
    final listenedMs = _activeStatListenedMs;
    final startedAtMs = _activeStatStartedAtMs;
    final sessionId = _activeStatSessionId;

    _activeStatTrack = null;
    _activeStatStartedAtMs = 0;
    _activeStatListenedMs = 0;
    _activeStatTickAt = null;
    _lastStatEndedAtMs = nowMs;

    if (listenedMs < 1000 || !ref.mounted) {
      return;
    }
    final durationMs = tracked.duration.inMilliseconds;
    final wasSkipped = allowSkip &&
        !completed &&
        (durationMs > 0 ? listenedMs < durationMs * 0.5 : listenedMs < 30000);
    final genre = ref
        .read(libraryControllerProvider)
        .tracks
        .where((t) => t.sourceKey == tracked.id)
        .firstOrNull
        ?.genre;

    unawaited(
      ref.read(statsControllerProvider.notifier).recordEvent(
            ListeningEvent(
              sessionId: sessionId,
              trackSourceKey: tracked.id,
              title: tracked.title,
              artist: tracked.artist,
              album: tracked.album,
              genre: genre,
              sourceLabel: tracked.sourceLabel,
              listenedMs: listenedMs,
              trackDurationMs: durationMs,
              wasSkipped: wasSkipped,
              completed: completed,
              startedAtMs: startedAtMs,
              endedAtMs: nowMs,
            ),
          ),
    );
  }

  void _persistState({bool saveQueue = false}) {
    unawaited(
      ref
          .read(playbackPersistenceRepositoryProvider)
          .save(state, saveQueue: saveQueue),
    );
  }
}
