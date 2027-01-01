import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/online/domain/online_models.dart';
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
    final playlist = _loaded ?? widget.playlist;
    final tracks = playlist.tracks;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          playlist.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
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
                          child: Row(
                            children: <Widget>[
                              VynlArtwork(
                                artworkPath: playlist.localThumbPath,
                                size: 72,
                                borderRadius: 14,
                                fallbackSeed: playlist.title,
                              ),
                              const SizedBox(width: VynlSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      playlist.title,
                                      style: textTheme.titleMedium,
                                    ),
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
                        );
                      }
                      final trackIdx = index - 1;
                      final track = tracks[trackIdx];
                      final isDownloaded = onlineState.completedDownloadsById
                          .containsKey(track.id);
                      final isDownloading =
                          onlineState.activeDownloadIds.contains(track.id);
                      return ListTile(
                        leading: VynlArtwork(
                          artworkPath: track.localThumbPath,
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
                            IconButton(
                              tooltip: isDownloaded
                                  ? 'Downloaded offline'
                                  : 'Download for offline',
                              onPressed: isDownloaded || isDownloading
                                  ? null
                                  : () => unawaited(
                                        onlineCtrl.downloadOnlineTrack(track),
                                      ),
                              icon: isDownloading
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Icon(
                                      isDownloaded
                                          ? Icons.offline_pin_rounded
                                          : Icons.download_outlined,
                                      color: isDownloaded
                                          ? colors.accent
                                          : colors.inkSecondary,
                                      size: 20,
                                    ),
                            ),
                          ],
                        ),
                        onTap: () {
                          final queue = tracks
                              .map(
                                (t) => t.toTrackSummary(
                                  localFilePath:
                                      onlineCtrl.localFilePathForUrl(t.url),
                                ),
                              )
                              .toList(growable: false);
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
