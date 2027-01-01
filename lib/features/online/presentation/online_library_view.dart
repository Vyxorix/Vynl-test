import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/online/presentation/online_artist_screen.dart';
import 'package:vynl/features/online/presentation/online_playlist_sheets.dart';
import 'package:vynl/features/online/presentation/online_saved_playlist_screen.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Clean folder-based Online Library view (`Liked`, `Saved offline`, and
/// `Created playlists`) keeping Library compact and effortless to navigate.
class OnlineLibrarySlivers extends ConsumerWidget {
  const OnlineLibrarySlivers({
    required this.horizontalPadding,
    super.key,
  });

  final double horizontalPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onlineState = ref.watch(onlineControllerProvider);
    final downloadsState = ref.watch(downloadsControllerProvider);
    final allowNetwork = downloadsState.hasNetwork;

    final likedCount = onlineState.likedTracksById.length;
    final savedPlaylists = onlineState.savedPlaylists;
    final savedOfflineCount = downloadsState.downloads
        .where(
          (d) =>
              d.sourceId == OnlineSourceConstants.sourceId &&
              d.status == DownloadStatus.completed,
        )
        .length;

    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      sliver: SliverList.list(
        children: <Widget>[
          const VynlSectionHeader(title: 'Collections'),
          const SizedBox(height: VynlSpacing.xs),
          VynlSurfacePanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: <Widget>[
                _FolderRow(
                  icon: Icons.favorite_rounded,
                  title: 'Liked',
                  subtitle:
                      '$likedCount ${likedCount == 1 ? 'song' : 'songs'}',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const OnlineLikedTracksScreen(),
                      ),
                    );
                  },
                ),
                const Divider(),
                _FolderRow(
                  icon: Icons.offline_pin_rounded,
                  title: 'Saved offline',
                  subtitle: '$savedOfflineCount '
                      '${savedOfflineCount == 1 ? 'song' : 'songs'}',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const OnlineSavedOfflineScreen(),
                      ),
                    );
                  },
                ),
                const Divider(),
                _FolderRow(
                  icon: Icons.queue_music_rounded,
                  title: 'Created playlists',
                  subtitle: '${savedPlaylists.length} '
                      '${savedPlaylists.length == 1 ? 'playlist' : 'playlists'}',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const OnlinePlaylistsFolderScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          if (savedPlaylists.isNotEmpty) ...<Widget>[
            const SizedBox(height: VynlSpacing.lg),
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
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${pl.tracks.length} '
                            '${pl.tracks.length == 1 ? 'song' : 'songs'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: VynlTypography.tabular(
                              Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ] else ...<Widget>[
            const SizedBox(height: VynlSpacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => unawaited(_promptNewPlaylist(context, ref)),
                icon: const Icon(Icons.playlist_add_rounded, size: 18),
                label: const Text('New playlist'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static Future<void> _promptNewPlaylist(
    BuildContext context,
    WidgetRef ref,
  ) async {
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

class _FolderRow extends StatelessWidget {
  const _FolderRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: colors.surfaceMuted,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.border),
        ),
        child: Icon(icon, color: colors.accent, size: 20),
      ),
      title: Text(
        title,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
      ),
      subtitle: Text(
        subtitle,
        style: VynlTypography.tabular(Theme.of(context).textTheme.bodySmall),
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: colors.inkSecondary),
      onTap: onTap,
    );
  }
}

/// Dedicated folder screen for liked online songs.
class OnlineLikedTracksScreen extends ConsumerWidget {
  const OnlineLikedTracksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onlineState = ref.watch(onlineControllerProvider);
    final onlineCtrl = ref.read(onlineControllerProvider.notifier);
    final allowNetwork = ref.watch(
      downloadsControllerProvider.select((d) => d.hasNetwork),
    );
    final likedTracks =
        onlineState.likedTracksById.values.toList(growable: false);

    return Scaffold(
      appBar: AppBar(title: const Text('Liked')),
      body: SafeArea(
        child: likedTracks.isEmpty
            ? const VynlEmptyState(
                icon: Icons.favorite_border_rounded,
                title: 'No liked songs yet',
                message: 'Tap the heart on any online song to save it here.',
              )
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 120),
                itemCount: likedTracks.length,
                itemBuilder: (_, i) {
                  final track = likedTracks[i];
                  return _OnlineLibraryTrackTile(
                    track: track,
                    allowNetwork: allowNetwork,
                    isSavedOffline: onlineState.completedDownloadsById
                        .containsKey(track.id),
                    onTap: () {
                      final queue = likedTracks
                          .map(
                            (t) => t.toTrackSummary(
                              localFilePath:
                                  onlineCtrl.localFilePathForTrack(
                                trackId: t.id,
                                url: t.url,
                              ),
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
                      if (action == 'unlike') {
                        unawaited(onlineCtrl.toggleLikeTrack(track));
                      } else if (action == 'offline') {
                        unawaited(onlineCtrl.downloadOnlineTrack(track));
                      } else if (action == 'playlist') {
                        unawaited(
                          showAddOnlineTrackToPlaylistSheet(
                            context,
                            track: track,
                          ),
                        );
                      } else if (action == 'artist' &&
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
                  );
                },
              ),
      ),
    );
  }
}

/// Dedicated folder screen for songs saved offline inside app-private storage.
class OnlineSavedOfflineScreen extends ConsumerWidget {
  const OnlineSavedOfflineScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final downloadsState = ref.watch(downloadsControllerProvider);
    final saved = downloadsState.downloads
        .where(
          (d) =>
              d.sourceId == OnlineSourceConstants.sourceId &&
              d.status == DownloadStatus.completed,
        )
        .toList(growable: false);
    final queue = saved
        .map(
          (item) => TrackSummary(
            id: 'yt_${item.trackId}',
            title: item.title,
            artist: item.artist,
            album: OnlineSourceConstants.displayName,
            duration: Duration(milliseconds: item.durationMs),
            filePath: item.destinationPath,
            streamUri: 'https://www.youtube.com/watch?v=${item.trackId}',
            sourceLabel: OnlineSourceConstants.displayName,
          ),
        )
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(title: const Text('Saved offline')),
      body: SafeArea(
        child: saved.isEmpty
            ? const VynlEmptyState(
                icon: Icons.offline_pin_outlined,
                title: 'Nothing saved offline',
                message: 'Make online songs available offline from any ⋮ menu '
                    'or the player to listen without internet.',
              )
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 120),
                itemCount: saved.length,
                itemBuilder: (_, i) {
                  final d = saved[i];
                  return ListTile(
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
      ),
    );
  }
}

/// Dedicated folder screen for created, saved, and artist online playlists.
class OnlinePlaylistsFolderScreen extends ConsumerWidget {
  const OnlinePlaylistsFolderScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onlineState = ref.watch(onlineControllerProvider);
    final allowNetwork = ref.watch(
      downloadsControllerProvider.select((d) => d.hasNetwork),
    );
    final playlists = onlineState.savedPlaylists;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Created playlists'),
        actions: <Widget>[
          IconButton(
            tooltip: 'New playlist',
            onPressed: () => unawaited(
              OnlineLibrarySlivers._promptNewPlaylist(context, ref),
            ),
            icon: const Icon(Icons.playlist_add_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: playlists.isEmpty
            ? VynlEmptyState(
                icon: Icons.queue_music_rounded,
                title: 'No playlists yet',
                message: 'Create a playlist, save one from online, or save an '
                    'artist selection offline.',
                action: FilledButton.icon(
                  onPressed: () => unawaited(
                    OnlineLibrarySlivers._promptNewPlaylist(context, ref),
                  ),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('New playlist'),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 120),
                itemCount: playlists.length,
                itemBuilder: (_, i) {
                  final pl = playlists[i];
                  return ListTile(
                    leading: VynlArtwork(
                      artworkPath: pl.customArtworkPath,
                      artworkUrl: pl.thumbnailUrl,
                      allowNetwork: allowNetwork,
                      size: 48,
                      borderRadius: 10,
                      fallbackSeed: pl.title,
                    ),
                    title: Text(
                      pl.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${pl.tracks.length} '
                      '${pl.tracks.length == 1 ? 'song' : 'songs'}',
                      style: VynlTypography.tabular(
                        Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => OnlineSavedPlaylistScreen(
                            playlistId: pl.id,
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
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
