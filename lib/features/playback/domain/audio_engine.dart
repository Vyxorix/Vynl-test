import 'package:flutter/foundation.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Source-agnostic playable item passed to an [AudioEngine].
@immutable
class PlayableMediaItem {
  const PlayableMediaItem({
    required this.track,
    required this.uri,
    this.headers,
  });

  final TrackSummary track;
  final Uri uri;
  final Map<String, String>? headers;
}

/// Authoritative state event emitted by an [AudioEngine].
@immutable
class AudioEngineEvent {
  const AudioEngineEvent({
    required this.status,
    required this.queueIndex,
    required this.position,
    required this.bufferedPosition,
    required this.duration,
    required this.speed,
    required this.repeatMode,
    required this.isShuffleEnabled,
    this.errorMessage,
  });

  final PlaybackStatus status;
  final int queueIndex;
  final Duration position;
  final Duration bufferedPosition;
  final Duration? duration;
  final double speed;
  final PlaybackRepeatMode repeatMode;
  final bool isShuffleEnabled;
  final String? errorMessage;
}

/// Engine-agnostic audio playback contract isolating third-party plugins.
abstract interface class AudioEngine {
  Stream<AudioEngineEvent> get events;

  /// Emits the active platform audio session ID (e.g. Android) when available.
  Stream<int?> get audioSessionIdStream;

  /// Registers a callback flushed right before playback stops on task removal.
  void setOnBeforeTaskRemoved(VoidCallback? callback);

  Future<void> initialize();

  Future<void> loadQueue(
    List<PlayableMediaItem> items, {
    required int initialIndex,
    Duration initialPosition = Duration.zero,
    bool autoPlay = true,
  });

  Future<void> insertItems(int index, List<PlayableMediaItem> items);

  Future<void> removeItemAt(int index);

  Future<void> moveItem(int currentIndex, int newIndex);

  Future<void> play();

  Future<void> pause();

  Future<void> stop();

  Future<void> seek(Duration position);

  Future<void> skipToNext();

  Future<void> skipToPrevious();

  Future<void> skipToIndex(
    int index, {
    Duration initialPosition = Duration.zero,
    bool autoPlay = true,
  });

  Future<void> setSpeed(double speed);

  Future<void> setVolume(double volume);

  Future<void> setSkipSilenceEnabled(bool enabled);

  Future<void> setRepeatMode(PlaybackRepeatMode mode);

  Future<void> setShuffleEnabled(bool enabled);

  Future<void> dispose();
}
