import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:vynl/features/playback/data/vynl_audio_handler.dart';
import 'package:vynl/features/playback/domain/audio_engine.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Lazy [AudioEngine] backed by `audio_service` + `just_audio`.
///
/// Initializing `AudioService` lazily after the first frame keeps cold app
/// launch instantaneous while still guaranteeing a single shared handler.
final class JustAudioEngine implements AudioEngine {
  JustAudioEngine();

  final StreamController<AudioEngineEvent> _eventsController =
      StreamController<AudioEngineEvent>.broadcast();
  final StreamController<int?> _sessionIdController =
      StreamController<int?>.broadcast();

  VynlAudioHandler? _handler;
  StreamSubscription<AudioEngineEvent>? _handlerSub;
  StreamSubscription<int?>? _sessionIdSub;
  Future<VynlAudioHandler>? _initFuture;
  VoidCallback? _onBeforeTaskRemoved;

  @override
  Stream<AudioEngineEvent> get events => _eventsController.stream;

  @override
  Stream<int?> get audioSessionIdStream => _sessionIdController.stream;

  @override
  void setOnBeforeTaskRemoved(VoidCallback? callback) {
    _onBeforeTaskRemoved = callback;
    _handler?.onBeforeTaskRemoved = callback;
  }

  Future<VynlAudioHandler> _ensureHandler() {
    final existing = _handler;
    if (existing != null) {
      return Future<VynlAudioHandler>.value(existing);
    }
    return _initFuture ??= _createHandler();
  }

  Future<VynlAudioHandler> _createHandler() async {
    final handler = await AudioService.init<VynlAudioHandler>(
      builder: VynlAudioHandler.new,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.vyxorix.vynl.channel.audio',
        androidNotificationChannelName: 'Playback',
        androidNotificationChannelDescription: 'Media playback controls',
        androidNotificationIcon: 'drawable/ic_stat_vynl',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    );
    handler.onBeforeTaskRemoved = _onBeforeTaskRemoved;
    await handler.initialize();
    _handler = handler;
    _handlerSub = handler.engineEvents.listen((event) {
      if (!_eventsController.isClosed) {
        _eventsController.add(event);
      }
    });
    _sessionIdSub = handler.audioSessionIdStream.listen((sessionId) {
      if (!_sessionIdController.isClosed) {
        _sessionIdController.add(sessionId);
      }
    });
    final existingSessionId = handler.currentAudioSessionId;
    if (existingSessionId != null && !_sessionIdController.isClosed) {
      _sessionIdController.add(existingSessionId);
    }
    return handler;
  }

  @override
  Future<void> initialize() async {
    await _ensureHandler();
  }

  @override
  Future<void> loadQueue(
    List<PlayableMediaItem> items, {
    required int initialIndex,
    Duration initialPosition = Duration.zero,
    bool autoPlay = true,
  }) async {
    final handler = await _ensureHandler();
    await handler.loadQueue(
      items,
      initialIndex: initialIndex,
      initialPosition: initialPosition,
      autoPlay: autoPlay,
    );
  }

  @override
  Future<void> insertItems(int index, List<PlayableMediaItem> items) async {
    final handler = await _ensureHandler();
    await handler.insertItems(index, items);
  }

  @override
  Future<void> removeItemAt(int index) async {
    final handler = await _ensureHandler();
    await handler.removeItemAt(index);
  }

  @override
  Future<void> moveItem(int currentIndex, int newIndex) async {
    final handler = await _ensureHandler();
    await handler.moveItem(currentIndex, newIndex);
  }

  @override
  Future<void> play() async {
    final handler = await _ensureHandler();
    await handler.play();
  }

  @override
  Future<void> pause() async {
    final handler = _handler;
    if (handler != null) {
      await handler.pause();
    }
  }

  @override
  Future<void> stop() async {
    final handler = _handler;
    if (handler != null) {
      await handler.stop();
    }
  }

  @override
  Future<void> seek(Duration position) async {
    final handler = await _ensureHandler();
    await handler.seek(position);
  }

  @override
  Future<void> skipToNext() async {
    final handler = await _ensureHandler();
    await handler.skipToNext();
  }

  @override
  Future<void> skipToPrevious() async {
    final handler = await _ensureHandler();
    await handler.skipToPrevious();
  }

  @override
  Future<void> skipToIndex(
    int index, {
    Duration initialPosition = Duration.zero,
    bool autoPlay = true,
  }) async {
    final handler = await _ensureHandler();
    await handler.skipToIndex(
      index,
      initialPosition: initialPosition,
      autoPlay: autoPlay,
    );
  }

  @override
  Future<void> setSpeed(double speed) async {
    final handler = await _ensureHandler();
    await handler.setSpeed(speed);
  }

  @override
  Future<void> setVolume(double volume) async {
    final handler = _handler;
    if (handler != null) {
      await handler.setVolume(volume);
    }
  }

  @override
  Future<void> setSkipSilenceEnabled(bool enabled) async {
    final handler = _handler;
    if (handler != null) {
      await handler.setSkipSilenceEnabled(enabled);
    }
  }

  @override
  Future<void> setRepeatMode(PlaybackRepeatMode mode) async {
    final handler = await _ensureHandler();
    await handler.setDomainRepeatMode(mode);
  }

  @override
  Future<void> setShuffleEnabled(bool enabled) async {
    final handler = await _ensureHandler();
    await handler.setDomainShuffleEnabled(enabled);
  }

  @override
  Future<void> dispose() async {
    await _handlerSub?.cancel();
    _handlerSub = null;
    await _sessionIdSub?.cancel();
    _sessionIdSub = null;
    await _eventsController.close();
    await _sessionIdController.close();
    final handler = _handler;
    _handler = null;
    if (handler != null) {
      await handler.dispose();
    }
  }
}
