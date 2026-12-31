import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/library_track_tile.dart';
import 'package:vynl/features/library/presentation/track_actions_sheet.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playlists/domain/smart_playlists.dart';

/// Playable view for any deterministic local rule-based smart playlist.
class SmartPlaylistDetailScreen extends ConsumerWidget {
  const SmartPlaylistDetailScreen({
    required this.rule,
    super.key,
  });

  final SmartPlaylistRule rule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final tracksAsync = ref.watch(smartPlaylistTracksProvider(rule));
    final activeTrackId = ref.watch(
      playbackControllerProvider.select((s) => s.track?.id),
    );
    final libraryController = ref.read(libraryControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: Text(rule.title)),
      body: tracksAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(VynlSpacing.lg),
            child: VynlEmptyState(
              icon: Icons.error_outline_rounded,
              title: 'Unable to load list',
              message: err.toString(),
            ),
          ),
        ),
        data: (tracks) {
          if (tracks.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(VynlSpacing.lg),
                child: VynlEmptyState(
                  icon: Icons.auto_awesome_mosaic_outlined,
                  title: 'No matching tracks',
                  message: rule.subtitle,
                ),
              ),
            );
          }

          return CustomScrollView(
            slivers: <Widget>[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  VynlSpacing.md,
                  VynlSpacing.xs,
                  VynlSpacing.md,
                  VynlSpacing.sm,
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(rule.subtitle, style: textTheme.bodySmall),
                      const SizedBox(height: VynlSpacing.sm),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '${tracks.length} '
                              '${tracks.length == 1 ? 'song' : 'songs'}',
                              style:
                                  VynlTypography.tabular(textTheme.labelSmall),
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () {
                              unawaited(
                                ref
                                    .read(playbackControllerProvider.notifier)
                                    .playQueue(
                                      tracks
                                          .map((t) => t.toTrackSummary())
                                          .toList(growable: false),
                                      initialIndex: 0,
                                    ),
                              );
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: colors.surfaceMuted,
                              foregroundColor: colors.inkPrimary,
                              shape: const StadiumBorder(),
                            ),
                            icon:
                                const Icon(Icons.play_arrow_rounded, size: 18),
                            label: const Text('Play'),
                          ),
                          const SizedBox(width: VynlSpacing.xs),
                          FilledButton.tonalIcon(
                            onPressed: () {
                              final shuffled = List<LibraryTrack>.of(tracks)
                                ..shuffle();
                              unawaited(
                                ref
                                    .read(playbackControllerProvider.notifier)
                                    .playQueue(
                                      shuffled
                                          .map((t) => t.toTrackSummary())
                                          .toList(growable: false),
                                      initialIndex: 0,
                                    ),
                              );
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: colors.surfaceMuted,
                              foregroundColor: colors.inkPrimary,
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(Icons.shuffle_rounded, size: 18),
                            label: const Text('Shuffle'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              SliverList.builder(
                itemCount: tracks.length,
                itemBuilder: (context, i) {
                  final track = tracks[i];
                  return LibraryTrackTile(
                    track: track,
                    isSelected: track.sourceKey == activeTrackId,
                    onTap: () {
                      unawaited(
                        ref.read(playbackControllerProvider.notifier).playQueue(
                              tracks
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
                          onToggleLike: () =>
                              libraryController.toggleTrackLiked(track),
                        ),
                      );
                    },
                  );
                },
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 120)),
            ],
          );
        },
      ),
    );
  }
}
