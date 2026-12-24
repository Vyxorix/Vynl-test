import 'package:flutter/foundation.dart';

/// Playback lifecycle states rendered by the mini-player and full-player.
enum PlaybackStatus {
  idle,
  playing,
  paused,
  completed,
}

/// Queue repeat behavior for playback sessions.
enum PlaybackRepeatMode {
  off,
  all,
  one,
}

/// Immutable metadata describing the currently loaded audio track.
@immutable
class TrackSummary {
  const TrackSummary({
    required this.id,
    required this.title,
    required this.artist,
    required this.duration,
    this.album = '',
    this.artworkUri,
    this.artworkPath,
    this.sourceLabel = 'Local',
  });

  final String id;
  final String title;
  final String artist;
  final Duration duration;
  final String album;
  final String? artworkUri;
  final String? artworkPath;
  final String sourceLabel;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'title': title,
      'artist': artist,
      'durationMs': duration.inMilliseconds,
      'album': album,
      'artworkUri': artworkUri,
      'artworkPath': artworkPath,
      'sourceLabel': sourceLabel,
    };
  }

  static TrackSummary? fromJson(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }
    final id = raw['id'];
    final title = raw['title'];
    final artist = raw['artist'];
    final durationMs = raw['durationMs'];
    if (id is! String ||
        id.isEmpty ||
        title is! String ||
        title.isEmpty ||
        artist is! String ||
        durationMs is! int ||
        durationMs < 0) {
      return null;
    }

    final album = raw['album'];
    final artworkUri = raw['artworkUri'];
    final artworkPath = raw['artworkPath'];
    final sourceLabel = raw['sourceLabel'];

    return TrackSummary(
      id: id,
      title: title,
      artist: artist,
      duration: Duration(milliseconds: durationMs),
      album: album is String ? album : '',
      artworkUri:
          artworkUri is String && artworkUri.isNotEmpty ? artworkUri : null,
      artworkPath:
          artworkPath is String && artworkPath.isNotEmpty ? artworkPath : null,
      sourceLabel: sourceLabel is String && sourceLabel.isNotEmpty
          ? sourceLabel
          : 'Local',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is TrackSummary &&
        other.id == id &&
        other.title == title &&
        other.artist == artist &&
        other.duration == duration &&
        other.album == album &&
        other.artworkUri == artworkUri &&
        other.artworkPath == artworkPath &&
        other.sourceLabel == sourceLabel;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      title,
      artist,
      duration,
      album,
      artworkUri,
      artworkPath,
      sourceLabel,
    );
  }
}

/// Complete immutable snapshot of the active or restored playback session.
@immutable
class PlaybackSessionState {
  const PlaybackSessionState({
    this.status = PlaybackStatus.idle,
    this.track,
    this.position = Duration.zero,
    this.repeatMode = PlaybackRepeatMode.off,
    this.isShuffleEnabled = false,
  });

  const PlaybackSessionState.idle({
    PlaybackRepeatMode repeatMode = PlaybackRepeatMode.off,
    bool isShuffleEnabled = false,
  }) : this(
          status: PlaybackStatus.idle,
          track: null,
          position: Duration.zero,
          repeatMode: repeatMode,
          isShuffleEnabled: isShuffleEnabled,
        );

  final PlaybackStatus status;
  final TrackSummary? track;
  final Duration position;
  final PlaybackRepeatMode repeatMode;
  final bool isShuffleEnabled;

  static const Object _unset = Object();

  bool get hasTrack => track != null && status != PlaybackStatus.idle;
  bool get shouldShowMiniPlayer => hasTrack;
  bool get isIdle => status == PlaybackStatus.idle || track == null;
  bool get isPlaying => status == PlaybackStatus.playing && track != null;
  bool get isPaused => status == PlaybackStatus.paused && track != null;
  bool get isCompleted => status == PlaybackStatus.completed && track != null;

  double get progressFraction {
    final currentTrack = track;
    if (currentTrack == null) {
      return 0;
    }
    final totalMs = currentTrack.duration.inMilliseconds;
    if (totalMs <= 0) {
      return isCompleted ? 1 : 0;
    }
    if (isCompleted) {
      return 1;
    }
    return (position.inMilliseconds / totalMs).clamp(0.0, 1.0);
  }

  String get statusLabel {
    return switch (status) {
      PlaybackStatus.idle => 'Idle',
      PlaybackStatus.playing => 'Playing',
      PlaybackStatus.paused => 'Paused',
      PlaybackStatus.completed => 'Completed',
    };
  }

  PlaybackSessionState copyWith({
    PlaybackStatus? status,
    Object? track = _unset,
    Duration? position,
    PlaybackRepeatMode? repeatMode,
    bool? isShuffleEnabled,
  }) {
    final resolvedTrack =
        identical(track, _unset) ? this.track : track as TrackSummary?;

    return PlaybackSessionState(
      status: status ?? this.status,
      track: resolvedTrack,
      position: position ?? this.position,
      repeatMode: repeatMode ?? this.repeatMode,
      isShuffleEnabled: isShuffleEnabled ?? this.isShuffleEnabled,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is PlaybackSessionState &&
        other.status == status &&
        other.track == track &&
        other.position == position &&
        other.repeatMode == repeatMode &&
        other.isShuffleEnabled == isShuffleEnabled;
  }

  @override
  int get hashCode {
    return Object.hash(
      status,
      track,
      position,
      repeatMode,
      isShuffleEnabled,
    );
  }
}

/// Formats playback durations cleanly with tabular-ready `mm:ss` or `h:mm:ss`.
String formatPlaybackDuration(Duration duration) {
  final clamped = duration.isNegative ? Duration.zero : duration;
  final hours = clamped.inHours;
  final minutes = clamped.inMinutes.remainder(60);
  final seconds = clamped.inSeconds.remainder(60);
  final twoDigitSeconds = seconds.toString().padLeft(2, '0');

  if (hours > 0) {
    final twoDigitMinutes = minutes.toString().padLeft(2, '0');
    return '$hours:$twoDigitMinutes:$twoDigitSeconds';
  }
  return '$minutes:$twoDigitSeconds';
}
