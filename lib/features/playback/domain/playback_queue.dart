import 'dart:math';

import 'package:vynl/features/playback/domain/playback_models.dart';

/// Pure deterministic helpers for queue navigation, clamping, and shuffling.
abstract final class PlaybackQueueMath {
  static const Duration restartPreviousThreshold = Duration(seconds: 3);

  static Duration clampPosition(Duration position, Duration duration) {
    if (position.isNegative) {
      return Duration.zero;
    }
    if (duration <= Duration.zero) {
      return position;
    }
    if (position > duration) {
      return duration;
    }
    return position;
  }

  static double sanitizeSpeed(double speed) {
    if (speed.isNaN || speed.isInfinite) {
      return 1.0;
    }
    return speed.clamp(0.5, 2.0).toDouble();
  }

  /// Resolves the next index when advancing normally; `null` stops cleanly.
  static int? resolveNextIndex({
    required int queueLength,
    required int currentIndex,
    required PlaybackRepeatMode repeatMode,
    List<int>? shuffleOrder,
  }) {
    if (queueLength <= 0 || currentIndex < 0 || currentIndex >= queueLength) {
      return null;
    }
    if (repeatMode == PlaybackRepeatMode.one) {
      return currentIndex;
    }

    final order = _effectiveOrder(queueLength, shuffleOrder);
    final posInOrder = order.indexOf(currentIndex);
    if (posInOrder < 0) {
      return null;
    }
    if (posInOrder + 1 < order.length) {
      return order[posInOrder + 1];
    }
    if (repeatMode == PlaybackRepeatMode.all) {
      return order.first;
    }
    return null;
  }

  /// Resolves the previous index; returns `currentIndex` if restarting track.
  static int? resolvePreviousIndex({
    required int queueLength,
    required int currentIndex,
    required Duration currentPosition,
    required PlaybackRepeatMode repeatMode,
    List<int>? shuffleOrder,
  }) {
    if (queueLength <= 0 || currentIndex < 0 || currentIndex >= queueLength) {
      return null;
    }
    if (currentPosition > restartPreviousThreshold) {
      return currentIndex;
    }

    final order = _effectiveOrder(queueLength, shuffleOrder);
    final posInOrder = order.indexOf(currentIndex);
    if (posInOrder < 0) {
      return null;
    }
    if (posInOrder - 1 >= 0) {
      return order[posInOrder - 1];
    }
    if (repeatMode == PlaybackRepeatMode.all) {
      return order.last;
    }
    return currentIndex;
  }

  /// Builds a deterministic-seedable shuffle permutation keeping [anchorIndex] first.
  static List<int> buildShuffleOrder({
    required int queueLength,
    required int anchorIndex,
    Random? random,
  }) {
    if (queueLength <= 0) {
      return const <int>[];
    }
    final others = <int>[
      for (var i = 0; i < queueLength; i++)
        if (i != anchorIndex) i,
    ]..shuffle(random);

    if (anchorIndex >= 0 && anchorIndex < queueLength) {
      return <int>[anchorIndex, ...others];
    }
    return others;
  }

  static List<int> _effectiveOrder(int length, List<int>? shuffleOrder) {
    if (shuffleOrder != null && shuffleOrder.length == length) {
      return shuffleOrder;
    }
    return List<int>.generate(length, (index) => index, growable: false);
  }
}
