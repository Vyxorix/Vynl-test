import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/effects/presentation/equalizer_screen.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/lyrics/presentation/lyrics_screen.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/presentation/queue_sheet.dart';
import 'package:vynl/features/playlists/presentation/playlist_picker_sheet.dart';

/// Full-screen Now Playing view with queue sheet, speed, like, and error state.
class FullPlayerScreen extends ConsumerWidget {
  const FullPlayerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(playbackControllerProvider);
    final controller = ref.read(playbackControllerProvider.notifier);
    final track = state.track;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Collapse player',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
        ),
        centerTitle: true,
        title: Text(
          track?.album.isNotEmpty == true ? track!.album : 'Now Playing',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelMedium,
        ),
        actions: <Widget>[
          if (state.hasTrack)
            IconButton(
              tooltip: 'Clear current track',
              onPressed: () {
                unawaited(controller.clearTrack());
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
                          'Choose a song from your library or search to start '
                          'listening.',
                    ),
                  )
                : _ActivePlayerBody(state: state, track: track),
          ),
        ),
      ),
    );
  }
}

class _ActivePlayerBody extends StatelessWidget {
  const _ActivePlayerBody({
    required this.state,
    required this.track,
  });

  final PlaybackSessionState state;
  final TrackSummary track;

  @override
  Widget build(BuildContext context) {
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
                  constraints: const BoxConstraints(maxWidth: 340),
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
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        VynlSpacing.sm,
        horizontalPadding,
        VynlSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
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
    final hasArtwork =
        track.artworkPath != null && track.artworkPath!.isNotEmpty;

    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.maxWidth;
          return Semantics(
            label: hasArtwork
                ? 'Track artwork for '
                    '${track.album.isNotEmpty ? track.album : track.title}'
                : 'No embedded artwork',
            child: VynlArtwork(
              artworkPath: track.artworkPath,
              size: size,
              borderRadius: VynlSpacing.panelRadius,
              useEmblemFallback: true,
              isActive: state.isPlaying,
            ),
          );
        },
      ),
    );
  }
}

class _ControlsColumn extends ConsumerStatefulWidget {
  const _ControlsColumn({
    required this.state,
    required this.track,
  });

  final PlaybackSessionState state;
  final TrackSummary track;

  @override
  ConsumerState<_ControlsColumn> createState() => _ControlsColumnState();
}

class _ControlsColumnState extends ConsumerState<_ControlsColumn> {
  double? _scrubMs;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final track = widget.track;
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final controller = ref.read(playbackControllerProvider.notifier);

    final libraryTracks = ref.watch(libraryControllerProvider).tracks;
    final match = libraryTracks.where((t) => t.sourceKey == track.id);
    final isLiked = match.isNotEmpty && match.first.isLiked;

    final totalMs = track.duration.inMilliseconds;
    final sliderMax = totalMs > 0 ? totalMs.toDouble() : 1.0;
    final displayMs = totalMs > 0
        ? (_scrubMs ?? state.position.inMilliseconds.toDouble())
            .clamp(0.0, sliderMax)
        : 0.0;
    final displayPosition = Duration(milliseconds: displayMs.round());

    final (IconData playIcon, String playLabel) = switch (state.status) {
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
                    style: textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    track.artist,
                    style: textTheme.titleSmall?.copyWith(
                      color: colors.inkSecondary,
                      fontWeight: FontWeight.w400,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: isLiked ? 'Remove from Liked' : 'Add to Liked',
              onPressed: () {
                unawaited(
                  ref
                      .read(libraryControllerProvider.notifier)
                      .setTrackLikedByKey(track.id, isLiked: !isLiked),
                );
              },
              icon: Icon(
                isLiked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: isLiked ? colors.accent : colors.inkSecondary,
              ),
            ),
          ],
        ),
        if (state.hasError && state.errorMessage != null) ...<Widget>[
          const SizedBox(height: VynlSpacing.md),
          VynlSurfacePanel(
            child: Row(
              children: <Widget>[
                Icon(Icons.error_outline_rounded, color: colors.error),
                const SizedBox(width: VynlSpacing.sm),
                Expanded(
                  child: Text(
                    state.errorMessage!,
                    style: textTheme.bodySmall?.copyWith(color: colors.error),
                  ),
                ),
                if (state.hasNext)
                  TextButton(
                    onPressed: () {
                      unawaited(controller.skipToNext());
                    },
                    child: const Text('Skip'),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: VynlSpacing.md),
        Semantics(
          label: 'Playback position, '
              '${formatPlaybackDuration(displayPosition)} '
              'of ${formatPlaybackDuration(track.duration)}',
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: Slider(
              value: displayMs,
              min: 0,
              max: sliderMax,
              onChanged: totalMs > 0
                  ? (value) {
                      setState(() => _scrubMs = value);
                    }
                  : null,
              onChangeEnd: totalMs > 0
                  ? (value) {
                      setState(() => _scrubMs = null);
                      unawaited(
                        controller.seekTo(
                          Duration(milliseconds: value.round()),
                        ),
                      );
                    }
                  : null,
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              formatPlaybackDuration(displayPosition),
              style: VynlTypography.tabular(textTheme.labelSmall),
            ),
            Text(
              formatPlaybackDuration(track.duration),
              style: VynlTypography.tabular(textTheme.labelSmall),
            ),
          ],
        ),
        const SizedBox(height: VynlSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Semantics(
              selected: state.isShuffleEnabled,
              child: IconButton(
                tooltip: state.isShuffleEnabled ? 'Shuffle on' : 'Shuffle off',
                onPressed: () {
                  unawaited(controller.toggleShuffle());
                },
                icon: Icon(
                  Icons.shuffle_rounded,
                  color: state.isShuffleEnabled
                      ? colors.accent
                      : colors.inkSecondary,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Previous track',
              onPressed: state.hasPrevious
                  ? () {
                      unawaited(controller.skipToPrevious());
                    }
                  : null,
              icon: const Icon(Icons.skip_previous_rounded, size: 34),
            ),
            SizedBox(
              width: 68,
              height: 68,
              child: Tooltip(
                message: playLabel,
                child: FilledButton(
                  onPressed: state.isLoading
                      ? null
                      : () {
                          unawaited(controller.togglePlayPause());
                        },
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: const CircleBorder(),
                  ),
                  child: state.isLoading
                      ? SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: colors.onAccent,
                          ),
                        )
                      : Icon(playIcon, size: 36, semanticLabel: playLabel),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Next track',
              onPressed: state.hasNext
                  ? () {
                      unawaited(controller.skipToNext());
                    }
                  : null,
              icon: const Icon(Icons.skip_next_rounded, size: 34),
            ),
            Semantics(
              selected: state.repeatMode != PlaybackRepeatMode.off,
              child: IconButton(
                tooltip: repeatLabel,
                onPressed: () {
                  unawaited(controller.cycleRepeatMode());
                },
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
        const SizedBox(height: VynlSpacing.lg),
        Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: VynlSpacing.xs,
            runSpacing: VynlSpacing.xs,
            children: <Widget>[
              TextButton.icon(
                onPressed: () => _showSpeedSheet(context, state.speed),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VynlSpacing.xs,
                  ),
                ),
                icon: const Icon(Icons.speed_rounded, size: 18),
                label: Text(
                  formatPlaybackSpeed(state.speed),
                  style: VynlTypography.tabular(textTheme.labelMedium),
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  unawaited(
                    showAddToPlaylistSheet(
                      context,
                      trackSourceKeys: <String>[track.id],
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VynlSpacing.xs,
                  ),
                ),
                icon: const Icon(Icons.playlist_add_rounded, size: 20),
                label: const Text('Playlist'),
              ),
              TextButton.icon(
                onPressed: () {
                  unawaited(
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => FullLyricsScreen(track: track),
                      ),
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VynlSpacing.xs,
                  ),
                ),
                icon: const Icon(Icons.lyrics_outlined, size: 20),
                label: Text('Lyrics', style: textTheme.labelMedium),
              ),
              TextButton.icon(
                onPressed: () {
                  unawaited(
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const EqualizerScreen(),
                      ),
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VynlSpacing.xs,
                  ),
                ),
                icon: const Icon(Icons.tune_rounded, size: 20),
                label: Text('Effects', style: textTheme.labelMedium),
              ),
              TextButton.icon(
                onPressed: () {
                  unawaited(showPlaybackQueueSheet(context));
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VynlSpacing.xs,
                  ),
                ),
                icon: const Icon(Icons.queue_music_rounded, size: 20),
                label: Text(
                  'Queue',
                  style: textTheme.labelMedium,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showSpeedSheet(
    BuildContext context,
    double currentSpeed,
  ) async {
    final controller = ref.read(playbackControllerProvider.notifier);
    final selected = await showModalBottomSheet<double>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) {
        final colors = sheetContext.vynlColors;
        final textTheme = Theme.of(sheetContext).textTheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            VynlSpacing.md,
            VynlSpacing.md,
            VynlSpacing.md,
            VynlSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('Playback speed', style: textTheme.titleMedium),
              const SizedBox(height: VynlSpacing.sm),
              Wrap(
                spacing: VynlSpacing.xs,
                runSpacing: VynlSpacing.xs,
                children: kPlaybackSpeedPresets.map((preset) {
                  final isSelected = (preset - currentSpeed).abs() < 0.01;
                  return ChoiceChip(
                    label: Text(
                      formatPlaybackSpeed(preset),
                      style: VynlTypography.tabular(
                        textTheme.labelMedium?.copyWith(
                          color:
                              isSelected ? colors.onAccent : colors.inkPrimary,
                        ),
                      ),
                    ),
                    selected: isSelected,
                    selectedColor: colors.accent,
                    onSelected: (_) => Navigator.of(sheetContext).pop(preset),
                  );
                }).toList(growable: false),
              ),
            ],
          ),
        );
      },
    );
    if (selected != null) {
      await controller.setSpeed(selected);
    }
  }
}
