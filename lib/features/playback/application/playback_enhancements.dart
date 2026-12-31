import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/data/replay_gain_reader.dart';

/// Persisted playback tuning preferences (skip silence, crossfade, ReplayGain).
@immutable
class PlaybackEnhancementsPrefs {
  const PlaybackEnhancementsPrefs({
    this.skipSilence = false,
    this.crossfadeSeconds = 0,
    this.replayGainMode = ReplayGainMode.off,
  });

  final bool skipSilence;
  final int crossfadeSeconds;
  final ReplayGainMode replayGainMode;

  static const List<int> crossfadePresets = <int>[0, 2, 4, 6];

  PlaybackEnhancementsPrefs copyWith({
    bool? skipSilence,
    int? crossfadeSeconds,
    ReplayGainMode? replayGainMode,
  }) {
    return PlaybackEnhancementsPrefs(
      skipSilence: skipSilence ?? this.skipSilence,
      crossfadeSeconds: crossfadeSeconds ?? this.crossfadeSeconds,
      replayGainMode: replayGainMode ?? this.replayGainMode,
    );
  }
}

final playbackEnhancementsProvider =
    NotifierProvider<PlaybackEnhancementsController, PlaybackEnhancementsPrefs>(
  PlaybackEnhancementsController.new,
);

/// Coordinates skip-silence, crossfade seconds, and ReplayGain normalization.
class PlaybackEnhancementsController
    extends Notifier<PlaybackEnhancementsPrefs> {
  @override
  PlaybackEnhancementsPrefs build() {
    final store = ref.watch(localKeyValueStoreProvider);
    final rawFade = store.getInt(StorageKeys.crossfadeSeconds) ?? 0;
    return PlaybackEnhancementsPrefs(
      skipSilence: store.getBool(StorageKeys.skipSilenceEnabled) ?? false,
      crossfadeSeconds: rawFade.clamp(0, 8),
      replayGainMode: ReplayGainMode.fromStorage(
        store.getString(StorageKeys.replayGainMode),
      ),
    );
  }

  Future<void> setSkipSilence(bool enabled) async {
    await ref
        .read(localKeyValueStoreProvider)
        .setBool(StorageKeys.skipSilenceEnabled, enabled);
    if (!ref.mounted) return;
    state = state.copyWith(skipSilence: enabled);
    await ref.read(audioEngineProvider).setSkipSilenceEnabled(enabled);
  }

  Future<void> setCrossfadeSeconds(int seconds) async {
    final safe = seconds.clamp(0, 8);
    await ref
        .read(localKeyValueStoreProvider)
        .setInt(StorageKeys.crossfadeSeconds, safe);
    if (!ref.mounted) return;
    state = state.copyWith(crossfadeSeconds: safe);
  }

  Future<void> setReplayGainMode(ReplayGainMode mode) async {
    await ref
        .read(localKeyValueStoreProvider)
        .setString(StorageKeys.replayGainMode, mode.storageValue);
    if (!ref.mounted) return;
    state = state.copyWith(replayGainMode: mode);
    await ref.read(playbackControllerProvider.notifier).refreshReplayGain();
  }
}

/// Active sleep timer state shown on the Full Player dock and timer sheet.
@immutable
class SleepTimerState {
  const SleepTimerState({
    this.remaining,
    this.stopAtEndOfTrack = false,
    this.fadeMultiplier = 1.0,
  });

  final Duration? remaining;
  final bool stopAtEndOfTrack;
  final double fadeMultiplier;

  bool get isActive => remaining != null || stopAtEndOfTrack;

  String get shortLabel {
    if (stopAtEndOfTrack) {
      return 'End';
    }
    final rem = remaining;
    if (rem == null) {
      return 'Sleep';
    }
    final mins = rem.inMinutes;
    final secs = rem.inSeconds.remainder(60);
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }
}

final sleepTimerProvider =
    NotifierProvider<SleepTimerController, SleepTimerState>(
  SleepTimerController.new,
);

/// Real countdown & end-of-track sleep timer with gentle 5-second fade-out.
class SleepTimerController extends Notifier<SleepTimerState> {
  Timer? _timer;
  DateTime? _deadline;

  static const Duration fadeDuration = Duration(seconds: 5);
  static const List<int> presetMinutes = <int>[15, 30, 45, 60];

  @override
  SleepTimerState build() {
    ref.onDispose(_cancelTimer);
    return const SleepTimerState();
  }

  void startMinutes(int minutes) {
    _cancelTimer();
    final safeMinutes = minutes.clamp(1, 240);
    final duration = Duration(minutes: safeMinutes);
    _deadline = DateTime.now().add(duration);
    state = SleepTimerState(remaining: duration);
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_onTick()),
    );
  }

  void startEndOfTrack() {
    _cancelTimer();
    _deadline = null;
    state = const SleepTimerState(stopAtEndOfTrack: true);
  }

  void cancel() {
    _cancelTimer();
    _deadline = null;
    state = const SleepTimerState();
    unawaited(
      ref.read(playbackControllerProvider.notifier).applyEffectiveGain(1.0),
    );
  }

  /// Called when playback advances or finishes a track.
  Future<void> onTrackBoundaryReached() async {
    if (!state.stopAtEndOfTrack) {
      return;
    }
    _cancelTimer();
    _deadline = null;
    state = const SleepTimerState();
    await ref.read(playbackControllerProvider.notifier).pause();
    await ref.read(playbackControllerProvider.notifier).applyEffectiveGain(1.0);
  }

  Future<void> _onTick() async {
    final deadline = _deadline;
    if (!ref.mounted || deadline == null) {
      _cancelTimer();
      return;
    }
    final remaining = deadline.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      _cancelTimer();
      _deadline = null;
      state = const SleepTimerState();
      final playback = ref.read(playbackControllerProvider.notifier);
      await playback.pause();
      await playback.applyEffectiveGain(1.0);
      return;
    }

    var fade = 1.0;
    if (remaining <= fadeDuration) {
      fade = (remaining.inMilliseconds / fadeDuration.inMilliseconds)
          .clamp(0.05, 1.0);
    }
    state = SleepTimerState(remaining: remaining, fadeMultiplier: fade);
    await ref
        .read(playbackControllerProvider.notifier)
        .applyEffectiveGain(fade);
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }
}
