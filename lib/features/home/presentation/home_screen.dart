import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_emblem.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/library_track_tile.dart';
import 'package:vynl/features/library/presentation/track_actions_sheet.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/presentation/full_player_screen.dart';
import 'package:vynl/features/playlists/application/playlists_controller.dart';
import 'package:vynl/features/playlists/domain/playlist_models.dart';
import 'package:vynl/features/playlists/presentation/playlist_artwork.dart';
import 'package:vynl/features/playlists/presentation/playlist_detail_screen.dart';
import 'package:vynl/features/settings/presentation/profile_summary_sheet.dart';
import 'package:vynl/features/shell/domain/vynl_tab.dart';

/// Flagship personal listening hub displaying real library & activity data.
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
    final playback = ref.watch(playbackControllerProvider);
    final library = ref.watch(libraryControllerProvider);
    final libraryController = ref.read(libraryControllerProvider.notifier);
    final playlistsState = ref.watch(playlistsControllerProvider);
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );
    final restoredTrack = playback.track;
    final pinned = playlistsState.pinnedPlaylists;
    final recentlyPlayed = playlistsState.recentlyPlayed;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const VynlEmblem(size: 24, semanticLabel: null),
            const SizedBox(width: VynlSpacing.xs),
            Text(
              AppInfo.appName,
              style: textTheme.titleLarge?.copyWith(letterSpacing: -0.4),
            ),
          ],
        ),
        actions: const <Widget>[
          ProfileSettingsButton(),
          SizedBox(width: VynlSpacing.xs),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: VynlSpacing.maxContentWidth,
            ),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                VynlSpacing.xs,
                horizontalPadding,
                VynlSpacing.lg,
              ),
              children: <Widget>[
                if (restoredTrack != null && !playback.isIdle) ...<Widget>[
                  const VynlSectionHeader(title: 'Continue listening'),
                  const SizedBox(height: VynlSpacing.xs),
                  RepaintBoundary(
                    child: _ContinueListeningPanel(
                      playback: playback,
                      track: restoredTrack,
                    ),
                  ),
                  const SizedBox(height: VynlSpacing.lg),
                ],
                if (library.totalTrackCount > 0) ...<Widget>[
                  _LibrarySummaryGrid(
                    library: library,
                    colors: colors,
                    onOpenSection: (section) {
                      libraryController.setSection(section);
                      onSelectTab(VynlTab.library);
                    },
                  ),
                  if (pinned.isNotEmpty) ...<Widget>[
                    const SizedBox(height: VynlSpacing.lg),
                    const VynlSectionHeader(title: 'Pinned playlists'),
                    const SizedBox(height: VynlSpacing.xs),
                    _PinnedPlaylistsShelf(playlists: pinned),
                  ],
                  if (recentlyPlayed.isNotEmpty) ...<Widget>[
                    const SizedBox(height: VynlSpacing.lg),
                    const VynlSectionHeader(title: 'Recently played'),
                    const SizedBox(height: VynlSpacing.xs),
                    _RecentlyPlayedShelf(
                      entries: recentlyPlayed,
                      activeTrackId: restoredTrack?.id,
                    ),
                  ],
                  if (library.recentTracks.isNotEmpty) ...<Widget>[
                    const SizedBox(height: VynlSpacing.lg),
                    VynlSectionHeader(
                      title: 'Recently added',
                      trailing: TextButton(
                        onPressed: () {
                          libraryController.setSection(LibrarySection.songs);
                          onSelectTab(VynlTab.library);
                        },
                        child: const Text('See all'),
                      ),
                    ),
                    const SizedBox(height: VynlSpacing.xxs),
                    VynlSurfacePanel(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: <Widget>[
                          for (var i = 0;
                              i < library.recentTracks.length && i < 6;
                              i++) ...<Widget>[
                            if (i > 0) const Divider(),
                            LibraryTrackTile(
                              track: library.recentTracks[i],
                              isSelected: library.recentTracks[i].sourceKey ==
                                  restoredTrack?.id,
                              onTap: () {
                                unawaited(
                                  ref
                                      .read(playbackControllerProvider.notifier)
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
                                    onToggleLike: () =>
                                        libraryController.toggleTrackLiked(
                                      track,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ] else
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
    );
  }
}

class _LibrarySummaryGrid extends StatelessWidget {
  const _LibrarySummaryGrid({
    required this.library,
    required this.colors,
    required this.onOpenSection,
  });

  final LibraryState library;
  final VynlColors colors;
  final ValueChanged<LibrarySection> onOpenSection;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final items = <(String, int, IconData, LibrarySection)>[
      (
        'Songs',
        library.totalTrackCount,
        Icons.music_note_rounded,
        LibrarySection.songs,
      ),
      (
        'Albums',
        library.albums.length,
        Icons.album_outlined,
        LibrarySection.albums,
      ),
      (
        'Artists',
        library.artists.length,
        Icons.person_outline_rounded,
        LibrarySection.artists,
      ),
      (
        'Liked',
        library.likedCount,
        Icons.favorite_rounded,
        LibrarySection.liked,
      ),
    ];

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: VynlSpacing.xs,
      mainAxisSpacing: VynlSpacing.xs,
      childAspectRatio: 2.5,
      children: items
          .map(
            (entry) => VynlSurfacePanel(
              padding: EdgeInsets.zero,
              child: InkWell(
                onTap: () => onOpenSection(entry.$4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VynlSpacing.md,
                    vertical: VynlSpacing.xs,
                  ),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: colors.surfaceMuted,
                          borderRadius: BorderRadius.circular(
                            VynlSpacing.controlRadius,
                          ),
                        ),
                        child: Icon(entry.$3, color: colors.accent, size: 18),
                      ),
                      const SizedBox(width: VynlSpacing.sm),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              entry.$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${entry.$2}',
                              style: VynlTypography.tabular(
                                textTheme.labelSmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
          .toList(growable: false),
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
      height: 172,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: playlists.length,
        separatorBuilder: (context, index) =>
            const SizedBox(width: VynlSpacing.sm),
        itemBuilder: (context, index) {
          final playlist = playlists[index];
          return InkWell(
            borderRadius: BorderRadius.circular(VynlSpacing.controlRadius),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PlaylistDetailScreen(playlistId: playlist.id),
                ),
              );
            },
            child: SizedBox(
              width: 124,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  PlaylistArtwork(
                    customArtworkPath: playlist.artworkPath,
                    previewArtPaths: playlist.previewArtPaths,
                    size: 124,
                    borderRadius: VynlSpacing.controlRadius,
                  ),
                  const SizedBox(height: VynlSpacing.xs),
                  Text(
                    playlist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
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

class _RecentlyPlayedShelf extends ConsumerWidget {
  const _RecentlyPlayedShelf({
    required this.entries,
    required this.activeTrackId,
  });

  final List<ListeningHistoryEntry> entries;
  final String? activeTrackId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final summaries = entries
        .map((entry) => entry.track.toTrackSummary())
        .toList(growable: false);

    return SizedBox(
      height: 172,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: entries.length,
        separatorBuilder: (context, index) =>
            const SizedBox(width: VynlSpacing.sm),
        itemBuilder: (context, index) {
          final track = entries[index].track;
          final isActive = track.sourceKey == activeTrackId;
          return InkWell(
            borderRadius: BorderRadius.circular(VynlSpacing.controlRadius),
            onTap: () {
              unawaited(
                ref
                    .read(playbackControllerProvider.notifier)
                    .playQueue(summaries, initialIndex: index),
              );
            },
            child: SizedBox(
              width: 124,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  VynlArtwork(
                    artworkPath: track.artworkPath,
                    size: 124,
                    borderRadius: VynlSpacing.controlRadius,
                    isActive: isActive,
                  ),
                  const SizedBox(height: VynlSpacing.xs),
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: isActive ? colors.accent : colors.inkPrimary,
                    ),
                  ),
                  Text(
                    track.artist,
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

class _ContinueListeningPanel extends ConsumerWidget {
  const _ContinueListeningPanel({
    required this.playback,
    required this.track,
  });

  final PlaybackSessionState playback;
  final TrackSummary track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final controller = ref.read(playbackControllerProvider.notifier);

    return VynlSurfacePanel(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(VynlSpacing.panelRadius),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const FullPlayerScreen(),
            ),
          );
        },
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(VynlSpacing.md),
              child: Row(
                children: <Widget>[
                  VynlArtwork(
                    artworkPath: track.artworkPath,
                    size: 56,
                    fallbackIcon: playback.isPlaying
                        ? Icons.graphic_eq_rounded
                        : Icons.music_note_rounded,
                    isActive: playback.isPlaying,
                  ),
                  const SizedBox(width: VynlSpacing.md),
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
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${formatPlaybackDuration(playback.position)} / '
                          '${formatPlaybackDuration(track.duration)}',
                          style: VynlTypography.tabular(textTheme.labelSmall),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      unawaited(controller.togglePlayPause());
                    },
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: VynlSpacing.sm,
                      ),
                    ),
                    icon: Icon(
                      playback.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 20,
                    ),
                    label: Text(playback.isPlaying ? 'Pause' : 'Play'),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 2,
              width: double.infinity,
              child: ColoredBox(
                color: colors.surfaceMuted,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: playback.progressFraction,
                    child: ColoredBox(
                      color: colors.accent,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
