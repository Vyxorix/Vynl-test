import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Full-screen Now Playing view supporting all four playback states.
class FullPlayerScreen extends ConsumerWidget {
  const FullPlayerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(playbackControllerProvider);
    final controller = ref.read(playbackControllerProvider.notifier);
    final track = state.track;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Collapse player',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
        ),
        centerTitle: true,
        title: Text(
          state.isIdle ? 'Now Playing' : state.statusLabel,
          style: textTheme.labelMedium?.copyWith(
            color: state.isPlaying ? colors.accent : colors.inkSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: <Widget>[
          if (state.hasTrack)
            IconButton(
              tooltip: 'Clear current track',
              onPressed: () {
                controller.clearTrack();
                Navigator.of(context).maybePop();
              },
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: VynlSpacing.maxContentWidth,
            ),
            child: track == null || state.isIdle
                ? const Padding(
                    padding: EdgeInsets.all(VynlSpacing.lg),
                    child: VynlEmptyState(
                      icon: Icons.album_outlined,
                      title: 'Nothing playing',
                      message:
                          'No track is currently loaded. Select music once '
                          'your local library or enabled sources are indexed.',
                    ),
                  )
                : _ActivePlayerBody(state: state, track: track),
          ),
        ),
      ),
    );
  }
}

class _ActivePlayerBody extends ConsumerWidget {
  const _ActivePlayerBody({
    required this.state,
    required this.track,
  });

  final PlaybackSessionState state;
  final TrackSummary track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = MediaQuery.sizeOf(context);
    final isWide = size.width >= VynlSpacing.expandedBreakpoint;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(size.width);

    if (isWide) {
      return SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: VynlSpacing.lg,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: _ArtworkFrame(track: track, state: state),
                ),
              ),
            ),
            const SizedBox(width: VynlSpacing.xl),
            Expanded(
              child: _ControlsColumn(state: state, track: track),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: VynlSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: _ArtworkFrame(track: track, state: state),
            ),
          ),
          const SizedBox(height: VynlSpacing.lg),
          _ControlsColumn(state: state, track: track),
        ],
      ),
    );
  }
}

class _ArtworkFrame extends StatelessWidget {
  const _ArtworkFrame({
    required this.track,
    required this.state,
  });

  final TrackSummary track;
  final PlaybackSessionState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final hasArtwork =
        track.artworkPath != null && track.artworkPath!.isNotEmpty;

    return AspectRatio(
      aspectRatio: 1,
      child: VynlSurfacePanel(
        backgroundColor: colors.surfaceMuted,
        borderRadius: VynlSpacing.panelRadius,
        padding:
            hasArtwork ? EdgeInsets.zero : const EdgeInsets.all(VynlSpacing.lg),
        child: hasArtwork
            ? Semantics(
                label:
                    'Track artwork for ${track.album.isNotEmpty ? track.album : track.title}',
                child: LayoutBuilder(
                  builder: (context, constraints) => VynlArtwork(
                    artworkPath: track.artworkPath,
                    size: constraints.maxWidth,
                    borderRadius: VynlSpacing.panelRadius,
                    useEmblemFallback: true,
                    isActive: state.isPlaying,
                  ),
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  const VynlArtwork(
                    size: 108,
                    useEmblemFallback: true,
                  ),
                  const SizedBox(height: VynlSpacing.md),
                  Text(
                    track.sourceLabel.toUpperCase(),
                    style: textTheme.labelSmall?.copyWith(
                      color:
                          state.isPlaying ? colors.accent : colors.inkSecondary,
                      letterSpacing: 1.0,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ControlsColumn extends ConsumerWidget {
  const _ControlsColumn({
    required this.state,
    required this.track,
  });

  final PlaybackSessionState state;
  final TrackSummary track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final controller = ref.read(playbackControllerProvider.notifier);

    final totalMs = track.duration.inMilliseconds;
    final sliderMax = totalMs > 0 ? totalMs.toDouble() : 1.0;
    final sliderValue = totalMs > 0
        ? state.position.inMilliseconds.clamp(0, totalMs).toDouble()
        : 0.0;

    final (IconData playIcon, String playLabel) = switch (state.status) {
      PlaybackStatus.playing => (Icons.pause_rounded, 'Pause playback'),
      PlaybackStatus.paused => (Icons.play_arrow_rounded, 'Resume playback'),
      PlaybackStatus.completed => (Icons.replay_rounded, 'Replay track'),
      PlaybackStatus.idle => (Icons.play_arrow_rounded, 'Play'),
    };

    final (IconData repeatIcon, String repeatLabel) =
        switch (state.repeatMode) {
      PlaybackRepeatMode.off => (Icons.repeat_rounded, 'Repeat off'),
      PlaybackRepeatMode.all => (Icons.repeat_rounded, 'Repeat all'),
      PlaybackRepeatMode.one => (Icons.repeat_one_rounded, 'Repeat one'),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    track.title,
                    style: textTheme.headlineSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: VynlSpacing.xxs),
                  Text(
                    track.album.isNotEmpty
                        ? '${track.artist} · ${track.album}'
                        : track.artist,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.inkSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: VynlSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: VynlSpacing.xs,
                vertical: VynlSpacing.xxs,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceMuted,
                borderRadius: BorderRadius.circular(VynlSpacing.artworkRadius),
                border: Border.all(color: colors.border),
              ),
              child: Text(
                state.statusLabel,
                style: textTheme.labelSmall?.copyWith(
                  color: state.isPlaying ? colors.accent : colors.inkPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: VynlSpacing.lg),
        Semantics(
          label: 'Playback position, ${formatPlaybackDuration(state.position)} '
              'of ${formatPlaybackDuration(track.duration)}',
          child: Slider(
            value: sliderValue,
            min: 0,
            max: sliderMax,
            onChanged: totalMs > 0
                ? (value) {
                    controller.seekTo(Duration(milliseconds: value.round()));
                  }
                : null,
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              formatPlaybackDuration(state.position),
              style: VynlTypography.tabular(textTheme.labelSmall),
            ),
            Text(
              formatPlaybackDuration(track.duration),
              style: VynlTypography.tabular(textTheme.labelSmall),
            ),
          ],
        ),
        const SizedBox(height: VynlSpacing.lg),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Semantics(
              selected: state.isShuffleEnabled,
              child: IconButton(
                tooltip: state.isShuffleEnabled ? 'Shuffle on' : 'Shuffle off',
                onPressed: controller.toggleShuffle,
                icon: Icon(
                  Icons.shuffle_rounded,
                  color: state.isShuffleEnabled
                      ? colors.accent
                      : colors.inkSecondary,
                ),
              ),
            ),
            const IconButton(
              tooltip: 'Previous track (requires active queue)',
              onPressed: null,
              icon: Icon(Icons.skip_previous_rounded, size: 30),
            ),
            SizedBox(
              width: 60,
              height: 60,
              child: Tooltip(
                message: playLabel,
                child: FilledButton(
                  onPressed: controller.togglePlayPause,
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        VynlSpacing.panelRadius,
                      ),
                    ),
                  ),
                  child: Icon(playIcon, size: 32, semanticLabel: playLabel),
                ),
              ),
            ),
            const IconButton(
              tooltip: 'Next track (requires active queue)',
              onPressed: null,
              icon: Icon(Icons.skip_next_rounded, size: 30),
            ),
            Semantics(
              selected: state.repeatMode != PlaybackRepeatMode.off,
              child: IconButton(
                tooltip: repeatLabel,
                onPressed: controller.cycleRepeatMode,
                icon: Icon(
                  repeatIcon,
                  color: state.repeatMode != PlaybackRepeatMode.off
                      ? colors.accent
                      : colors.inkSecondary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
