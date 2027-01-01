import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/online/presentation/online_artist_screen.dart';
import 'package:vynl/features/online/presentation/online_playlist_sheets.dart';
import 'package:vynl/features/online/presentation/online_saved_playlist_screen.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Displays Online Likes, Saved-Offline songs (playable offline), and saved /
/// custom / artist playlists strictly separated from the local device library.
class OnlineLibrarySlivers extends ConsumerWidget {
  const OnlineLibrarySlivers({
    required this.horizontalPadding,
    super.key,
  });

  final double horizontalPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final onlineState = ref.watch(onlineControllerProvider);
    final onlineCtrl = ref.read(onlineControllerProvider.notifier);
    final downloadsState = ref.watch(downloadsControllerProvider);
    final allowNetwork = !downloadsState.offlineMode;

    final likedTracks = onlineState.likedTracksById.values.toList(
      growable: false,
    );
    final savedPlaylists = onlineState.savedPlaylists;
    final savedOfflineDownloads = downloadsState.downloads
        .where(
          (d) =>
              d.sourceId == OnlineSourceConstants.sourceId &&
              d.status == DownloadStatus.completed,
        )
        .toList(growable: false);

    final hasAnything = likedTracks.isNotEmpty ||
        savedPlaylists.isNotEmpty ||
        savedOfflineDownloads.isNotEmpty;

    if (!hasAnything) {
      return SliverPadding(
        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: VynlSpacing.xl,
        ),
        sliver: const SliverToBoxAdapter(
          child: VynlEmptyState(
            icon: Icons.cloud_outlined,
            title: 'Your online library is empty',
            message: 'Like online songs, save playlists, or make songs '
                'available offline to see them here.',
          ),
        ),
      );
    }

    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      sliver: SliverList.list(
        children: <Widget>[
          if (savedPlaylists.isNotEmpty) ...<Widget>[
            VynlSectionHeader(
              title: 'Playlists',
              trailing: TextButton.icon(
                onPressed: () => unawaited(_promptNewPlaylist(context, ref)),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New'),
              ),
            ),
            const SizedBox(height: VynlSpacing.xs),
            SizedBox(
              height: 162,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: savedPlaylists.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(width: VynlSpacing.sm),
                itemBuilder: (_, index) {
                  final pl = savedPlaylists[index];
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => OnlineSavedPlaylistScreen(
                            playlistId: pl.id,
                          ),
                        ),
                      );
                    },
                    child: SizedBox(
                      width: 118,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          VynlArtwork(
                            artworkPath: pl.customArtworkPath,
                            artworkUrl: pl.thumbnailUrl,
                            allowNetwork: allowNetwork,
                            size: 118,
                            borderRadius: 14,
                            fallbackSeed: pl.title,
                          ),
                          const SizedBox(height: VynlSpacing.xs),
                          Text(
                            pl.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${pl.tracks.length} '
                            '${pl.tracks.length == 1 ? 'song' : 'songs'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: VynlTypography.tabular(textTheme.labelSmall),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: VynlSpacing.lg),
          ] else ...<Widget>[
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => unawaited(_promptNewPlaylist(context, ref)),
                icon: const Icon(Icons.playlist_add_rounded, size: 18),
                label: const Text('New online playlist'),
              ),
            ),
            const SizedBox(height: VynlSpacing.lg),
          ],
          if (likedTracks.isNotEmpty) ...<Widget>[
            VynlSectionHeader(
              title: 'Liked',
              trailing: Text(
                '${likedTracks.length}',
                style: VynlTypography.tabular(textTheme.labelSmall),
              ),
            ),
            const SizedBox(height: VynlSpacing.xxs),
            for (var i = 0; i < likedTracks.length; i++)
              _OnlineLibraryTrackTile(
                track: likedTracks[i],
                allowNetwork: allowNetwork,
                isSavedOffline: onlineState.completedDownloadsById
                    .containsKey(likedTracks[i].id),
                onTap: () {
                  final queue = likedTracks
                      .map(
                        (t) => t.toTrackSummary(
                          localFilePath: onlineCtrl.localFilePathForUrl(t.url),
                        ),
                      )
                      .toList(growable: false);
                  unawaited(
                    ref
                        .read(playbackControllerProvider.notifier)
                        .playQueue(queue, initialIndex: i),
                  );
                },
                onAction: (action) {
                  final track = likedTracks[i];
                  if (action == 'unlike') {
                    unawaited(onlineCtrl.toggleLikeTrack(track));
                  } else if (action == 'offline') {
                    unawaited(onlineCtrl.downloadOnlineTrack(track));
                  } else if (action == 'playlist') {
                    unawaited(
                      showAddOnlineTrackToPlaylistSheet(context, track: track),
                    );
                  } else if (action == 'artist' && track.artistUrl != null) {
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
              ),
            const SizedBox(height: VynlSpacing.lg),
          ],
          if (savedOfflineDownloads.isNotEmpty) ...<Widget>[
            VynlSectionHeader(
              title: 'Saved offline',
              trailing: Text(
                '${savedOfflineDownloads.length}',
                style: VynlTypography.tabular(textTheme.labelSmall),
              ),
            ),
            const SizedBox(height: VynlSpacing.xxs),
            for (var i = 0; i < savedOfflineDownloads.length; i++)
              Builder(
                builder: (_) {
                  final d = savedOfflineDownloads[i];
                  final queue = savedOfflineDownloads
                      .map(
                        (item) => TrackSummary(
                          id: 'yt_${item.trackId}',
                          title: item.title,
                          artist: item.artist,
                          album: OnlineSourceConstants.displayName,
                          duration: Duration(milliseconds: item.durationMs),
                          filePath: item.destinationPath,
                          streamUri: 'https://www.youtube.com/watch?v='
                              '${item.trackId}',
                          sourceLabel: OnlineSourceConstants.displayName,
                        ),
                      )
                      .toList(growable: false);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: VynlArtwork(
                      size: 46,
                      borderRadius: 10,
                      fallbackSeed: '${d.title}|${d.artist}',
                    ),
                    title: Text(
                      d.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${d.artist} · Available offline',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.accent,
                      ),
                    ),
                    trailing: IconButton(
                      tooltip: 'Remove offline copy',
                      onPressed: () {
                        unawaited(
                          ref
                              .read(downloadsControllerProvider.notifier)
                              .removeDownload(d.id),
                        );
                      },
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: colors.inkSecondary,
                      ),
                    ),
                    onTap: () => unawaited(
                      ref
                          .read(playbackControllerProvider.notifier)
                          .playQueue(queue, initialIndex: i),
                    ),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _promptNewPlaylist(BuildContext context, WidgetRef ref) async {
    final textController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('New online playlist'),
        content: TextField(
          controller: textController,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Playlist name'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(textController.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    textController.dispose();
    if (name != null && name.isNotEmpty) {
      await ref
          .read(onlineControllerProvider.notifier)
          .createOnlinePlaylist(name);
    }
  }
}

class _OnlineLibraryTrackTile extends StatelessWidget {
  const _OnlineLibraryTrackTile({
    required this.track,
    required this.allowNetwork,
    required this.isSavedOffline,
    required this.onTap,
    required this.onAction,
  });

  final OnlineTrack track;
  final bool allowNetwork;
  final bool isSavedOffline;
  final VoidCallback onTap;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: VynlArtwork(
        artworkPath: track.localThumbPath,
        artworkUrl: track.thumbnailUrl,
        allowNetwork: allowNetwork,
        size: 46,
        borderRadius: 10,
        fallbackSeed: '${track.title}|${track.artist}',
      ),
      title: Text(
        track.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        isSavedOffline ? '${track.artist} · Saved offline' : track.artist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: textTheme.bodySmall?.copyWith(
          color: isSavedOffline ? colors.accent : colors.inkSecondary,
        ),
      ),
      trailing: PopupMenuButton<String>(
        tooltip: 'More options',
        onSelected: onAction,
        itemBuilder: (_) => <PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: 'offline',
            enabled: !isSavedOffline,
            child: Text(
              isSavedOffline ? 'Saved offline' : 'Make available offline',
            ),
          ),
          const PopupMenuItem<String>(
            value: 'playlist',
            child: Text('Add to playlist'),
          ),
          if (track.artistUrl != null && track.artistUrl!.isNotEmpty)
            const PopupMenuItem<String>(
              value: 'artist',
              child: Text('View artist'),
            ),
          const PopupMenuItem<String>(
            value: 'unlike',
            child: Text('Remove from Liked'),
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}
