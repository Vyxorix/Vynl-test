import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/online/presentation/online_artist_screen.dart';
import 'package:vynl/features/online/presentation/online_playlist_sheets.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Displays metadata-only tracks for an online playlist (never pre-fetches
/// audio streams; extracts only the single track the user taps to play).
class OnlinePlaylistScreen extends ConsumerStatefulWidget {
  const OnlinePlaylistScreen({
    required this.playlist,
    super.key,
  });

  final OnlinePlaylist playlist;

  @override
  ConsumerState<OnlinePlaylistScreen> createState() =>
      _OnlinePlaylistScreenState();
}

class _OnlinePlaylistScreenState extends ConsumerState<OnlinePlaylistScreen> {
  OnlinePlaylist? _loaded;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loaded = widget.playlist;
    unawaited(_fetch());
  }

  Future<void> _fetch({bool forceRefresh = false}) async {
    final result =
        await ref.read(onlineControllerProvider.notifier).loadPlaylist(
              widget.playlist.url,
              forceRefresh: forceRefresh,
            );
    if (!mounted) {
      return;
    }
    setState(() {
      if (result != null) {
        _loaded = result;
      }
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final onlineState = ref.watch(onlineControllerProvider);
    final onlineCtrl = ref.read(onlineControllerProvider.notifier);
    final allowNetwork = !ref.watch(
      downloadsControllerProvider.select((d) => d.offlineMode),
    );
    final playlist = _loaded ?? widget.playlist;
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
          Builder(
            builder: (_) {
              final saved = onlineCtrl.isPlaylistSaved(playlist.url) ||
                  onlineCtrl.isPlaylistSaved('pl_${playlist.id}');
              return IconButton(
                tooltip: saved ? 'Remove saved playlist' : 'Save playlist',
                onPressed: () => unawaited(
                  onlineCtrl.toggleSaveOnlinePlaylist(playlist),
                ),
                icon: Icon(
                  saved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: saved ? colors.accent : colors.inkPrimary,
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Refresh playlist',
            onPressed: () {
              setState(() => _loading = true);
              unawaited(_fetch(forceRefresh: true));
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading && tracks.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : tracks.isEmpty
                ? VynlEmptyState(
                    icon: Icons.queue_music_rounded,
                    title: 'No tracks loaded',
                    message: onlineState.backoffMessage ??
                        'This playlist could not be loaded right now.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 120),
                    itemCount: tracks.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Padding(
                          padding: const EdgeInsets.all(VynlSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  VynlArtwork(
                                    artworkPath: playlist.localThumbPath,
                                    artworkUrl: playlist.thumbnailUrl,
                                    allowNetwork: allowNetwork,
                                    size: 80,
                                    borderRadius: 16,
                                    fallbackSeed: playlist.title,
                                  ),
                                  const SizedBox(width: VynlSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          playlist.title,
                                          style: textTheme.titleMedium,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${playlist.uploader} · '
                                          '${tracks.length} songs',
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
                                      onPressed: () {
                                        unawaited(
                                          ref
                                              .read(
                                                playbackControllerProvider
                                                    .notifier,
                                              )
                                              .playQueue(
                                                queue,
                                                initialIndex: 0,
                                              ),
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.play_arrow_rounded,
                                      ),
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
                                                playbackControllerProvider
                                                    .notifier,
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
                              if (onlineState.errorMessage != null) ...<Widget>[
                                const SizedBox(height: VynlSpacing.sm),
                                VynlSurfacePanel(
                                  child: Row(
                                    children: <Widget>[
                                      Icon(
                                        Icons.error_outline_rounded,
                                        size: 18,
                                        color: colors.error,
                                      ),
                                      const SizedBox(width: VynlSpacing.xs),
                                      Expanded(
                                        child: Text(
                                          onlineState.errorMessage!,
                                          style: textTheme.bodySmall?.copyWith(
                                            color: colors.error,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Dismiss',
                                        onPressed: onlineCtrl.clearErrorMessage,
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          size: 18,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      }
                      final trackIdx = index - 1;
                      final track = tracks[trackIdx];
                      final isSaved = onlineState.completedDownloadsById
                          .containsKey(track.id);
                      final isSaving =
                          onlineState.activeDownloadIds.contains(track.id);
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
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (track.durationMs > 0)
                              Text(
                                formatPlaybackDuration(
                                  Duration(milliseconds: track.durationMs),
                                ),
                                style: VynlTypography.tabular(
                                  textTheme.labelSmall,
                                ),
                              ),
                            if (isSaving)
                              const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            else
                              PopupMenuButton<String>(
                                tooltip: 'More options',
                                onSelected: (value) {
                                  final summary = queue[trackIdx];
                                  final playbackCtrl = ref.read(
                                    playbackControllerProvider.notifier,
                                  );
                                  if (value == 'next') {
                                    unawaited(
                                      playbackCtrl.playNext(
                                        <TrackSummary>[summary],
                                      ),
                                    );
                                  } else if (value == 'queue') {
                                    unawaited(
                                      playbackCtrl.addToQueue(
                                        <TrackSummary>[summary],
                                      ),
                                    );
                                  } else if (value == 'offline') {
                                    unawaited(
                                      onlineCtrl.downloadOnlineTrack(track),
                                    );
                                  } else if (value == 'like') {
                                    unawaited(
                                      onlineCtrl.toggleLikeTrack(track),
                                    );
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
                                          initialThumbnailUrl:
                                              track.thumbnailUrl,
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
                        onTap: () {
                          unawaited(
                            ref
                                .read(playbackControllerProvider.notifier)
                                .playQueue(queue, initialIndex: trackIdx),
                          );
                        },
                      );
                    },
                  ),
      ),
    );
  }
}
