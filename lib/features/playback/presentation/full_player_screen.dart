import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/artwork_palette.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_motion.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/effects/application/audio_effects_controller.dart';
import 'package:vynl/features/effects/presentation/equalizer_screen.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/lyrics/application/lyrics_controller.dart';
import 'package:vynl/features/lyrics/domain/lyrics_models.dart';
import 'package:vynl/features/lyrics/presentation/lyrics_screen.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/online/presentation/online_playlist_sheets.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/application/playback_enhancements.dart';
import 'package:vynl/features/playback/domain/audio_info.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/presentation/playback_tools_sheets.dart';
import 'package:vynl/features/playback/presentation/queue_sheet.dart';
import 'package:vynl/features/playback/presentation/smooth_progress.dart';
import 'package:vynl/features/playlists/presentation/playlist_picker_sheet.dart';
import 'package:vynl/features/settings/application/visual_preferences.dart';

/// Full-screen Soft Modern Obsidian Now Playing view with ambient artwork
/// glow, smooth Ticker scrubber, and real Audio Info sheet.
class FullPlayerScreen extends ConsumerWidget {
  const FullPlayerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(playbackControllerProvider);
    final disableBlur = ref.watch(
      visualAndScanPrefsProvider.select((p) => p.disableBlur),
    );
    final controller = ref.read(playbackControllerProvider.notifier);
    final track = state.track;
    final paletteAsync = ref.watch(
      artworkPaletteProvider(
        (
          artworkPath: track?.artworkPath,
          fallbackSeed: track != null ? '${track.album}|${track.artist}' : null,
        ),
      ),
    );
    final hasEmbeddedArt =
        track?.artworkPath != null && track!.artworkPath!.isNotEmpty;
    final palette = paletteAsync.value ??
        ArtworkPalette.fallbackFor(
          colors,
          seed: track != null ? '${track.album}|${track.artist}' : null,
          preferFixedAccent: hasEmbeddedArt,
        );

    return Scaffold(
      backgroundColor: colors.canvas,
      body: Stack(
        children: <Widget>[
          if (track != null && !state.isIdle && !disableBlur)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AmbientArtworkGlow(
                palette: palette,
                height: 460,
                intensity: 1.25,
              ),
            ),
          SafeArea(
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VynlSpacing.xs,
                  ),
                  child: Row(
                    children: <Widget>[
                      IconButton(
                        tooltip: 'Collapse player',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 28,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          track?.album.isNotEmpty == true
                              ? track!.album.toUpperCase()
                              : 'NOW PLAYING',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            letterSpacing: 1.4,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (state.hasTrack)
                        IconButton(
                          tooltip: 'Clear current track',
                          onPressed: () {
                            unawaited(controller.clearTrack());
                            Navigator.of(context).maybePop();
                          },
                          icon: const Icon(Icons.close_rounded),
                        )
                      else
                        const SizedBox(width: VynlSpacing.minTouchTarget),
                    ],
                  ),
                ),
                Expanded(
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
                                    'Choose a song from your library or search '
                                    'to start listening.',
                              ),
                            )
                          : _ActivePlayerBody(
                              state: state,
                              track: track,
                              palette: palette,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivePlayerBody extends StatelessWidget {
  const _ActivePlayerBody({
    required this.state,
    required this.track,
    required this.palette,
  });

  final PlaybackSessionState state;
  final TrackSummary track;
  final ArtworkPalette palette;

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
                  child: _ArtworkFrame(
                    track: track,
                    state: state,
                    palette: palette,
                  ),
                ),
              ),
            ),
            const SizedBox(width: VynlSpacing.xl),
            Expanded(
              child: _ControlsColumn(
                state: state,
                track: track,
                palette: palette,
              ),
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
              child: _ArtworkFrame(
                track: track,
                state: state,
                palette: palette,
              ),
            ),
          ),
          const SizedBox(height: VynlSpacing.lg),
          _ControlsColumn(state: state, track: track, palette: palette),
        ],
      ),
    );
  }
}

class _ArtworkFrame extends ConsumerStatefulWidget {
  const _ArtworkFrame({
    required this.track,
    required this.state,
    required this.palette,
  });

  final TrackSummary track;
  final PlaybackSessionState state;
  final ArtworkPalette palette;

  @override
  ConsumerState<_ArtworkFrame> createState() => _ArtworkFrameState();
}

class _ArtworkFrameState extends ConsumerState<_ArtworkFrame> {
  String? _seekFlash;
  Timer? _flashTimer;

  @override
  void dispose() {
    _flashTimer?.cancel();
    super.dispose();
  }

  void _showSeekFlash(String label) {
    _flashTimer?.cancel();
    setState(() => _seekFlash = label);
    _flashTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) {
        setState(() => _seekFlash = null);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final state = widget.state;
    final palette = widget.palette;
    final controller = ref.read(playbackControllerProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final hasArtwork =
        track.artworkPath != null && track.artworkPath!.isNotEmpty;

    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.maxWidth;
          return GestureDetector(
            onHorizontalDragEnd: (details) {
              final velocity = details.primaryVelocity ?? 0;
              if (velocity < -260 && state.hasNext) {
                unawaited(controller.skipToNext());
              } else if (velocity > 260 && state.hasPrevious) {
                unawaited(controller.skipToPrevious());
              }
            },
            onVerticalDragEnd: (details) {
              final velocity = details.primaryVelocity ?? 0;
              if (velocity > 420) {
                Navigator.of(context).maybePop();
              }
            },
            onDoubleTapDown: (details) {
              final isLeft = details.localPosition.dx < size / 2;
              final delta = Duration(seconds: isLeft ? -10 : 10);
              unawaited(controller.seekTo(state.position + delta));
              _showSeekFlash(isLeft ? '-10s' : '+10s');
            },
            child: AnimatedScale(
              scale: state.isPlaying || disableAnimations ? 1.0 : 0.94,
              duration: disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(
                        VynlSpacing.playerArtRadius,
                      ),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: palette.glowPrimary.withValues(
                            alpha: isDark ? 0.24 : 0.14,
                          ),
                          blurRadius: 36,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    child: Semantics(
                      label: hasArtwork
                          ? 'Track artwork for '
                              '${track.album.isNotEmpty ? track.album : track.title}'
                          : 'No embedded artwork',
                      child: Hero(
                        tag: 'vynl_active_artwork',
                        child: VynlArtwork(
                          artworkPath: track.artworkPath,
                          artworkUrl: track.artworkUri,
                          allowNetwork: ref.watch(
                            downloadsControllerProvider
                                .select((d) => d.hasNetwork),
                          ),
                          fallbackSeed: '${track.album}|${track.artist}',
                          size: size,
                          borderRadius: VynlSpacing.playerArtRadius,
                          useEmblemFallback: true,
                          isActive: state.isPlaying,
                        ),
                      ),
                    ),
                  ),
                  if (_seekFlash != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        _seekFlash!,
                        style: VynlTypography.tabular(
                          Theme.of(context).textTheme.titleMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ),
                ],
              ),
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
    required this.palette,
  });

  final PlaybackSessionState state;
  final TrackSummary track;
  final ArtworkPalette palette;

  @override
  ConsumerState<_ControlsColumn> createState() => _ControlsColumnState();
}

class _ControlsColumnState extends ConsumerState<_ControlsColumn> {
  double? _scrubMs;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final track = widget.track;
    final palette = widget.palette;
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final controller = ref.read(playbackControllerProvider.notifier);

    final isOnlineTrack =
        OnlineSourceConstants.isOnlineTrackUrl(track.streamUri);
    final onlineState = ref.watch(onlineControllerProvider);
    final rawOnlineId =
        track.id.startsWith('yt_') ? track.id.substring(3) : track.id;
    final onlineTrackModel = isOnlineTrack
        ? OnlineTrack(
            id: rawOnlineId,
            url: track.streamUri!,
            title: track.title,
            artist: track.artist,
            durationMs: track.duration.inMilliseconds,
            thumbnailUrl: track.artworkUri,
            localThumbPath: track.artworkPath,
          )
        : null;
    final isLiked = isOnlineTrack
        ? onlineState.likedTracksById.containsKey(rawOnlineId)
        : ref.watch(
            libraryControllerProvider.select(
              (lib) =>
                  lib.tracks.any((t) => t.sourceKey == track.id && t.isLiked),
            ),
          );
    final onlineStreamInfo =
        isOnlineTrack ? onlineState.streamInfoByTrackId[rawOnlineId] : null;
    final isSavedOffline = isOnlineTrack &&
        onlineState.completedDownloadsById.containsKey(rawOnlineId);
    final isSavingOffline =
        isOnlineTrack && onlineState.activeDownloadIds.contains(rawOnlineId);
    final audioInfoAsync = ref.watch(
      audioTechnicalInfoProvider(
        (
          id: track.id,
          contentUri: track.contentUri,
          filePath: track.filePath,
        ),
      ),
    );
    final localInfo = audioInfoAsync.value;
    final audioInfo = (localInfo != null && localInfo.compactBadge != null)
        ? localInfo
        : (onlineStreamInfo != null
            ? AudioTechnicalInfo(
                mimeType:
                    '${onlineStreamInfo.codec ?? ''} ${onlineStreamInfo.extension}'
                        .trim(),
                bitrateBps: onlineStreamInfo.bitrateKbps > 0
                    ? onlineStreamInfo.bitrateKbps * 1000
                    : null,
              )
            : localInfo);
    final qualityBadge = audioInfo?.compactBadge;
    final sleepTimer = ref.watch(sleepTimerProvider);

    final totalMs = track.duration.inMilliseconds;
    final sliderMax = totalMs > 0 ? totalMs.toDouble() : 1.0;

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
                      fontSize: 23,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.35,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    track.artist,
                    style: textTheme.titleSmall?.copyWith(
                      color: colors.inkSecondary,
                      fontWeight: FontWeight.w400,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      if (qualityBadge != null)
                        InkWell(
                          borderRadius:
                              BorderRadius.circular(VynlSpacing.pillRadius),
                          onTap: () => unawaited(
                            _showAudioInfoSheet(context, track, audioInfo!),
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceMuted,
                              borderRadius:
                                  BorderRadius.circular(VynlSpacing.pillRadius),
                              border: Border.all(color: colors.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  qualityBadge,
                                  style: VynlTypography.tabular(
                                    textTheme.labelSmall?.copyWith(
                                      color: colors.inkSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.info_outline_rounded,
                                  size: 13,
                                  color: colors.inkSecondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      InkWell(
                        borderRadius:
                            BorderRadius.circular(VynlSpacing.pillRadius),
                        onTap: () =>
                            unawaited(_showSpeedSheet(context, state.speed)),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceMuted,
                            borderRadius:
                                BorderRadius.circular(VynlSpacing.pillRadius),
                            border: Border.all(color: colors.border),
                          ),
                          child: Text(
                            formatPlaybackSpeed(state.speed),
                            style: VynlTypography.tabular(
                              textTheme.labelSmall?.copyWith(
                                color: colors.inkPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (state.hasAbLoop)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: palette.accent.withValues(alpha: 0.16),
                            borderRadius:
                                BorderRadius.circular(VynlSpacing.pillRadius),
                            border: Border.all(color: palette.accent),
                          ),
                          child: Text(
                            'A–B',
                            style: textTheme.labelSmall?.copyWith(
                              color: palette.accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (isOnlineTrack)
              IconButton(
                tooltip:
                    isSavedOffline ? 'Saved offline' : 'Make available offline',
                onPressed: isSavedOffline || isSavingOffline
                    ? null
                    : () {
                        final onlineTrack = OnlineTrack(
                          id: rawOnlineId,
                          url: track.streamUri!,
                          title: track.title,
                          artist: track.artist,
                          durationMs: track.duration.inMilliseconds,
                          thumbnailUrl: track.artworkUri,
                          localThumbPath: track.artworkPath,
                        );
                        unawaited(
                          ref
                              .read(onlineControllerProvider.notifier)
                              .downloadOnlineTrack(onlineTrack),
                        );
                      },
                icon: isSavingOffline
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.inkPrimary,
                        ),
                      )
                    : Icon(
                        isSavedOffline
                            ? Icons.offline_pin_rounded
                            : Icons.offline_pin_outlined,
                        color: isSavedOffline
                            ? palette.accent
                            : colors.inkSecondary,
                      ),
              ),
            IconButton(
              tooltip: 'A–B loop & bookmarks',
              onPressed: () => unawaited(
                showBookmarksAndLoopSheet(context, track: track),
              ),
              icon: Icon(
                state.hasAbLoop
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                color: state.hasAbLoop ? palette.accent : colors.inkSecondary,
              ),
            ),
            IconButton(
              tooltip: 'Add to playlist',
              onPressed: () {
                if (onlineTrackModel != null) {
                  unawaited(
                    showAddOnlineTrackToPlaylistSheet(
                      context,
                      track: onlineTrackModel,
                    ),
                  );
                } else {
                  unawaited(
                    showAddToPlaylistSheet(
                      context,
                      trackSourceKeys: <String>[track.id],
                    ),
                  );
                }
              },
              icon: Icon(
                Icons.playlist_add_rounded,
                color: colors.inkSecondary,
              ),
            ),
            IconButton(
              tooltip: isLiked ? 'Remove from Liked' : 'Add to Liked',
              onPressed: () {
                if (onlineTrackModel != null) {
                  unawaited(
                    ref
                        .read(onlineControllerProvider.notifier)
                        .toggleLikeTrack(onlineTrackModel),
                  );
                } else {
                  unawaited(
                    ref
                        .read(libraryControllerProvider.notifier)
                        .setTrackLikedByKey(track.id, isLiked: !isLiked),
                  );
                }
              },
              icon: Icon(
                isLiked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: isLiked ? palette.accent : colors.inkSecondary,
              ),
            ),
          ],
        ),
        if (isOnlineTrack && onlineState.errorMessage != null) ...<Widget>[
          const SizedBox(height: VynlSpacing.sm),
          VynlSurfacePanel(
            child: Row(
              children: <Widget>[
                Icon(Icons.error_outline_rounded,
                    color: colors.error, size: 18),
                const SizedBox(width: VynlSpacing.xs),
                Expanded(
                  child: Text(
                    onlineState.errorMessage!,
                    style: textTheme.bodySmall?.copyWith(color: colors.error),
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss',
                  onPressed: () => ref
                      .read(onlineControllerProvider.notifier)
                      .clearErrorMessage(),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
          ),
        ],
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: (state.hasError && state.errorMessage != null)
              ? Padding(
                  padding: const EdgeInsets.only(top: VynlSpacing.sm),
                  child: VynlSurfacePanel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: VynlSpacing.sm,
                      vertical: VynlSpacing.xs,
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          Icons.error_outline_rounded,
                          color: colors.error,
                          size: 18,
                        ),
                        const SizedBox(width: VynlSpacing.xs),
                        Expanded(
                          child: Text(
                            state.errorMessage!,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall
                                ?.copyWith(color: colors.error),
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
                )
              : const SizedBox.shrink(),
        ),
        const SizedBox(height: VynlSpacing.md),
        _MiniLyricPreview(track: track, position: state.position),
        SmoothPlaybackPosition(
          trackId: track.id,
          anchorPosition: state.position,
          totalDuration: track.duration,
          isPlaying: state.isPlaying,
          speed: state.speed,
          builder: (context, smoothPos, fraction) {
            final displayMs = totalMs > 0
                ? (_scrubMs ?? smoothPos.inMilliseconds.toDouble())
                    .clamp(0.0, sliderMax)
                : 0.0;
            final displayPosition = Duration(milliseconds: displayMs.round());

            return Column(
              children: <Widget>[
                Semantics(
                  label: 'Playback position, '
                      '${formatPlaybackDuration(displayPosition)} '
                      'of ${formatPlaybackDuration(track.duration)}',
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      activeTrackColor: colors.inkPrimary,
                      inactiveTrackColor: colors.surfaceMuted,
                      thumbColor: colors.inkPrimary,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 6.5),
                      overlayShape:
                          const RoundSliderOverlayShape(overlayRadius: 16),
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
              ],
            );
          },
        ),
        const SizedBox(height: VynlSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Semantics(
              selected: state.isShuffleEnabled,
              child: VynlPressScale(
                pressedScale: 0.88,
                child: IconButton(
                  tooltip:
                      state.isShuffleEnabled ? 'Shuffle on' : 'Shuffle off',
                  onPressed: () {
                    unawaited(controller.toggleShuffle());
                  },
                  icon: AnimatedScale(
                    scale: state.isShuffleEnabled ? 1.12 : 1.0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    curve: Curves.easeOutBack,
                    child: Icon(
                      Icons.shuffle_rounded,
                      color: state.isShuffleEnabled
                          ? palette.accent
                          : colors.inkSecondary,
                    ),
                  ),
                ),
              ),
            ),
            VynlPressScale(
              enabled: state.hasPrevious,
              pressedScale: 0.88,
              child: IconButton(
                tooltip: 'Previous track',
                onPressed: state.hasPrevious
                    ? () {
                        unawaited(controller.skipToPrevious());
                      }
                    : null,
                icon: const Icon(Icons.skip_previous_rounded, size: 34),
              ),
            ),
            SizedBox(
              width: 68,
              height: 68,
              child: VynlPressScale(
                enabled: !state.isLoading,
                pressedScale: 0.92,
                child: Tooltip(
                  message: playLabel,
                  child: FilledButton(
                    onPressed: state.isLoading
                        ? null
                        : () {
                            unawaited(controller.togglePlayPause());
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.inkPrimary,
                      foregroundColor: colors.canvas,
                      padding: EdgeInsets.zero,
                      shape: const CircleBorder(),
                    ),
                    child: state.isLoading
                        ? SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: colors.canvas,
                            ),
                          )
                        : VynlAnimatedIcon(
                            icon: playIcon,
                            size: 36,
                            color: colors.canvas,
                            semanticLabel: playLabel,
                          ),
                  ),
                ),
              ),
            ),
            VynlPressScale(
              enabled: state.hasNext,
              pressedScale: 0.88,
              child: IconButton(
                tooltip: 'Next track',
                onPressed: state.hasNext
                    ? () {
                        unawaited(controller.skipToNext());
                      }
                    : null,
                icon: const Icon(Icons.skip_next_rounded, size: 34),
              ),
            ),
            Semantics(
              selected: state.repeatMode != PlaybackRepeatMode.off,
              child: VynlPressScale(
                pressedScale: 0.88,
                child: IconButton(
                  tooltip: repeatLabel,
                  onPressed: () {
                    unawaited(controller.cycleRepeatMode());
                  },
                  icon: VynlAnimatedIcon(
                    icon: repeatIcon,
                    color: state.repeatMode != PlaybackRepeatMode.off
                        ? palette.accent
                        : colors.inkSecondary,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: VynlSpacing.lg),
        Row(
          children: <Widget>[
            Expanded(
              child: _UtilityPillButton(
                icon: Icons.lyrics_outlined,
                label: 'Lyrics',
                onTap: () {
                  unawaited(
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => FullLyricsScreen(track: track),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: VynlSpacing.xs),
            Expanded(
              child: _UtilityPillButton(
                icon: Icons.tune_rounded,
                label: 'EQ',
                onTap: () {
                  unawaited(
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const EqualizerScreen(),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: VynlSpacing.xs),
            Expanded(
              child: _UtilityPillButton(
                icon: sleepTimer.isActive
                    ? Icons.bedtime_rounded
                    : Icons.bedtime_outlined,
                label: sleepTimer.shortLabel,
                onTap: () => unawaited(showSleepTimerSheet(context)),
              ),
            ),
            const SizedBox(width: VynlSpacing.xs),
            Expanded(
              child: _UtilityPillButton(
                icon: Icons.queue_music_rounded,
                label: 'Queue',
                onTap: () => unawaited(showPlaybackQueueSheet(context)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _showAudioInfoSheet(
    BuildContext context,
    TrackSummary track,
    AudioTechnicalInfo info,
  ) async {
    final effects = ref.read(audioEffectsControllerProvider);
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) {
        final textTheme = Theme.of(sheetContext).textTheme;
        final rows = <(String, String)>[
          if (info.codecLabel != null) ('Format', info.codecLabel!),
          if (info.formattedBitrate != null)
            ('Bitrate', info.formattedBitrate!),
          if (info.sampleRateHz != null && info.sampleRateHz! > 0)
            (
              'Sample rate',
              '${(info.sampleRateHz! / 1000).toStringAsFixed(1)} kHz',
            ),
          if (info.bitsPerSample != null && info.bitsPerSample! > 0)
            ('Bit depth', '${info.bitsPerSample}-bit'),
          if (info.formattedChannels != null)
            ('Channels', info.formattedChannels!),
          if (info.fileSizeBytes != null && info.fileSizeBytes! > 0)
            ('File size', formatStorageBytes(info.fileSizeBytes!)),
          ('Output device', effects.capabilities.activeDevice.label),
          if (effects.capabilities.activeDevice.productName != null)
            ('Device name', effects.capabilities.activeDevice.productName!),
          if (effects.capabilities.activeDevice.encodingHint != null ||
              effects.capabilities.activeDevice.sampleRateHint != null)
            (
              'Output capability',
              <String>[
                if (effects.capabilities.activeDevice.encodingHint != null)
                  effects.capabilities.activeDevice.encodingHint!,
                if (effects.capabilities.activeDevice.sampleRateHint != null)
                  effects.capabilities.activeDevice.sampleRateHint!,
              ].join(' · '),
            ),
          (
            'Equalizer',
            effects.activeProfile.enabled ? 'Active' : 'Off',
          ),
          if (info.filePath != null && info.filePath!.isNotEmpty)
            ('File path', info.filePath!),
        ];

        return SingleChildScrollView(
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
              Text('Audio info', style: textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(
                '${track.title} · ${track.artist}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: VynlSpacing.md),
              VynlSurfacePanel(
                child: Column(
                  children: <Widget>[
                    for (var i = 0; i < rows.length; i++) ...<Widget>[
                      if (i > 0) const Divider(),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: VynlSpacing.xs,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            SizedBox(
                              width: 108,
                              child: Text(
                                rows[i].$1,
                                style: textTheme.labelMedium,
                              ),
                            ),
                            const SizedBox(width: VynlSpacing.sm),
                            Expanded(
                              child: Text(
                                rows[i].$2,
                                textAlign: TextAlign.end,
                                style: VynlTypography.tabular(
                                  textTheme.bodySmall?.copyWith(
                                    color: sheetContext.vynlColors.inkPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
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
                          color: isSelected ? colors.canvas : colors.inkPrimary,
                        ),
                      ),
                    ),
                    selected: isSelected,
                    selectedColor: colors.inkPrimary,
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

class _MiniLyricPreview extends ConsumerWidget {
  const _MiniLyricPreview({
    required this.track,
    required this.position,
  });

  final TrackSummary track;
  final Duration position;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lyrics = ref.watch(lyricsControllerProvider);
    final doc = lyrics.document;
    if (lyrics.activeTrackKey != track.id || doc == null || !doc.hasSynced) {
      return const SizedBox.shrink();
    }
    final lines = doc.parsedLines;
    if (lines.isEmpty) {
      return const SizedBox.shrink();
    }
    final activeIdx = LrcParser.findActiveLineIndex(
      lines,
      position,
      offsetMs: doc.offsetMs,
    );
    if (activeIdx < 0 || activeIdx >= lines.length) {
      return const SizedBox.shrink();
    }
    final text = lines[activeIdx].text.trim();
    if (text.isEmpty) {
      return const SizedBox.shrink();
    }
    final colors = context.vynlColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: VynlSpacing.xs),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          unawaited(
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FullLyricsScreen(track: track),
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.inkPrimary.withValues(alpha: 0.88),
                  fontWeight: FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }
}

class _UtilityPillButton extends StatelessWidget {
  const _UtilityPillButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: colors.surface,
      shape: StadiumBorder(side: BorderSide(color: colors.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: VynlSpacing.minTouchTarget,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(icon, size: 15, color: colors.inkPrimary),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: colors.inkPrimary,
                      fontWeight: FontWeight.w500,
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
}
