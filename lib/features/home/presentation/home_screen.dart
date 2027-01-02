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
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_wordmark.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/library_track_tile.dart';
import 'package:vynl/features/library/presentation/track_actions_sheet.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/online/presentation/online_artist_screen.dart';
import 'package:vynl/features/online/presentation/online_playlist_screen.dart';
import 'package:vynl/features/online/presentation/online_playlist_sheets.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playlists/application/playlists_controller.dart';
import 'package:vynl/features/playlists/domain/playlist_models.dart';
import 'package:vynl/features/playlists/presentation/playlist_artwork.dart';
import 'package:vynl/features/playlists/presentation/playlist_detail_screen.dart';
import 'package:vynl/features/settings/application/visual_preferences.dart';
import 'package:vynl/features/settings/presentation/profile_summary_sheet.dart';
import 'package:vynl/features/shell/domain/vynl_tab.dart';
import 'package:vynl/features/updates/presentation/update_sheets.dart';

/// Soft Modern Obsidian personal listening hub with Option A Continue listening
/// handoff (no Songs/Albums/Playlists/Liked grid — those live in Library).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    required this.onSelectTab,
    super.key,
  });

  final ValueChanged<VynlTab> onSelectTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final activeTrack = ref.watch(
      playbackControllerProvider.select((s) => s.track),
    );
    final shouldShowMiniPlayer = ref.watch(
      playbackControllerProvider.select((s) => s.shouldShowMiniPlayer),
    );
    final shouldShowContinueListening = ref.watch(
      playbackControllerProvider.select((s) => s.shouldShowContinueListening),
    );
    final showContinuePref = ref.watch(showContinueListeningProvider);
    final disableBlur = ref.watch(
      visualAndScanPrefsProvider.select((p) => p.disableBlur),
    );
    final hiddenSections = ref.watch(homeHiddenSectionsProvider);
    final offlineMode = ref.watch(
      downloadsControllerProvider.select((s) => s.offlineMode),
    );
    final hasNetwork = ref.watch(
      downloadsControllerProvider.select((s) => s.hasNetwork),
    );
    final onlineState = ref.watch(onlineControllerProvider);
    final onlineCtrl = ref.read(onlineControllerProvider.notifier);
    final library = ref.watch(libraryControllerProvider);
    final libraryController = ref.read(libraryControllerProvider.notifier);
    final playlistsState = ref.watch(playlistsControllerProvider);
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );
    final showContinueCard = showContinuePref && shouldShowContinueListening;
    final pinned = playlistsState.pinnedPlaylists;
    final recentlyPlayed = playlistsState.recentlyPlayed;

    final paletteAsync = ref.watch(
      artworkPaletteProvider(
        (
          artworkPath: activeTrack?.artworkPath,
          fallbackSeed: activeTrack != null
              ? '${activeTrack.album}|${activeTrack.artist}'
              : null,
        ),
      ),
    );
    final hasEmbeddedArt = activeTrack?.artworkPath != null &&
        activeTrack!.artworkPath!.isNotEmpty;
    final palette = paletteAsync.value ??
        ArtworkPalette.fallbackFor(
          colors,
          seed: activeTrack != null
              ? '${activeTrack.album}|${activeTrack.artist}'
              : null,
          preferFixedAccent: hasEmbeddedArt,
        );

    final bottomDockClearance = shouldShowMiniPlayer ? 152.0 : 96.0;

    return Scaffold(
      backgroundColor: colors.canvas,
      body: Stack(
        children: <Widget>[
          if (activeTrack != null && !disableBlur)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AmbientArtworkGlow(
                palette: palette,
                height: 340,
                intensity: 1.05,
              ),
            ),
          SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: VynlSpacing.maxContentWidth,
                ),
                child: ListView(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    horizontalPadding,
                    VynlSpacing.xs,
                    horizontalPadding,
                    bottomDockClearance,
                  ),
                  children: <Widget>[
                    const Row(
                      children: <Widget>[
                        VynlWordmark(height: 24),
                        Spacer(),
                        ProfileSettingsButton(),
                      ],
                    ),
                    const SizedBox(height: VynlSpacing.sm),
                    const AnnouncementAndUpdateBanner(),
                    // Option A handoff: collapses smoothly out the moment
                    // playback starts in this session and the mini-player slides in.
                    AnimatedSize(
                      duration: disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: AnimatedOpacity(
                        opacity: showContinueCard ? 1.0 : 0.0,
                        duration: disableAnimations
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        child: showContinueCard && activeTrack != null
                            ? Padding(
                                padding: const EdgeInsets.only(
                                  bottom: VynlSpacing.lg,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    const VynlSectionHeader(
                                      title: 'Continue listening',
                                    ),
                                    const SizedBox(height: VynlSpacing.xs),
                                    RepaintBoundary(
                                      child: _ContinueListeningPanel(
                                        playback: ref.watch(
                                          playbackControllerProvider,
                                        ),
                                        track: activeTrack,
                                        palette: palette,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                    if (!offlineMode) ...<Widget>[
                      if (onlineState.isBackedOff &&
                          onlineState.backoffMessage != null) ...<Widget>[
                        _OnlineBackoffBanner(
                          message: onlineState.backoffMessage!,
                          onRetry: () =>
                              unawaited(onlineCtrl.clearBackoffAndRetry()),
                        ),
                        const SizedBox(height: VynlSpacing.md),
                      ],
                      if (onlineState.errorMessage != null &&
                          !onlineState.isBackedOff) ...<Widget>[
                        _OnlineBackoffBanner(
                          message: onlineState.errorMessage!,
                          actionLabel: 'Dismiss',
                          onRetry: onlineCtrl.clearErrorMessage,
                        ),
                        const SizedBox(height: VynlSpacing.md),
                      ],
                      if (onlineState
                          .recommendations.playlists.isNotEmpty) ...<Widget>[
                        const VynlSectionHeader(title: 'Recommended playlists'),
                        const SizedBox(height: VynlSpacing.xs),
                        _RecommendedPlaylistsShelf(
                          playlists: onlineState.recommendations.playlists,
                          allowNetwork: hasNetwork,
                        ),
                        const SizedBox(height: VynlSpacing.lg),
                      ],
                      if (onlineState
                          .recommendations.songs.isNotEmpty) ...<Widget>[
                        VynlSectionHeader(
                          title: 'Recommended for you',
                          trailing:
                              onlineState.recommendations.seedLabel != null
                                  ? Text(
                                      onlineState.recommendations.seedLabel!,
                                      style: textTheme.labelSmall?.copyWith(
                                        color: colors.inkSecondary,
                                      ),
                                    )
                                  : null,
                        ),
                        const SizedBox(height: VynlSpacing.xxs),
                        _RecommendedSongsList(
                          songs: onlineState.recommendations.songs,
                          activeTrackId:
                              shouldShowMiniPlayer ? activeTrack?.id : null,
                          allowNetwork: hasNetwork,
                        ),
                        const SizedBox(height: VynlSpacing.lg),
                      ],
                    ],
                    if (library.totalTrackCount > 0) ...<Widget>[
                      if (pinned.isNotEmpty &&
                          !hiddenSections.contains(
                            VynlHomeSection.pinnedPlaylists.id,
                          )) ...<Widget>[
                        const VynlSectionHeader(title: 'Pinned playlists'),
                        const SizedBox(height: VynlSpacing.xs),
                        _PinnedPlaylistsShelf(playlists: pinned),
                        const SizedBox(height: VynlSpacing.lg),
                      ],
                      if (recentlyPlayed.isNotEmpty &&
                          !hiddenSections.contains(
                            VynlHomeSection.recentlyPlayed.id,
                          )) ...<Widget>[
                        const VynlSectionHeader(title: 'Recently played'),
                        const SizedBox(height: VynlSpacing.xs),
                        _RecentlyPlayedList(
                          entries: recentlyPlayed,
                          activeTrackId:
                              shouldShowMiniPlayer ? activeTrack?.id : null,
                          onMorePressed: (track) {
                            unawaited(
                              showTrackActionsSheet(
                                context,
                                track: track,
                                onToggleLike: () =>
                                    libraryController.toggleTrackLiked(track),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: VynlSpacing.lg),
                      ],
                      if (offlineMode &&
                          library.recentTracks.isNotEmpty &&
                          !hiddenSections.contains(
                            VynlHomeSection.recentlyAdded.id,
                          )) ...<Widget>[
                        VynlSectionHeader(
                          title: 'Recently added',
                          trailing: TextButton(
                            onPressed: () {
                              libraryController
                                  .setSection(LibrarySection.songs);
                              onSelectTab(VynlTab.library);
                            },
                            child: Text(
                              'See all',
                              style: textTheme.labelMedium?.copyWith(
                                color: colors.inkSecondary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: VynlSpacing.xxs),
                        Column(
                          children: <Widget>[
                            for (var i = 0;
                                i < library.recentTracks.length && i < 6;
                                i++)
                              LibraryTrackTile(
                                track: library.recentTracks[i],
                                isSelected: shouldShowMiniPlayer &&
                                    library.recentTracks[i].sourceKey ==
                                        activeTrack?.id,
                                onTap: () {
                                  unawaited(
                                    ref
                                        .read(
                                          playbackControllerProvider.notifier,
                                        )
                                        .playQueue(
                                          library.recentTracks
                                              .map((t) => t.toTrackSummary())
                                              .toList(growable: false),
                                          initialIndex: i,
                                        ),
                                  );
                                },
                                onMorePressed: () {
                                  final track = library.recentTracks[i];
                                  unawaited(
                                    showTrackActionsSheet(
                                      context,
                                      track: track,
                                      onToggleLike: () => libraryController
                                          .toggleTrackLiked(track),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ],
                    ] else if (offlineMode ||
                        onlineState.recommendations.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: VynlSpacing.xl),
                        child: VynlEmptyState(
                          icon: Icons.album_outlined,
                          title: 'Your library is empty',
                          message:
                              'Scan your device audio files in Library to start '
                              'listening.',
                          action: FilledButton.icon(
                            onPressed: () => onSelectTab(VynlTab.library),
                            icon: const Icon(Icons.library_music_outlined),
                            label: const Text('Browse Library'),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PinnedPlaylistsShelf extends StatelessWidget {
  const _PinnedPlaylistsShelf({required this.playlists});

  final List<PlaylistSummary> playlists;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      height: 164,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: playlists.length,
        separatorBuilder: (context, index) =>
            const SizedBox(width: VynlSpacing.sm),
        itemBuilder: (context, index) {
          final playlist = playlists[index];
          return InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PlaylistDetailScreen(playlistId: playlist.id),
                ),
              );
            },
            child: SizedBox(
              width: 116,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  PlaylistArtwork(
                    customArtworkPath: playlist.artworkPath,
                    previewArtPaths: playlist.previewArtPaths,
                    size: 116,
                    borderRadius: 14,
                  ),
                  const SizedBox(height: VynlSpacing.xs),
                  Text(
                    playlist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${playlist.trackCount} '
                    '${playlist.trackCount == 1 ? 'song' : 'songs'}',
                    style: VynlTypography.tabular(textTheme.labelSmall),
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

class _RecentlyPlayedList extends ConsumerWidget {
  const _RecentlyPlayedList({
    required this.entries,
    required this.activeTrackId,
    required this.onMorePressed,
  });

  final List<ListeningHistoryEntry> entries;
  final String? activeTrackId;
  final ValueChanged<LibraryTrack> onMorePressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = entries.take(5).toList(growable: false);
    final summaries = visible
        .map((entry) => entry.track.toTrackSummary())
        .toList(growable: false);

    return Column(
      children: <Widget>[
        for (var i = 0; i < visible.length; i++)
          LibraryTrackTile(
            track: visible[i].track,
            isSelected: visible[i].track.sourceKey == activeTrackId,
            onTap: () {
              unawaited(
                ref
                    .read(playbackControllerProvider.notifier)
                    .playQueue(summaries, initialIndex: i),
              );
            },
            onMorePressed: () => onMorePressed(visible[i].track),
          ),
      ],
    );
  }
}

class _ContinueListeningPanel extends ConsumerWidget {
  const _ContinueListeningPanel({
    required this.playback,
    required this.track,
    required this.palette,
  });

  final PlaybackSessionState playback;
  final TrackSummary track;
  final ArtworkPalette palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final controller = ref.read(playbackControllerProvider.notifier);
    final remaining = track.duration - playback.position;
    final metaText = remaining > const Duration(seconds: 5)
        ? '${formatPlaybackDuration(remaining)} left'
        : '${formatPlaybackDuration(playback.position)} / '
            '${formatPlaybackDuration(track.duration)}';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : colors.surface,
        borderRadius: BorderRadius.circular(VynlSpacing.heroRadius),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.10) : colors.border,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: palette.glowPrimary.withValues(alpha: isDark ? 0.16 : 0.08),
            blurRadius: 28,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(VynlSpacing.heroRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            unawaited(controller.togglePlayPause());
          },
          child: Padding(
            padding: const EdgeInsets.all(VynlSpacing.sm + 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    VynlArtwork(
                      artworkPath: track.artworkPath,
                      fallbackSeed: '${track.album}|${track.artist}',
                      size: 58,
                      borderRadius: 12,
                    ),
                    const SizedBox(width: VynlSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${track.artist} · $metaText',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: VynlTypography.tabular(textTheme.bodySmall),
                          ),
                          const SizedBox(height: VynlSpacing.xs),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: SizedBox(
                              height: 3,
                              width: double.infinity,
                              child: ColoredBox(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.10)
                                    : colors.surfaceMuted,
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: FractionallySizedBox(
                                    widthFactor: playback.progressFraction,
                                    child: ColoredBox(
                                      color: palette.accent,
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: VynlSpacing.xs),
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: VynlPressScale(
                        child: Tooltip(
                          message: 'Resume ${track.title}',
                          child: FilledButton(
                            onPressed: () {
                              unawaited(controller.togglePlayPause());
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: colors.inkPrimary,
                              foregroundColor: colors.canvas,
                              padding: EdgeInsets.zero,
                              shape: const CircleBorder(),
                            ),
                            child:
                                const Icon(Icons.play_arrow_rounded, size: 24),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Dismiss continue listening',
                      onPressed: controller.dismissContinueListening,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: colors.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OnlineBackoffBanner extends StatelessWidget {
  const _OnlineBackoffBanner({
    required this.message,
    required this.onRetry,
    this.actionLabel = 'Retry',
  });

  final String message;
  final VoidCallback onRetry;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(VynlSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(VynlSpacing.panelRadius),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.cloud_off_rounded, size: 18, color: colors.accent),
          const SizedBox(width: VynlSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: textTheme.bodySmall?.copyWith(color: colors.inkPrimary),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}

class _RecommendedPlaylistsShelf extends StatelessWidget {
  const _RecommendedPlaylistsShelf({
    required this.playlists,
    required this.allowNetwork,
  });

  final List<OnlinePlaylist> playlists;
  final bool allowNetwork;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      height: 164,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: playlists.length,
        separatorBuilder: (context, index) =>
            const SizedBox(width: VynlSpacing.sm),
        itemBuilder: (context, index) {
          final playlist = playlists[index];
          return InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => OnlinePlaylistScreen(playlist: playlist),
                ),
              );
            },
            child: SizedBox(
              width: 116,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  VynlArtwork(
                    artworkPath: playlist.localThumbPath,
                    artworkUrl: playlist.thumbnailUrl,
                    allowNetwork: allowNetwork,
                    fallbackSeed: '${playlist.title}|${playlist.uploader}',
                    size: 116,
                    borderRadius: 14,
                  ),
                  const SizedBox(height: VynlSpacing.xs),
                  Text(
                    playlist.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    playlist.uploader,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall,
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

class _RecommendedSongsList extends ConsumerWidget {
  const _RecommendedSongsList({
    required this.songs,
    required this.activeTrackId,
    required this.allowNetwork,
  });

  final List<OnlineTrack> songs;
  final String? activeTrackId;
  final bool allowNetwork;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final onlineState = ref.watch(onlineControllerProvider);
    final onlineCtrl = ref.read(onlineControllerProvider.notifier);
    final visible = songs.take(6).toList(growable: false);
    final queue = visible
        .map(
          (t) => t.toTrackSummary(
            localFilePath: onlineCtrl.localFilePathForUrl(t.url),
          ),
        )
        .toList(growable: false);

    return Column(
      children: <Widget>[
        for (var i = 0; i < visible.length; i++)
          Builder(
            builder: (_) {
              final track = visible[i];
              final isActive = 'yt_${track.id}' == activeTrackId;
              final isSaved =
                  onlineState.completedDownloadsById.containsKey(track.id);
              final isSaving = onlineState.activeDownloadIds.contains(track.id);
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  unawaited(
                    ref
                        .read(playbackControllerProvider.notifier)
                        .playQueue(queue, initialIndex: i),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: VynlSpacing.xs,
                  ),
                  child: Row(
                    children: <Widget>[
                      VynlArtwork(
                        artworkPath: track.localThumbPath,
                        artworkUrl: track.thumbnailUrl,
                        allowNetwork: allowNetwork,
                        fallbackSeed: '${track.title}|${track.artist}',
                        size: 46,
                        borderRadius: 10,
                        isActive: isActive,
                      ),
                      const SizedBox(width: VynlSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodyMedium?.copyWith(
                                fontWeight: isActive
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: isActive
                                    ? colors.accent
                                    : colors.inkPrimary,
                              ),
                            ),
                            Text(
                              track.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (track.durationMs > 0)
                        Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: Text(
                            formatPlaybackDuration(
                              Duration(milliseconds: track.durationMs),
                            ),
                            style: VynlTypography.tabular(textTheme.labelSmall),
                          ),
                        ),
                      if (isSaving)
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      else
                        PopupMenuButton<String>(
                          tooltip: 'More options',
                          onSelected: (value) {
                            final summary = queue[i];
                            final playbackCtrl =
                                ref.read(playbackControllerProvider.notifier);
                            if (value == 'next') {
                              unawaited(
                                playbackCtrl.playNext(<TrackSummary>[summary]),
                              );
                            } else if (value == 'queue') {
                              unawaited(
                                playbackCtrl.addToQueue(
                                  <TrackSummary>[summary],
                                ),
                              );
                            } else if (value == 'offline') {
                              unawaited(onlineCtrl.downloadOnlineTrack(track));
                            } else if (value == 'like') {
                              unawaited(onlineCtrl.toggleLikeTrack(track));
                            } else if (value == 'playlist') {
                              unawaited(
                                showAddOnlineTrackToPlaylistSheet(
                                  context,
                                  track: track,
                                ),
                              );
                            } else if (value == 'artist' &&
                                track.artistUrl != null) {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => OnlineArtistScreen(
                                    artistUrl: track.artistUrl!,
                                    artistName: track.artist,
                                    initialThumbnailUrl: track.thumbnailUrl,
                                  ),
                                ),
                              );
                            }
                          },
                          itemBuilder: (_) => <PopupMenuEntry<String>>[
                            const PopupMenuItem<String>(
                              value: 'next',
                              child: Text('Play next'),
                            ),
                            const PopupMenuItem<String>(
                              value: 'queue',
                              child: Text('Add to queue'),
                            ),
                            PopupMenuItem<String>(
                              value: 'like',
                              child: Text(
                                onlineCtrl.isTrackLiked(track.id)
                                    ? 'Remove from Liked'
                                    : 'Add to Liked',
                              ),
                            ),
                            const PopupMenuItem<String>(
                              value: 'playlist',
                              child: Text('Add to playlist'),
                            ),
                            if (track.artistUrl != null &&
                                track.artistUrl!.isNotEmpty)
                              const PopupMenuItem<String>(
                                value: 'artist',
                                child: Text('View artist'),
                              ),
                            PopupMenuItem<String>(
                              value: 'offline',
                              enabled: !isSaved,
                              child: Text(
                                isSaved
                                    ? 'Saved offline'
                                    : 'Make available offline',
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
