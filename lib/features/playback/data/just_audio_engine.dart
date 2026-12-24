import 'package:audio_service/audio_service.dart';
import 'package:vynl/features/playback/data/vynl_audio_handler.dart';
import 'package:vynl/features/playback/domain/audio_engine.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Production [AudioEngine] backed by `audio_service` + `just_audio`.
final class JustAudioEngine implements AudioEngine {
  JustAudioEngine._(this._handler);

  final VynlAudioHandler _handler;

  static Future<JustAudioEngine> create() async {
    final handler = await AudioService.init<VynlAudioHandler>(
      builder: VynlAudioHandler.new,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.vyxorix.vynl.channel.audio',
        androidNotificationChannelName: 'Playback',
        androidNotificationChannelDescription: 'Media playback controls',
        androidNotificationIcon: 'drawable/ic_stat_vynl',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
        androidNotificationClickOpensActivity: true,
      ),
    );
    await handler.initialize();
    return JustAudioEngine._(handler);
  }

  @override
  Stream<AudioEngineEvent> get events => _handler.engineEvents;

  @override
  Future<void> initialize() => _handler.initialize();

  @override
  Future<void> loadQueue(
    List<PlayableMediaItem> items, {
    required int initialIndex,
    Duration initialPosition = Duration.zero,
    bool autoPlay = true,
  }) {
    return _handler.loadQueue(
      items,
      initialIndex: initialIndex,
      initialPosition: initialPosition,
      autoPlay: autoPlay,
    );
  }

  @override
  Future<void> play() => _handler.play();

  @override
  Future<void> pause() => _handler.pause();

  @override
  Future<void> stop() => _handler.stop();

  @override
  Future<void> seek(Duration position) => _handler.seek(position);

  @override
  Future<void> skipToNext() => _handler.skipToNext();

  @override
  Future<void> skipToPrevious() => _handler.skipToPrevious();

  @override
  Future<void> skipToIndex(
    int index, {
    Duration initialPosition = Duration.zero,
    bool autoPlay = true,
  }) {
    return _handler.skipToIndex(
      index,
      initialPosition: initialPosition,
      autoPlay: autoPlay,
    );
  }

  @override
  Future<void> setSpeed(double speed) => _handler.setSpeed(speed);

  @override
  Future<void> setRepeatMode(PlaybackRepeatMode mode) {
    return _handler.setDomainRepeatMode(mode);
  }

  @override
  Future<void> setShuffleEnabled(bool enabled) {
    return _handler.setDomainShuffleEnabled(enabled);
  }

  @override
  Future<void> dispose() => _handler.dispose();
}
