import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/library_track_tile.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Displays tracks belonging to a selected [LibraryAlbum].
class AlbumDetailScreen extends ConsumerStatefulWidget {
  const AlbumDetailScreen({
    required this.album,
    super.key,
  });

  final LibraryAlbum album;

  @override
  ConsumerState<AlbumDetailScreen> createState() => _AlbumDetailScreenState();
}

class _AlbumDetailScreenState extends ConsumerState<AlbumDetailScreen> {
  late Future<List<LibraryTrack>> _tracksFuture;

  @override
  void initState() {
    super.initState();
    _tracksFuture = _loadTracks();
  }

  Future<List<LibraryTrack>> _loadTracks() {
    return ref
        .read(localLibraryRepositoryProvider)
        .queryTracksForAlbum(widget.album.albumKey);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final activeTrackId = ref.watch(playbackControllerProvider).track?.id;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );
    final album = widget.album;

    return Scaffold(
      appBar: AppBar(title: Text(album.name)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: VynlSpacing.maxContentWidth,
            ),
            child: FutureBuilder<List<LibraryTrack>>(
              future: _tracksFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final tracks = snapshot.data ?? const <LibraryTrack>[];

                return ListView(
                  padding: EdgeInsets.symmetric(
                    horizontal: horizontalPadding,
                    vertical: VynlSpacing.md,
                  ),
                  children: <Widget>[
                    VynlSurfacePanel(
                      child: Row(
                        children: <Widget>[
                          VynlArtwork(
                            artworkPath: album.artworkPath,
                            size: 84,
                            useEmblemFallback: true,
                          ),
                          const SizedBox(width: VynlSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  album.name,
                                  style: textTheme.headlineSmall,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: VynlSpacing.xxs),
                                Text(
                                  album.artist,
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: colors.inkSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: VynlSpacing.xs),
                                Text(
                                  '${album.trackCount} '
                                  '${album.trackCount == 1 ? 'track' : 'tracks'} · '
                                  '${formatPlaybackDuration(album.totalDuration)}',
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
                    const SizedBox(height: VynlSpacing.lg),
                    if (tracks.isEmpty)
                      const VynlEmptyState(
                        icon: Icons.album_outlined,
                        title: 'No tracks available',
                        message: 'Tracks for this album are no longer indexed.',
                      )
                    else
                      VynlSurfacePanel(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: <Widget>[
                            for (var i = 0; i < tracks.length; i++) ...<Widget>[
                              if (i > 0) const Divider(),
                              LibraryTrackTile(
                                track: tracks[i],
                                showTrackNumber: true,
                                subtitleOverride: tracks[i].artist,
                                isSelected:
                                    tracks[i].sourceKey == activeTrackId,
                                onTap: () {
                                  ref
                                      .read(playbackControllerProvider.notifier)
                                      .loadTrack(
                                        tracks[i].toTrackSummary(),
                                        autoPlay: false,
                                      );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Loaded "${tracks[i].title}"',
                                      ),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                },
                                onToggleLike: () {
                                  unawaited(() async {
                                    await ref
                                        .read(
                                          libraryControllerProvider.notifier,
                                        )
                                        .toggleTrackLiked(tracks[i]);
                                    if (mounted) {
                                      setState(() {
                                        _tracksFuture = _loadTracks();
                                      });
                                    }
                                  }());
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
