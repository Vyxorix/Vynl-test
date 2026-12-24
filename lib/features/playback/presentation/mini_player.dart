import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/presentation/full_player_screen.dart';

/// Persistent mini-player bar rendered when a track is loaded or restored.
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

    return Semantics(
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
                                : const Duration(milliseconds: 180),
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
              InkWell(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FullPlayerScreen(),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VynlSpacing.md,
                    vertical: VynlSpacing.xs,
                  ),
                  child: Row(
                    children: <Widget>[
                      VynlArtwork(
                        artworkPath: track.artworkPath,
                        size: 44,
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
                            const SizedBox(height: 2),
                            Row(
                              children: <Widget>[
                                Flexible(
                                  child: Text(
                                    track.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.bodySmall,
                                  ),
                                ),
                                const SizedBox(width: VynlSpacing.xs),
                                Text(
                                  '· ${state.statusLabel}',
                                  style: VynlTypography.tabular(
                                    textTheme.labelSmall?.copyWith(
                                      color: state.hasError
                                          ? colors.error
                                          : (state.isPlaying
                                              ? colors.accent
                                              : colors.inkSecondary),
                                    ),
                                  ),
                                ),
                              ],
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
                        icon: Icon(actionIcon),
                      ),
                      IconButton(
                        tooltip: 'Clear current track',
                        onPressed: () {
                          unawaited(controller.clearTrack());
                        },
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
