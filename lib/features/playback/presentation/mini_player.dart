import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/presentation/full_player_screen.dart';

/// Docked, repaint-isolated mini-player bar with swipe-to-skip gestures.
class MiniPlayerBar extends ConsumerWidget {
  const MiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playbackControllerProvider);
    final track = state.track;

    if (!state.shouldShowMiniPlayer || track == null) {
      return const SizedBox.shrink();
    }

    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final controller = ref.read(playbackControllerProvider.notifier);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    final (IconData actionIcon, String actionTooltip) = switch (state.status) {
      PlaybackStatus.playing => (Icons.pause_rounded, 'Pause playback'),
      PlaybackStatus.loading => (Icons.hourglass_top_rounded, 'Loading'),
      PlaybackStatus.ready || PlaybackStatus.paused => (
          Icons.play_arrow_rounded,
          'Resume playback'
        ),
      PlaybackStatus.completed => (Icons.replay_rounded, 'Replay track'),
      PlaybackStatus.error => (Icons.refresh_rounded, 'Retry playback'),
      PlaybackStatus.idle => (Icons.play_arrow_rounded, 'Play'),
    };

    final progressColor = state.hasError
        ? colors.error
        : (state.isCompleted ? colors.inkSecondary : colors.accent);

    final subtitleText = state.hasError
        ? (state.errorMessage ?? 'Playback error')
        : (state.isLoading ? 'Loading…' : track.artist);

    return RepaintBoundary(
      child: Semantics(
        container: true,
        label: 'Mini player: ${track.title} by ${track.artist}, '
            '${state.statusLabel}',
        child: Material(
          color: colors.surface,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  height: 2,
                  width: double.infinity,
                  child: state.isLoading
                      ? LinearProgressIndicator(
                          color: colors.accent,
                          backgroundColor: colors.surfaceMuted,
                        )
                      : ColoredBox(
                          color: colors.surfaceMuted,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: AnimatedFractionallySizedBox(
                              duration: disableAnimations
                                  ? Duration.zero
                                  : const Duration(milliseconds: 160),
                              curve: Curves.easeOutCubic,
                              widthFactor: state.progressFraction,
                              child: ColoredBox(
                                color: progressColor,
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                        ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragEnd: (details) {
                    final velocity = details.primaryVelocity ?? 0;
                    if (velocity < -260 && state.hasNext) {
                      unawaited(controller.skipToNext());
                    } else if (velocity > 260 && state.hasPrevious) {
                      unawaited(controller.skipToPrevious());
                    }
                  },
                  child: InkWell(
                    onTap: () => _openFullPlayer(context, disableAnimations),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        VynlSpacing.md,
                        VynlSpacing.xs,
                        VynlSpacing.xs,
                        VynlSpacing.xs,
                      ),
                      child: Row(
                        children: <Widget>[
                          VynlArtwork(
                            artworkPath: track.artworkPath,
                            size: 46,
                            fallbackIcon: state.isPlaying
                                ? Icons.graphic_eq_rounded
                                : Icons.music_note_rounded,
                            isActive: state.isPlaying,
                          ),
                          const SizedBox(width: VynlSpacing.sm),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  subtitleText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: state.hasError
                                        ? colors.error
                                        : colors.inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: actionTooltip,
                            onPressed: state.isLoading
                                ? null
                                : () {
                                    unawaited(controller.togglePlayPause());
                                  },
                            icon: Icon(actionIcon, size: 26),
                          ),
                          IconButton(
                            tooltip: 'Next track',
                            onPressed: state.hasNext
                                ? () {
                                    unawaited(controller.skipToNext());
                                  }
                                : null,
                            icon: const Icon(
                              Icons.skip_next_rounded,
                              size: 24,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openFullPlayer(BuildContext context, bool disableAnimations) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 220),
        reverseTransitionDuration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 180),
        pageBuilder: (context, animation, secondaryAnimation) =>
            const FullPlayerScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          if (disableAnimations) {
            return child;
          }
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.08),
              end: Offset.zero,
            ).animate(curved),
            child: FadeTransition(opacity: curved, child: child),
          );
        },
      ),
    );
  }
}
