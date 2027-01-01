import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/online/presentation/online_playlist_sheets.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Detail view for a user-saved online or editable artist playlist.
class OnlineSavedPlaylistScreen extends ConsumerWidget {
  const OnlineSavedPlaylistScreen({
    required this.playlistId,
    super.key,
  });

  final String playlistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final onlineState = ref.watch(onlineControllerProvider);
    final onlineCtrl = ref.read(onlineControllerProvider.notifier);
    final allowNetwork = !ref.watch(
      downloadsControllerProvider.select((d) => d.offlineMode),
    );
    final playlist = onlineState.savedPlaylists
        .where((p) => p.id == playlistId)
        .firstOrNull;
    if (playlist == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const VynlEmptyState(
          icon: Icons.queue_music_rounded,
          title: 'Playlist removed',
          message: 'This playlist is no longer in your online library.',
        ),
      );
    }
    final tracks = playlist.tracks;
    final queue = tracks
        .map(
          (t) => t.toTrackSummary(
            localFilePath: onlineCtrl.localFilePathForUrl(t.url),
          ),
        )
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          playlist.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Edit name & cover',
            onPressed: () => unawaited(
              showOnlinePlaylistEditorSheet(context, playlist: playlist),
            ),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Delete playlist',
            onPressed: () async {
              await onlineCtrl.deleteOnlinePlaylist(playlist.id);
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: tracks.isEmpty
            ? const VynlEmptyState(
                icon: Icons.queue_music_rounded,
                title: 'No songs in playlist',
                message: 'Add online songs from Home, Search, or the player.',
              )
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 120),
                itemCount: tracks.length + 1,
                itemBuilder: (_, index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.all(VynlSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              VynlArtwork(
                                artworkPath: playlist.customArtworkPath,
                                artworkUrl: playlist.thumbnailUrl,
                                allowNetwork: allowNetwork,
                                size: 84,
                                borderRadius: 16,
                                fallbackSeed: playlist.title,
                              ),
                              const SizedBox(width: VynlSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      playlist.title,
                                      style: textTheme.titleLarge,
                                    ),
                                    Text(
                                      '${tracks.length} '
                                      '${tracks.length == 1 ? 'song' : 'songs'}',
                                      style: VynlTypography.tabular(
                                        textTheme.bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: VynlSpacing.md),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => unawaited(
                                    ref
                                        .read(
                                          playbackControllerProvider.notifier,
                                        )
                                        .playQueue(queue, initialIndex: 0),
                                  ),
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  label: const Text('Play'),
                                ),
                              ),
                              const SizedBox(width: VynlSpacing.sm),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    final shuffled =
                                        List<TrackSummary>.of(queue)
                                          ..shuffle(math.Random());
                                    unawaited(
                                      ref
                                          .read(
                                            playbackControllerProvider.notifier,
                                          )
                                          .playQueue(
                                            shuffled,
                                            initialIndex: 0,
                                          ),
                                    );
                                  },
                                  icon: const Icon(Icons.shuffle_rounded),
                                  label: const Text('Shuffle'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }
                  final i = index - 1;
                  final track = tracks[i];
                  final isSaved = onlineState.completedDownloadsById
                      .containsKey(track.id);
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
                      isSaved
                          ? '${track.artist} · Saved offline'
                          : track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: isSaved ? colors.accent : colors.inkSecondary,
                      ),
                    ),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'More options',
                      onSelected: (value) {
                        if (value == 'offline') {
                          unawaited(onlineCtrl.downloadOnlineTrack(track));
                        } else if (value == 'remove') {
                          unawaited(
                            onlineCtrl.removeTrackFromOnlinePlaylist(
                              playlist.id,
                              track.id,
                            ),
                          );
                        }
                      },
                      itemBuilder: (_) => <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'offline',
                          enabled: !isSaved,
                          child: Text(
                            isSaved
                                ? 'Saved offline'
                                : 'Make available offline',
                          ),
                        ),
                        const PopupMenuItem<String>(
                          value: 'remove',
                          child: Text('Remove from playlist'),
                        ),
                      ],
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
