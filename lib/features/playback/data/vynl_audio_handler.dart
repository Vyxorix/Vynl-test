import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:vynl/core/diagnostics/local_log.dart';
import 'package:vynl/features/playback/domain/audio_engine.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/domain/playback_queue.dart';

/// [BaseAudioHandler] bridging `just_audio`, `audio_session`, and Android
/// `MediaSession` notifications/lock-screen/Bluetooth media controls.
final class VynlAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  VynlAudioHandler()
      : _player = AudioPlayer(
          handleInterruptions: false,
          // Keep userAgent null so just_audio's _mergedHeaders does not
          // overwrite per-source User-Agent headers (e.g. VISIONOS streams).
          useProxyForRequestHeaders: false,
        );

  static const String _defaultUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:153.0) '
      'Gecko/20100101 Firefox/153.0';

  final AudioPlayer _player;
  final StreamController<AudioEngineEvent> _eventsController =
      StreamController<AudioEngineEvent>.broadcast();
  final StreamController<int?> _sessionIdController =
      StreamController<int?>.broadcast();

  final List<StreamSubscription<Object?>> _subscriptions =
      <StreamSubscription<Object?>>[];

  List<PlayableMediaItem> _items = <PlayableMediaItem>[];
  PlaybackRepeatMode _repeatMode = PlaybackRepeatMode.off;
  bool _isShuffleEnabled = false;
  bool _initialized = false;
  bool _isDisposed = false;
  bool _isLoadingQueue = false;
  bool _isDucked = false;
  double _userVolume = 1.0;
  bool _skipSilenceEnabled = false;
  bool _resumeAfterInterruption = false;
  String? _errorMessage;
  String? _lastExceptionSignature;
  DateTime? _lastExceptionAt;
  int _activeIndex = -1;
  Duration _lastKnownPosition = Duration.zero;
  Duration _lastBufferedPosition = Duration.zero;
  Duration? _lastKnownDuration;
  double _speed = 1.0;

  AudioSession? _session;
  VoidCallback? onBeforeTaskRemoved;

  Stream<AudioEngineEvent> get engineEvents => _eventsController.stream;

  Stream<int?> get audioSessionIdStream => _sessionIdController.stream;

  int? get currentAudioSessionId => _player.androidAudioSessionId;

  Future<void> initialize() async {
    if (_initialized || _isDisposed) {
      return;
    }
    _initialized = true;

    final session = await AudioSession.instance;
    _session = session;
    await session.configure(const AudioSessionConfiguration.music());

    _subscriptions.add(
      session.becomingNoisyEventStream.listen((_) {
        _resumeAfterInterruption = false;
        unawaited(pause());
      }),
    );

    _subscriptions.add(
      session.interruptionEventStream.listen(_handleAudioInterruption),
    );

    _subscriptions.add(
      _player.playbackEventStream.listen((_) {
        _syncFromPlayer(publishNotification: true);
      }),
    );

    _subscriptions.add(
      _player.playerStateStream.listen((_) {
        _syncFromPlayer(publishNotification: true);
      }),
    );

    _subscriptions.add(
      _player.currentIndexStream.listen((index) {
        if (!_isLoadingQueue &&
            index != null &&
            index >= 0 &&
            index < _items.length) {
          _activeIndex = index;
          _updateActiveMediaItem(index);
        }
        _syncFromPlayer(publishNotification: true);
      }),
    );

    _subscriptions.add(
      _player.durationStream.listen((duration) {
        if (duration != null && !duration.isNegative) {
          _lastKnownDuration = duration;
          if (_activeIndex >= 0 && _activeIndex < _items.length) {
            _updateActiveMediaItem(_activeIndex, durationOverride: duration);
          }
          _emitEngineEvent();
        }
      }),
    );

    _subscriptions.add(
      _player.positionStream.listen((position) {
        _lastKnownPosition = position.isNegative ? Duration.zero : position;
        _emitEngineEvent();
      }),
    );

    _subscriptions.add(
      _player.bufferedPositionStream.listen((buffered) {
        _lastBufferedPosition = buffered.isNegative ? Duration.zero : buffered;
        _emitEngineEvent();
      }),
    );

    _subscriptions.add(
      _player.speedStream.listen((speed) {
        _speed = PlaybackQueueMath.sanitizeSpeed(speed);
        _syncFromPlayer(publishNotification: true);
      }),
    );

    _subscriptions.add(
      _player.errorStream.listen((error) {
        _recordError(_friendlyPlaybackError(error));
      }),
    );

    _subscriptions.add(
      _player.androidAudioSessionIdStream.listen((sessionId) {
        if (!_sessionIdController.isClosed) {
          _sessionIdController.add(sessionId);
        }
      }),
    );
  }

  Future<void> loadQueue(
    List<PlayableMediaItem> items, {
    required int initialIndex,
    Duration initialPosition = Duration.zero,
    bool autoPlay = true,
  }) async {
    await initialize();
    if (_isDisposed || items.isEmpty) {
      return;
    }

    final safeIndex = initialIndex.clamp(0, items.length - 1);
    _isLoadingQueue = true;
    _items = List<PlayableMediaItem>.of(items);
    _activeIndex = safeIndex;
    _errorMessage = null;
    _lastKnownPosition =
        initialPosition.isNegative ? Duration.zero : initialPosition;
    _lastBufferedPosition = Duration.zero;
    _lastKnownDuration = _items[safeIndex].track.duration;

    final mediaItems =
        _items.map((item) => _toMediaItem(item.track)).toList(growable: false);
    queue.add(mediaItems);
    mediaItem.add(mediaItems[safeIndex]);
    _emitEngineEvent(overrideStatus: PlaybackStatus.loading);
    _publishPlaybackState(
      overrideProcessingState: AudioProcessingState.loading,
      overridePlaying: false,
    );

    final sources = _items.map(_toAudioSource).toList(growable: false);

    try {
      await _player.pause();
      await _player.setLoopMode(_toLoopMode(_repeatMode));
      await _player.setSpeed(_speed);
      await _player.setSkipSilenceEnabled(_skipSilenceEnabled);
      await _applyEffectiveVolume();
      await _player.setAudioSources(
        sources,
        initialIndex: safeIndex,
        initialPosition: _lastKnownPosition,
        preload: true,
      );
      if (_lastKnownPosition == Duration.zero &&
          _player.position > Duration.zero) {
        await _player.seek(Duration.zero, index: safeIndex);
      }
      if (_isShuffleEnabled) {
        await _player.shuffle();
        await _player.setShuffleModeEnabled(true);
      } else {
        await _player.setShuffleModeEnabled(false);
      }
      _isLoadingQueue = false;
      if (autoPlay) {
        await play();
      } else {
        _syncFromPlayer(publishNotification: true);
      }
    } on PlayerInterruptedException {
      _isLoadingQueue = false;
    } on PlayerException catch (error) {
      _isLoadingQueue = false;
      _recordError(_friendlyPlaybackError(error));
    } on PlatformException catch (error) {
      _isLoadingQueue = false;
      _recordError(
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Unable to open this audio file.',
      );
    } on Object {
      _isLoadingQueue = false;
      _recordError(
        'Unable to play this file. It may have been moved or deleted.',
      );
    }
  }

  Future<void> insertItems(int index, List<PlayableMediaItem> items) async {
    await initialize();
    if (_isDisposed || items.isEmpty) {
      return;
    }
    final safeIndex = index.clamp(0, _items.length);
    final updated = List<PlayableMediaItem>.of(_items)
      ..insertAll(safeIndex, items);
    _items = updated;
    if (_activeIndex >= safeIndex) {
      _activeIndex += items.length;
    }
    queue.add(
      _items.map((item) => _toMediaItem(item.track)).toList(growable: false),
    );
    try {
      await _player.insertAudioSources(
        safeIndex,
        items.map(_toAudioSource).toList(growable: false),
      );
      _syncFromPlayer(publishNotification: true);
    } on Object {
      _recordError('Unable to update the active queue.');
    }
  }

  Future<void> removeItemAt(int index) async {
    if (_isDisposed || index < 0 || index >= _items.length) {
      return;
    }
    if (_items.length == 1) {
      await stop();
      return;
    }
    final removingActive = index == _activeIndex;
    _items = List<PlayableMediaItem>.of(_items)..removeAt(index);
    if (index < _activeIndex) {
      _activeIndex -= 1;
    } else if (removingActive && _activeIndex >= _items.length) {
      _activeIndex = _items.length - 1;
    }
    queue.add(
      _items.map((item) => _toMediaItem(item.track)).toList(growable: false),
    );
    try {
      await _player.removeAudioSourceAt(index);
      _updateActiveMediaItem(_activeIndex);
      _syncFromPlayer(publishNotification: true);
    } on Object {
      _recordError('Unable to remove this track from the queue.');
    }
  }

  Future<void> moveItem(int currentIndex, int newIndex) async {
    if (_isDisposed ||
        currentIndex < 0 ||
        currentIndex >= _items.length ||
        newIndex < 0 ||
        newIndex >= _items.length ||
        currentIndex == newIndex) {
      return;
    }
    final updated = List<PlayableMediaItem>.of(_items);
    final moved = updated.removeAt(currentIndex);
    updated.insert(newIndex, moved);
    _items = updated;

    if (_activeIndex == currentIndex) {
      _activeIndex = newIndex;
    } else if (currentIndex < _activeIndex && newIndex >= _activeIndex) {
      _activeIndex -= 1;
    } else if (currentIndex > _activeIndex && newIndex <= _activeIndex) {
      _activeIndex += 1;
    }

    queue.add(
      _items.map((item) => _toMediaItem(item.track)).toList(growable: false),
    );
    try {
      await _player.moveAudioSource(currentIndex, newIndex);
      _syncFromPlayer(publishNotification: true);
    } on Object {
      _recordError('Unable to reorder the active queue.');
    }
  }

  @override
  Future<void> play() async {
    await initialize();
    if (_isDisposed || _items.isEmpty) {
      return;
    }
    _errorMessage = null;
    try {
      final session = _session;
      if (session != null) {
        final granted = await session.setActive(true);
        if (!granted) {
          return;
        }
      }
      if (_player.processingState == ProcessingState.completed) {
        await _player.seek(
          Duration.zero,
          index: _activeIndex >= 0 ? _activeIndex : 0,
        );
      }
      await _player.play();
      _syncFromPlayer(publishNotification: true);
    } on PlayerInterruptedException {
      // Normal when superseded quickly.
    } on PlayerException catch (error) {
      _recordError(_friendlyPlaybackError(error));
    } on PlatformException catch (error) {
      _recordError(
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Playback failed on this device.',
      );
    } on Object {
      _recordError('Unable to start playback for this file.');
    }
  }

  @override
  Future<void> pause() async {
    if (_isDisposed) {
      return;
    }
    try {
      await _player.pause();
      _syncFromPlayer(publishNotification: true);
    } on Object {
      _syncFromPlayer(publishNotification: true);
    }
  }

  @override
  Future<void> stop() async {
    if (_isDisposed) {
      return;
    }
    _resumeAfterInterruption = false;
    _isLoadingQueue = false;
    _errorMessage = null;
    try {
      await _player.stop();
      final session = _session;
      if (session != null) {
        await session.setActive(false);
      }
    } on Object {
      // Swallow stop errors while clearing state cleanly.
    }
    _lastKnownPosition = Duration.zero;
    _lastBufferedPosition = Duration.zero;
    _items = <PlayableMediaItem>[];
    _activeIndex = -1;
    queue.add(const <MediaItem>[]);
    mediaItem.add(null);
    _publishPlaybackState(
      overrideProcessingState: AudioProcessingState.idle,
      overridePlaying: false,
    );
    _emitEngineEvent(overrideStatus: PlaybackStatus.idle);
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_isDisposed || _items.isEmpty) {
      return;
    }
    final duration = _lastKnownDuration ?? Duration.zero;
    final clamped = PlaybackQueueMath.clampPosition(position, duration);
    try {
      await _player.seek(clamped);
      _lastKnownPosition = clamped;
      _syncFromPlayer(publishNotification: true);
    } on PlayerInterruptedException {
      // Ignore superseded seek.
    } on PlayerException catch (error) {
      _recordError(_friendlyPlaybackError(error));
    } on Object {
      _recordError('Unable to seek within this audio file.');
    }
  }

  @override
  Future<void> skipToNext() async {
    if (_isDisposed || _items.isEmpty) {
      return;
    }
    _errorMessage = null;
    try {
      if (_player.hasNext) {
        await _player.seekToNext();
      } else if (_repeatMode == PlaybackRepeatMode.all && _items.length > 1) {
        await _player.seek(Duration.zero, index: 0);
      } else {
        return;
      }
      _syncFromPlayer(publishNotification: true);
    } on PlayerInterruptedException {
      // Ignore superseded skip.
    } on PlayerException catch (error) {
      _recordError(_friendlyPlaybackError(error));
    } on Object {
      _recordError('Unable to play the next track.');
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (_isDisposed || _items.isEmpty) {
      return;
    }
    _errorMessage = null;
    try {
      if (_lastKnownPosition > PlaybackQueueMath.restartPreviousThreshold) {
        await _player.seek(Duration.zero);
      } else if (_player.hasPrevious) {
        await _player.seekToPrevious();
      } else if (_repeatMode == PlaybackRepeatMode.all && _items.length > 1) {
        await _player.seek(Duration.zero, index: _items.length - 1);
      } else {
        await _player.seek(Duration.zero);
      }
      _syncFromPlayer(publishNotification: true);
    } on PlayerInterruptedException {
      // Ignore superseded skip.
    } on PlayerException catch (error) {
      _recordError(_friendlyPlaybackError(error));
    } on Object {
      _recordError('Unable to play the previous track.');
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    await skipToIndex(index, autoPlay: true);
  }

  Future<void> skipToIndex(
    int index, {
    Duration initialPosition = Duration.zero,
    bool autoPlay = true,
  }) async {
    if (_isDisposed || index < 0 || index >= _items.length) {
      return;
    }
    _errorMessage = null;
    try {
      await _player.seek(initialPosition, index: index);
      _activeIndex = index;
      _updateActiveMediaItem(index);
      if (autoPlay) {
        await play();
      } else {
        _syncFromPlayer(publishNotification: true);
      }
    } on PlayerInterruptedException {
      // Ignore superseded jump.
    } on PlayerException catch (error) {
      _recordError(_friendlyPlaybackError(error));
    } on Object {
      _recordError('Unable to open the selected track.');
    }
  }

  @override
  Future<void> setSpeed(double speed) async {
    if (_isDisposed) {
      return;
    }
    final sanitized = PlaybackQueueMath.sanitizeSpeed(speed);
    _speed = sanitized;
    await _player.setSpeed(sanitized);
    _syncFromPlayer(publishNotification: true);
  }

  Future<void> setVolume(double volume) async {
    _userVolume = volume.clamp(0.0, 1.0);
    if (!_isDisposed) {
      await _applyEffectiveVolume();
    }
  }

  Future<void> setSkipSilenceEnabled(bool enabled) async {
    _skipSilenceEnabled = enabled;
    if (!_isDisposed) {
      try {
        await _player.setSkipSilenceEnabled(enabled);
      } on Object {
        // Ignore on devices/formats that do not support silence skipping.
      }
    }
  }

  Future<void> _applyEffectiveVolume() async {
    final effective = (_userVolume * (_isDucked ? 0.25 : 1.0)).clamp(0.0, 1.0);
    try {
      await _player.setVolume(effective);
    } on Object {
      // Best-effort volume adjustment.
    }
  }

  Future<void> setDomainRepeatMode(PlaybackRepeatMode mode) async {
    _repeatMode = mode;
    if (!_isDisposed) {
      await _player.setLoopMode(_toLoopMode(mode));
      _syncFromPlayer(publishNotification: true);
    }
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    final mapped = switch (repeatMode) {
      AudioServiceRepeatMode.none => PlaybackRepeatMode.off,
      AudioServiceRepeatMode.one => PlaybackRepeatMode.one,
      AudioServiceRepeatMode.all ||
      AudioServiceRepeatMode.group =>
        PlaybackRepeatMode.all,
    };
    await setDomainRepeatMode(mapped);
  }

  Future<void> setDomainShuffleEnabled(bool enabled) async {
    _isShuffleEnabled = enabled;
    if (!_isDisposed) {
      if (enabled && _items.length > 1) {
        await _player.shuffle();
      }
      await _player.setShuffleModeEnabled(enabled);
      _syncFromPlayer(publishNotification: true);
    }
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    await setDomainShuffleEnabled(
      shuffleMode == AudioServiceShuffleMode.all ||
          shuffleMode == AudioServiceShuffleMode.group,
    );
  }

  @override
  Future<void> onNotificationDeleted() async {
    onBeforeTaskRemoved?.call();
    await _haltKeepingPersistedSession();
  }

  @override
  Future<void> onTaskRemoved() async {
    // Closing the app from Recents stops audio and removes the notification
    // while keeping the saved track, queue, and position ready to resume.
    onBeforeTaskRemoved?.call();
    await _haltKeepingPersistedSession();
  }

  Future<void> _haltKeepingPersistedSession() async {
    if (_isDisposed) {
      return;
    }
    _resumeAfterInterruption = false;
    _isLoadingQueue = false;
    try {
      await _player.stop();
      final session = _session;
      if (session != null) {
        await session.setActive(false);
      }
    } on Object {
      // Best-effort shutdown.
    }
    _publishPlaybackState(
      overrideProcessingState: AudioProcessingState.idle,
      overridePlaying: false,
    );
    await super.stop();
  }

  void _handleAudioInterruption(AudioInterruptionEvent event) {
    if (_isDisposed) {
      return;
    }
    if (event.begin) {
      switch (event.type) {
        case AudioInterruptionType.duck:
          _isDucked = true;
          unawaited(_applyEffectiveVolume());
        case AudioInterruptionType.pause:
          _resumeAfterInterruption = _player.playing;
          unawaited(pause());
        case AudioInterruptionType.unknown:
          _resumeAfterInterruption = false;
          unawaited(pause());
      }
    } else {
      switch (event.type) {
        case AudioInterruptionType.duck:
          if (_isDucked) {
            _isDucked = false;
            unawaited(_applyEffectiveVolume());
          }
        case AudioInterruptionType.pause:
          if (_resumeAfterInterruption) {
            _resumeAfterInterruption = false;
            unawaited(play());
          }
        case AudioInterruptionType.unknown:
          _resumeAfterInterruption = false;
      }
    }
  }

  void _recordError(String message) {
    _errorMessage = message;
    _publishPlaybackState(
      overrideProcessingState: AudioProcessingState.error,
      overridePlaying: false,
    );
    _emitEngineEvent(overrideStatus: PlaybackStatus.error);
  }

  void _syncFromPlayer({required bool publishNotification}) {
    if (_isDisposed) {
      return;
    }
    // Never emit a stale idle event while a new queue is being prepared.
    if (_isLoadingQueue && _player.processingState == ProcessingState.idle) {
      return;
    }
    if (publishNotification) {
      _publishPlaybackState();
    }
    _emitEngineEvent();
  }

  void _publishPlaybackState({
    AudioProcessingState? overrideProcessingState,
    bool? overridePlaying,
  }) {
    final processing = overrideProcessingState ??
        switch (_player.processingState) {
          ProcessingState.idle => _errorMessage != null
              ? AudioProcessingState.error
              : AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        };
    final playing = overridePlaying ?? _player.playing;

    playbackState.add(
      PlaybackState(
        controls: <MediaControl>[
          MediaControl.skipToPrevious,
          playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const <MediaAction>{
          MediaAction.seek,
          MediaAction.seekBackward,
          MediaAction.seekForward,
          MediaAction.skipToPrevious,
          MediaAction.skipToNext,
          MediaAction.play,
          MediaAction.pause,
          MediaAction.playPause,
          MediaAction.stop,
          MediaAction.setSpeed,
          MediaAction.setRepeatMode,
          MediaAction.setShuffleMode,
        },
        androidCompactActionIndices: const <int>[0, 1, 2],
        processingState: processing,
        playing: playing,
        updatePosition: _lastKnownPosition,
        bufferedPosition: _lastBufferedPosition,
        speed: _speed,
        queueIndex: _activeIndex >= 0 ? _activeIndex : null,
        repeatMode: switch (_repeatMode) {
          PlaybackRepeatMode.off => AudioServiceRepeatMode.none,
          PlaybackRepeatMode.all => AudioServiceRepeatMode.all,
          PlaybackRepeatMode.one => AudioServiceRepeatMode.one,
        },
        shuffleMode: _isShuffleEnabled
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
        errorMessage: _errorMessage,
      ),
    );
  }

  void _emitEngineEvent({PlaybackStatus? overrideStatus}) {
    if (_eventsController.isClosed) {
      return;
    }
    final status = overrideStatus ?? _resolveDomainStatus();
    if (_isLoadingQueue && status == PlaybackStatus.idle) {
      return;
    }
    _eventsController.add(
      AudioEngineEvent(
        status: status,
        queueIndex: _activeIndex,
        position: _lastKnownPosition,
        bufferedPosition: _lastBufferedPosition,
        duration: _lastKnownDuration,
        speed: _speed,
        repeatMode: _repeatMode,
        isShuffleEnabled: _isShuffleEnabled,
        errorMessage: _errorMessage,
      ),
    );
  }

  PlaybackStatus _resolveDomainStatus() {
    if (_errorMessage != null) {
      return PlaybackStatus.error;
    }
    if (_items.isEmpty) {
      return PlaybackStatus.idle;
    }
    return switch (_player.processingState) {
      ProcessingState.idle =>
        _isLoadingQueue ? PlaybackStatus.loading : PlaybackStatus.idle,
      ProcessingState.loading ||
      ProcessingState.buffering =>
        PlaybackStatus.loading,
      ProcessingState.completed => PlaybackStatus.completed,
      ProcessingState.ready =>
        _player.playing ? PlaybackStatus.playing : PlaybackStatus.paused,
    };
  }

  void _updateActiveMediaItem(int index, {Duration? durationOverride}) {
    if (index < 0 || index >= _items.length) {
      return;
    }
    final track = _items[index].track;
    mediaItem.add(_toMediaItem(track, durationOverride: durationOverride));
  }

  AudioSource _toAudioSource(PlayableMediaItem item) {
    // With userAgent null and useProxyForRequestHeaders: false on Android,
    // just_audio forwards headers directly to ExoPlayer's setUserAgent() and
    // setDefaultRequestProperties() without starting a local HTTP proxy.
    final rawHeaders = item.headers;
    final headers = (rawHeaders != null && rawHeaders.isNotEmpty)
        ? Map<String, String>.of(rawHeaders)
        : <String, String>{};
    final isLoopback =
        item.uri.host == '127.0.0.1' || item.uri.host == 'localhost';
    final isRemote = !isLoopback &&
        (item.uri.scheme == 'http' || item.uri.scheme == 'https');
    if (isRemote &&
        !headers.keys.any((key) => key.toLowerCase() == 'user-agent')) {
      headers['User-Agent'] = _defaultUserAgent;
    }
    return AudioSource.uri(
      item.uri,
      headers: headers.isNotEmpty ? headers : null,
      tag: _toMediaItem(item.track),
    );
  }

  MediaItem _toMediaItem(TrackSummary track, {Duration? durationOverride}) {
    final artPath = track.artworkPath;
    final artUri = (artPath != null && artPath.isNotEmpty)
        ? Uri.file(artPath)
        : (track.artworkUri != null && track.artworkUri!.isNotEmpty
            ? Uri.tryParse(track.artworkUri!)
            : null);

    return MediaItem(
      id: track.id,
      title: track.title,
      artist: track.artist,
      album: track.album,
      duration: durationOverride ?? track.duration,
      artUri: artUri,
    );
  }

  static LoopMode _toLoopMode(PlaybackRepeatMode mode) {
    return switch (mode) {
      PlaybackRepeatMode.off => LoopMode.off,
      PlaybackRepeatMode.all => LoopMode.all,
      PlaybackRepeatMode.one => LoopMode.one,
    };
  }

  String _friendlyPlaybackError(PlayerException error) {
    final msg = error.message?.trim() ?? '';
    final isRemote = _activeIndex >= 0 &&
        _activeIndex < _items.length &&
        (_items[_activeIndex].uri.scheme == 'http' ||
            _items[_activeIndex].uri.scheme == 'https');
    final sig = '${error.code}|$isRemote|$msg';
    final now = DateTime.now();
    final isDuplicate = _lastExceptionSignature == sig &&
        _lastExceptionAt != null &&
        now.difference(_lastExceptionAt!) < const Duration(milliseconds: 500);
    if (!isDuplicate) {
      _lastExceptionSignature = sig;
      _lastExceptionAt = now;
      VynlLocalLog.record(
        'playback',
        'PlayerException(${error.code}) remote=$isRemote: $msg',
      );
    }
    if (isRemote) {
      if (msg.contains('403') || msg.contains('429')) {
        return 'Online stream declined right now. Try again in a moment.';
      }
      if (msg.isNotEmpty && !msg.toLowerCase().contains('source error')) {
        return msg;
      }
      return 'Couldn\'t stream this song right now. Tap retry to try again.';
    }
    if (msg.isNotEmpty && msg.toLowerCase().contains('source error')) {
      return 'This audio file couldn\'t be opened. '
          'It may have been moved, deleted, or use an unsupported format.';
    }
    if (msg.isNotEmpty) {
      return msg;
    }
    return 'Unable to play this audio file.';
  }

  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }
    _isDisposed = true;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _eventsController.close();
    await _sessionIdController.close();
    await _player.dispose();
  }
}
