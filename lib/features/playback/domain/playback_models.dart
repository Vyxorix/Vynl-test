import 'package:flutter/foundation.dart';

/// Authoritative playback lifecycle states across audio engine and UI.
enum PlaybackStatus {
  idle,
  loading,
  ready,
  playing,
  paused,
  completed,
  error,
}

/// Queue repeat behavior for playback sessions.
enum PlaybackRepeatMode {
  off,
  all,
  one,
}

/// Supported playback speed presets.
const List<double> kPlaybackSpeedPresets = <double>[
  0.5,
  0.75,
  1.0,
  1.25,
  1.5,
  2.0,
];

/// Immutable metadata describing an audio track in the player or queue.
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
    this.contentUri,
    this.filePath,
    this.streamUri,
    this.sourceLabel = 'Local',
  });

  final String id;
  final String title;
  final String artist;
  final Duration duration;
  final String album;
  final String? artworkUri;
  final String? artworkPath;
  final String? contentUri;
  final String? filePath;
  final String? streamUri;
  final String sourceLabel;

  /// Resolves the best playable URI without coupling callers to one source.
  Uri? resolvePlayableUri() {
    final stream = streamUri;
    if (stream != null && stream.isNotEmpty) {
      return Uri.tryParse(stream);
    }
    final content = contentUri;
    if (content != null && content.isNotEmpty) {
      return Uri.tryParse(content);
    }
    final path = filePath;
    if (path != null && path.isNotEmpty) {
      return Uri.file(path);
    }
    return null;
  }

  TrackSummary copyWith({
    Duration? duration,
    String? artworkPath,
  }) {
    return TrackSummary(
      id: id,
      title: title,
      artist: artist,
      duration: duration ?? this.duration,
      album: album,
      artworkUri: artworkUri,
      artworkPath: artworkPath ?? this.artworkPath,
      contentUri: contentUri,
      filePath: filePath,
      streamUri: streamUri,
      sourceLabel: sourceLabel,
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'title': title,
      'artist': artist,
      'durationMs': duration.inMilliseconds,
      'album': album,
      'artworkUri': artworkUri,
      'artworkPath': artworkPath,
      'contentUri': contentUri,
      'filePath': filePath,
      'streamUri': streamUri,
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
    final sourceLabel = raw['sourceLabel'];

    return TrackSummary(
      id: id,
      title: title,
      artist: artist,
      duration: Duration(milliseconds: durationMs),
      album: album is String ? album : '',
      artworkUri: _nonEmptyString(raw['artworkUri']),
      artworkPath: _nonEmptyString(raw['artworkPath']),
      contentUri: _nonEmptyString(raw['contentUri']),
      filePath: _nonEmptyString(raw['filePath']),
      streamUri: _nonEmptyString(raw['streamUri']),
      sourceLabel: sourceLabel is String && sourceLabel.isNotEmpty
          ? sourceLabel
          : 'Local',
    );
  }

  static String? _nonEmptyString(Object? value) {
    if (value is String && value.isNotEmpty) {
      return value;
    }
    return null;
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
        other.contentUri == contentUri &&
        other.filePath == filePath &&
        other.streamUri == streamUri &&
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
      contentUri,
      filePath,
      streamUri,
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
    this.queue = const <TrackSummary>[],
    this.currentIndex = -1,
    this.position = Duration.zero,
    this.bufferedPosition = Duration.zero,
    this.speed = 1.0,
    this.repeatMode = PlaybackRepeatMode.off,
    this.isShuffleEnabled = false,
    this.hasStartedPlaybackInSession = false,
    this.continueListeningDismissed = false,
    this.loopStart,
    this.loopEnd,
    this.errorMessage,
  });

  const PlaybackSessionState.idle({
    PlaybackRepeatMode repeatMode = PlaybackRepeatMode.off,
    bool isShuffleEnabled = false,
    double speed = 1.0,
  }) : this(
          status: PlaybackStatus.idle,
          track: null,
          queue: const <TrackSummary>[],
          currentIndex: -1,
          position: Duration.zero,
          bufferedPosition: Duration.zero,
          speed: speed,
          repeatMode: repeatMode,
          isShuffleEnabled: isShuffleEnabled,
          hasStartedPlaybackInSession: false,
          continueListeningDismissed: false,
          errorMessage: null,
        );

  final PlaybackStatus status;
  final TrackSummary? track;
  final List<TrackSummary> queue;
  final int currentIndex;
  final Duration position;
  final Duration bufferedPosition;
  final double speed;
  final PlaybackRepeatMode repeatMode;
  final bool isShuffleEnabled;

  /// Runtime-only flag reset on every cold launch so Option A handoff shows
  /// Continue listening first and reveals the mini-player only after playback
  /// starts in the current session.
  final bool hasStartedPlaybackInSession;
  final bool continueListeningDismissed;
  final Duration? loopStart;
  final Duration? loopEnd;
  final String? errorMessage;

  static const Object _unset = Object();

  bool get hasTrack => track != null && status != PlaybackStatus.idle;
  bool get hasAbLoop =>
      loopStart != null && loopEnd != null && loopEnd! > loopStart!;
  bool get shouldShowMiniPlayer => hasTrack && hasStartedPlaybackInSession;
  bool get shouldShowContinueListening =>
      hasTrack && !hasStartedPlaybackInSession && !continueListeningDismissed;
  bool get isIdle => status == PlaybackStatus.idle || track == null;
  bool get isLoading => status == PlaybackStatus.loading && track != null;
  bool get isReady => status == PlaybackStatus.ready && track != null;
  bool get isPlaying => status == PlaybackStatus.playing && track != null;
  bool get isPaused => status == PlaybackStatus.paused && track != null;
  bool get isCompleted => status == PlaybackStatus.completed && track != null;
  bool get hasError => status == PlaybackStatus.error && track != null;

  bool get hasNext {
    if (queue.isEmpty || currentIndex < 0) {
      return false;
    }
    if (repeatMode == PlaybackRepeatMode.all && queue.length > 1) {
      return true;
    }
    return currentIndex + 1 < queue.length;
  }

  bool get hasPrevious {
    if (queue.isEmpty || currentIndex < 0) {
      return false;
    }
    if (position > const Duration(seconds: 3)) {
      return true;
    }
    if (repeatMode == PlaybackRepeatMode.all && queue.length > 1) {
      return true;
    }
    return currentIndex > 0;
  }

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
      PlaybackStatus.loading => 'Loading',
      PlaybackStatus.ready => 'Ready',
      PlaybackStatus.playing => 'Playing',
      PlaybackStatus.paused => 'Paused',
      PlaybackStatus.completed => 'Completed',
      PlaybackStatus.error => 'Error',
    };
  }

  PlaybackSessionState copyWith({
    PlaybackStatus? status,
    Object? track = _unset,
    List<TrackSummary>? queue,
    int? currentIndex,
    Duration? position,
    Duration? bufferedPosition,
    double? speed,
    PlaybackRepeatMode? repeatMode,
    bool? isShuffleEnabled,
    bool? hasStartedPlaybackInSession,
    bool? continueListeningDismissed,
    Object? loopStart = _unset,
    Object? loopEnd = _unset,
    Object? errorMessage = _unset,
  }) {
    final resolvedTrack =
        identical(track, _unset) ? this.track : track as TrackSummary?;
    final resolvedLoopStart =
        identical(loopStart, _unset) ? this.loopStart : loopStart as Duration?;
    final resolvedLoopEnd =
        identical(loopEnd, _unset) ? this.loopEnd : loopEnd as Duration?;
    final resolvedError = identical(errorMessage, _unset)
        ? this.errorMessage
        : errorMessage as String?;

    return PlaybackSessionState(
      status: status ?? this.status,
      track: resolvedTrack,
      queue: queue ?? this.queue,
      currentIndex: currentIndex ?? this.currentIndex,
      position: position ?? this.position,
      bufferedPosition: bufferedPosition ?? this.bufferedPosition,
      speed: speed ?? this.speed,
      repeatMode: repeatMode ?? this.repeatMode,
      isShuffleEnabled: isShuffleEnabled ?? this.isShuffleEnabled,
      hasStartedPlaybackInSession:
          hasStartedPlaybackInSession ?? this.hasStartedPlaybackInSession,
      continueListeningDismissed:
          continueListeningDismissed ?? this.continueListeningDismissed,
      loopStart: resolvedLoopStart,
      loopEnd: resolvedLoopEnd,
      errorMessage: resolvedError,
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
        listEquals(other.queue, queue) &&
        other.currentIndex == currentIndex &&
        other.position == position &&
        other.bufferedPosition == bufferedPosition &&
        other.speed == speed &&
        other.repeatMode == repeatMode &&
        other.isShuffleEnabled == isShuffleEnabled &&
        other.hasStartedPlaybackInSession == hasStartedPlaybackInSession &&
        other.continueListeningDismissed == continueListeningDismissed &&
        other.loopStart == loopStart &&
        other.loopEnd == loopEnd &&
        other.errorMessage == errorMessage;
  }

  @override
  int get hashCode {
    return Object.hash(
      status,
      track,
      Object.hashAll(queue),
      currentIndex,
      position,
      bufferedPosition,
      speed,
      repeatMode,
      isShuffleEnabled,
      hasStartedPlaybackInSession,
      continueListeningDismissed,
      loopStart,
      loopEnd,
      errorMessage,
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

/// Formats playback speeds consistently (e.g. `1x`, `1.25x`, `1.5x`).
String formatPlaybackSpeed(double speed) {
  if (speed == speed.roundToDouble()) {
    return '${speed.toStringAsFixed(0)}×';
  }
  final twoDecimals = speed.toStringAsFixed(2);
  final trimmed = twoDecimals.replaceAll(RegExp(r'0+$'), '');
  return '$trimmed×';
}
