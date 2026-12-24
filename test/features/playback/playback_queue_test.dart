import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/domain/playback_queue.dart';

void main() {
  group('PlaybackQueueMath', () {
    test('stops cleanly at end of queue when repeat is off', () {
      expect(
        PlaybackQueueMath.resolveNextIndex(
          queueLength: 3,
          currentIndex: 0,
          repeatMode: PlaybackRepeatMode.off,
        ),
        1,
      );
      expect(
        PlaybackQueueMath.resolveNextIndex(
          queueLength: 3,
          currentIndex: 2,
          repeatMode: PlaybackRepeatMode.off,
        ),
        isNull,
      );
    });

    test('wraps on repeat all and holds index on repeat one', () {
      expect(
        PlaybackQueueMath.resolveNextIndex(
          queueLength: 3,
          currentIndex: 2,
          repeatMode: PlaybackRepeatMode.all,
        ),
        0,
      );
      expect(
        PlaybackQueueMath.resolveNextIndex(
          queueLength: 3,
          currentIndex: 1,
          repeatMode: PlaybackRepeatMode.one,
        ),
        1,
      );
    });

    test('restarts track when previous pressed after 3 seconds', () {
      expect(
        PlaybackQueueMath.resolvePreviousIndex(
          queueLength: 3,
          currentIndex: 2,
          currentPosition: const Duration(seconds: 4),
          repeatMode: PlaybackRepeatMode.off,
        ),
        2,
      );
      expect(
        PlaybackQueueMath.resolvePreviousIndex(
          queueLength: 3,
          currentIndex: 2,
          currentPosition: const Duration(seconds: 2),
          repeatMode: PlaybackRepeatMode.off,
        ),
        1,
      );
      expect(
        PlaybackQueueMath.resolvePreviousIndex(
          queueLength: 3,
          currentIndex: 0,
          currentPosition: const Duration(seconds: 1),
          repeatMode: PlaybackRepeatMode.all,
        ),
        2,
      );
    });

    test('buildShuffleOrder keeps anchor first and includes all items', () {
      final order = PlaybackQueueMath.buildShuffleOrder(
        queueLength: 5,
        anchorIndex: 2,
        random: Random(42),
      );
      expect(order.first, 2);
      expect(order.toSet(), <int>{0, 1, 2, 3, 4});
    });

    test('clamps position and sanitizes speed safely', () {
      expect(
        PlaybackQueueMath.clampPosition(
          const Duration(seconds: -5),
          const Duration(minutes: 3),
        ),
        Duration.zero,
      );
      expect(
        PlaybackQueueMath.clampPosition(
          const Duration(minutes: 5),
          const Duration(minutes: 3),
        ),
        const Duration(minutes: 3),
      );
      expect(PlaybackQueueMath.sanitizeSpeed(0.1), 0.5);
      expect(PlaybackQueueMath.sanitizeSpeed(3.0), 2.0);
      expect(PlaybackQueueMath.sanitizeSpeed(double.nan), 1.0);
    });
  });
}
