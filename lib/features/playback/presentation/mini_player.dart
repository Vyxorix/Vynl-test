import 'dart:async';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/artwork_palette.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/presentation/full_player_screen.dart';
import 'package:vynl/features/playback/presentation/smooth_progress.dart';
import 'package:vynl/features/settings/application/visual_preferences.dart';

/// Floating frosted-obsidian pill mini-player with smooth Ticker progress bar.
class MiniPlayerBar extends ConsumerWidget {
  const MiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playbackControllerProvider);
    final track = state.track;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final visible = state.shouldShowMiniPlayer && track != null;

    if (!visible) {
      return const SizedBox.shrink();
    }

    final colors = context.vynlColors;
    final disableBlur = ref.watch(
      visualAndScanPrefsProvider.select((p) => p.disableBlur),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final controller = ref.read(playbackControllerProvider.notifier);
    final paletteAsync = ref.watch(
      artworkPaletteProvider(
        (
          artworkPath: track.artworkPath,
          fallbackSeed: '${track.album}|${track.artist}',
        ),
      ),
    );
    final hasEmbeddedArt =
        track.artworkPath != null && track.artworkPath!.isNotEmpty;
    final palette = paletteAsync.value ??
        ArtworkPalette.fallbackFor(
          colors,
          seed: '${track.album}|${track.artist}',
          preferFixedAccent: hasEmbeddedArt,
        );
    final accent = state.hasError
        ? colors.error
        : (state.isCompleted ? colors.inkSecondary : palette.accent);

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

    final subtitleText = state.hasError
        ? (state.errorMessage ?? 'Playback error')
        : (state.isLoading ? 'Loading…' : track.artist);

    final glassColor = isDark
        ? const Color(0xFF121218).withValues(alpha: 0.84)
        : Colors.white.withValues(alpha: 0.90);
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.11) : colors.border;

    return AnimatedSize(
      duration:
          disableAnimations ? Duration.zero : const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      child: RepaintBoundary(
        child: Semantics(
          container: true,
          label: 'Mini player: ${track.title} by ${track.artist}, '
              '${state.statusLabel}',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(VynlSpacing.pillRadius),
            child: disableBlur
                ? _buildPillBody(
                    context: context,
                    state: state,
                    track: track,
                    colors: colors,
                    isDark: isDark,
                    glassColor: colors.surface,
                    borderColor: borderColor,
                    accent: accent,
                    actionIcon: actionIcon,
                    actionTooltip: actionTooltip,
                    subtitleText: subtitleText,
                    disableAnimations: disableAnimations,
                    controller: controller,
                  )
                : BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: _buildPillBody(
                      context: context,
                      state: state,
                      track: track,
                      colors: colors,
                      isDark: isDark,
                      glassColor: glassColor,
                      borderColor: borderColor,
                      accent: accent,
                      actionIcon: actionIcon,
                      actionTooltip: actionTooltip,
                      subtitleText: subtitleText,
                      disableAnimations: disableAnimations,
                      controller: controller,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildPillBody({
    required BuildContext context,
    required PlaybackSessionState state,
    required TrackSummary track,
    required VynlColors colors,
    required bool isDark,
    required Color glassColor,
    required Color borderColor,
    required Color accent,
    required IconData actionIcon,
    required String actionTooltip,
    required String subtitleText,
    required bool disableAnimations,
    required PlaybackController controller,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
                decoration: BoxDecoration(
                  color: glassColor,
                  borderRadius: BorderRadius.circular(VynlSpacing.pillRadius),
                  border: Border.all(color: borderColor),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color:
                          Colors.black.withValues(alpha: isDark ? 0.42 : 0.1),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: <Widget>[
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
                          borderRadius:
                              BorderRadius.circular(VynlSpacing.pillRadius),
                          onTap: () =>
                              _openFullPlayer(context, disableAnimations),
                          child: Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              8,
                              7,
                              6,
                              7,
                            ),
                            child: Row(
                              children: <Widget>[
                                Hero(
                                  tag: 'vynl_active_artwork',
                                  child: VynlArtwork(
                                    artworkPath: track.artworkPath,
                                    fallbackSeed:
                                        '${track.album}|${track.artist}',
                                    size: 40,
                                    borderRadius: 10,
                                    fallbackIcon: state.isPlaying
                                        ? Icons.graphic_eq_rounded
                                        : Icons.music_note_rounded,
                                    isActive: state.isPlaying,
                                  ),
                                ),
                                const SizedBox(width: VynlSpacing.sm),
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        track.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodyMedium?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          height: 1.2,
                                        ),
                                      ),
                                      Text(
                                        subtitleText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodySmall?.copyWith(
                                          height: 1.2,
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
                                          unawaited(
                                            controller.togglePlayPause(),
                                          );
                                        },
                                  icon: Icon(actionIcon, size: 24),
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
                      Positioned(
                        left: 28,
                        right: 28,
                        bottom: 2,
                        height: 2,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: state.isLoading
                              ? LinearProgressIndicator(
                                  color: accent,
                                  backgroundColor: colors.surfaceMuted,
                                )
                              : SmoothPlaybackPosition(
                                  trackId: track.id,
                                  anchorPosition: state.position,
                                  totalDuration: track.duration,
                                  isPlaying: state.isPlaying,
                                  speed: state.speed,
                                  builder: (context, pos, fraction) {
                                    final w =
                                        state.isCompleted ? 1.0 : fraction;
                                    return ColoredBox(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.09)
                                          : colors.inkPrimary
                                              .withValues(alpha: 0.10),
                                      child: Align(
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: FractionallySizedBox(
                                          widthFactor: w,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: accent,
                                              borderRadius:
                                                  BorderRadius.circular(99),
                                              boxShadow: <BoxShadow>[
                                                BoxShadow(
                                                  color: accent.withValues(
                                                    alpha: 0.50,
                                                  ),
                                                  blurRadius: 6,
                                                ),
                                              ],
                                            ),
                                            child: const SizedBox.expand(),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }

  void _openFullPlayer(BuildContext context, bool disableAnimations) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const FullPlayerScreen(),
        transitionDuration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 260),
        reverseTransitionDuration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 220),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          if (disableAnimations) {
            return child;
          }
          final slide = Tween<Offset>(
            begin: const Offset(0, 0.08),
            end: Offset.zero,
          ).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          );
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: slide, child: child),
          );
        },
      ),
    );
  }
}
