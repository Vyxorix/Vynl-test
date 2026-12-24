import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/library_track_tile.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';

/// Displays tracks belonging to a selected [LibraryArtist].
class ArtistDetailScreen extends ConsumerStatefulWidget {
  const ArtistDetailScreen({
    required this.artist,
    super.key,
  });

  final LibraryArtist artist;

  @override
  ConsumerState<ArtistDetailScreen> createState() => _ArtistDetailScreenState();
}

class _ArtistDetailScreenState extends ConsumerState<ArtistDetailScreen> {
  late Future<List<LibraryTrack>> _tracksFuture;

  @override
  void initState() {
    super.initState();
    _tracksFuture = _loadTracks();
  }

  Future<List<LibraryTrack>> _loadTracks() {
    return ref
        .read(localLibraryRepositoryProvider)
        .queryTracksForArtist(widget.artist.name);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final activeTrackId = ref.watch(playbackControllerProvider).track?.id;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );
    final artist = widget.artist;

    return Scaffold(
      appBar: AppBar(title: Text(artist.name)),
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
                            artworkPath: artist.artworkPath,
                            size: 72,
                            fallbackIcon: Icons.person_outline_rounded,
                          ),
                          const SizedBox(width: VynlSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  artist.name,
                                  style: textTheme.headlineSmall,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: VynlSpacing.xxs),
                                Text(
                                  '${artist.albumCount} '
                                  '${artist.albumCount == 1 ? 'album' : 'albums'} · '
                                  '${artist.trackCount} '
                                  '${artist.trackCount == 1 ? 'track' : 'tracks'}',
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
                        icon: Icons.person_outline_rounded,
                        title: 'No tracks available',
                        message:
                            'Tracks for this artist are no longer indexed.',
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
                                subtitleOverride: tracks[i].album,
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
