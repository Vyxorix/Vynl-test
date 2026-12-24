import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/library_track_tile.dart';
import 'package:vynl/features/library/presentation/track_actions_sheet.dart';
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
  List<LibraryTrack> _tracks = const <LibraryTrack>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadTracks());
  }

  Future<void> _loadTracks() async {
    final loaded = await ref
        .read(localLibraryRepositoryProvider)
        .queryTracksForAlbum(widget.album.albumKey);
    if (!mounted) {
      return;
    }
    setState(() {
      _tracks = loaded;
      _loading = false;
    });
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
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : CustomScrollView(
                    slivers: <Widget>[
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          VynlSpacing.md,
                          horizontalPadding,
                          VynlSpacing.md,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  VynlArtwork(
                                    artworkPath: album.artworkPath,
                                    size: 100,
                                    borderRadius: VynlSpacing.panelRadius,
                                    useEmblemFallback: true,
                                  ),
                                  const SizedBox(width: VynlSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                                          '${album.trackCount == 1 ? 'song' : 'songs'} · '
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
                              if (_tracks.isNotEmpty) ...<Widget>[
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
                                                  _tracks
                                                      .map(
                                                        (t) =>
                                                            t.toTrackSummary(),
                                                      )
                                                      .toList(growable: false),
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
                                        onPressed: () async {
                                          final shuffled =
                                              List<LibraryTrack>.of(_tracks)
                                                ..shuffle();
                                          await ref
                                              .read(
                                                playbackControllerProvider
                                                    .notifier,
                                              )
                                              .playQueue(
                                                shuffled
                                                    .map(
                                                      (t) => t.toTrackSummary(),
                                                    )
                                                    .toList(growable: false),
                                                initialIndex: 0,
                                              );
                                        },
                                        icon: const Icon(
                                          Icons.shuffle_rounded,
                                        ),
                                        label: const Text('Shuffle'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (_tracks.isEmpty)
                        const SliverPadding(
                          padding: EdgeInsets.all(VynlSpacing.lg),
                          sliver: SliverToBoxAdapter(
                            child: VynlEmptyState(
                              icon: Icons.album_outlined,
                              title: 'No songs available',
                              message:
                                  'Songs for this album are no longer in your library.',
                            ),
                          ),
                        )
                      else
                        SliverList.separated(
                          itemCount: _tracks.length,
                          separatorBuilder: (context, index) => const Divider(),
                          itemBuilder: (context, i) {
                            final track = _tracks[i];
                            return LibraryTrackTile(
                              track: track,
                              showTrackNumber: true,
                              subtitleOverride: track.artist,
                              isSelected: track.sourceKey == activeTrackId,
                              onTap: () {
                                unawaited(
                                  ref
                                      .read(
                                        playbackControllerProvider.notifier,
                                      )
                                      .playQueue(
                                        _tracks
                                            .map((t) => t.toTrackSummary())
                                            .toList(growable: false),
                                        initialIndex: i,
                                      ),
                                );
                              },
                              onMorePressed: () {
                                unawaited(
                                  showTrackActionsSheet(
                                    context,
                                    track: track,
                                    onToggleLike: () async {
                                      await ref
                                          .read(
                                            libraryControllerProvider.notifier,
                                          )
                                          .toggleTrackLiked(track);
                                      await _loadTracks();
                                    },
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      const SliverToBoxAdapter(
                        child: SizedBox(height: VynlSpacing.xl),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
