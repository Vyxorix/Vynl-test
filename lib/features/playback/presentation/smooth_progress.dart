import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Interpolates playback progress smoothly between discrete engine updates
/// using a lightweight [Ticker] only while actively playing and animating.
class SmoothPlaybackPosition extends StatefulWidget {
  const SmoothPlaybackPosition({
    required this.trackId,
    required this.anchorPosition,
    required this.totalDuration,
    required this.isPlaying,
    required this.speed,
    required this.builder,
    super.key,
  });

  final String? trackId;
  final Duration anchorPosition;
  final Duration totalDuration;
  final bool isPlaying;
  final double speed;
  final Widget Function(
    BuildContext context,
    Duration position,
    double fraction,
  ) builder;

  @override
  State<SmoothPlaybackPosition> createState() => _SmoothPlaybackPositionState();
}

class _SmoothPlaybackPositionState extends State<SmoothPlaybackPosition>
    with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  Duration _anchorTickerElapsed = Duration.zero;
  Duration _lastElapsed = Duration.zero;
  Duration _displayPosition = Duration.zero;

  @override
  void initState() {
    super.initState();
    _displayPosition = _clamped(widget.anchorPosition);
    _ticker = createTicker(_onTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant SmoothPlaybackPosition oldWidget) {
    super.didUpdateWidget(oldWidget);
    final trackChanged = oldWidget.trackId != widget.trackId;
    final anchorChanged = oldWidget.anchorPosition != widget.anchorPosition;
    final playChanged = oldWidget.isPlaying != widget.isPlaying;
    final speedChanged = oldWidget.speed != widget.speed;

    if (trackChanged || anchorChanged || playChanged || speedChanged) {
      _anchorTickerElapsed = _lastElapsed;
      _displayPosition = _clamped(widget.anchorPosition);
    }
    _syncTicker();
  }

  void _syncTicker() {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final shouldTick = widget.isPlaying &&
        !disableAnimations &&
        widget.totalDuration > Duration.zero;
    final ticker = _ticker;
    if (ticker == null) {
      return;
    }
    if (shouldTick && !ticker.isActive) {
      _anchorTickerElapsed = Duration.zero;
      _lastElapsed = Duration.zero;
      ticker.start();
    } else if (!shouldTick && ticker.isActive) {
      ticker.stop();
      _anchorTickerElapsed = Duration.zero;
      _lastElapsed = Duration.zero;
    }
  }

  void _onTick(Duration elapsed) {
    _lastElapsed = elapsed;
    final delta = elapsed - _anchorTickerElapsed;
    final safeDeltaMs = delta.isNegative ? 0 : delta.inMilliseconds;
    final interpolatedMs = widget.anchorPosition.inMilliseconds +
        (safeDeltaMs * widget.speed).round();
    final next = _clamped(Duration(milliseconds: interpolatedMs));
    if (next != _displayPosition) {
      setState(() => _displayPosition = next);
    }
  }

  Duration _clamped(Duration value) {
    if (value.isNegative) {
      return Duration.zero;
    }
    if (widget.totalDuration > Duration.zero && value > widget.totalDuration) {
      return widget.totalDuration;
    }
    return value;
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _ticker = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = widget.totalDuration.inMilliseconds;
    final fraction = totalMs > 0
        ? (_displayPosition.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    return widget.builder(context, _displayPosition, fraction);
  }
}

/// Pure helper computing interpolated playback progress for unit tests.
double computeInterpolatedFraction({
  required Duration anchorPosition,
  required Duration elapsed,
  required double speed,
  required Duration totalDuration,
}) {
  final totalMs = totalDuration.inMilliseconds;
  if (totalMs <= 0) {
    return 0;
  }
  final safeElapsed = elapsed.isNegative ? 0 : elapsed.inMilliseconds;
  final currentMs = anchorPosition.inMilliseconds + (safeElapsed * speed);
  return (currentMs / totalMs).clamp(0.0, 1.0);
}
