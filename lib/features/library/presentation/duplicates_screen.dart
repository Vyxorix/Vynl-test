import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Pure local duplicate group computed from indexed library metadata.
List<List<LibraryTrack>> findDuplicateTrackGroups(List<LibraryTrack> tracks) {
  final buckets = <String, List<LibraryTrack>>{};
  for (final track in tracks) {
    final normTitle = track.title.trim().toLowerCase();
    final normArtist = track.artist.trim().toLowerCase();
    final roundedSec = (track.duration.inSeconds / 3).round() * 3;
    final key = '$normTitle|$normArtist|$roundedSec';
    buckets.putIfAbsent(key, () => <LibraryTrack>[]).add(track);
  }
  return buckets.values
      .where((group) => group.length > 1)
      .toList(growable: false);
}

/// Review screen showing potential duplicate audio files in the local library.
class DuplicatesScreen extends ConsumerWidget {
  const DuplicatesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final colors = context.vynlColors;
    final tracks = ref.watch(libraryControllerProvider.select((s) => s.tracks));
    final groups = findDuplicateTrackGroups(tracks);

    return Scaffold(
      appBar: AppBar(title: const Text('Duplicate tracks')),
      body: groups.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(VynlSpacing.lg),
                child: VynlEmptyState(
                  icon: Icons.check_circle_outline_rounded,
                  title: 'No duplicates found',
                  message:
                      'Tracks sharing title, artist, and duration appear here.',
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(VynlSpacing.md),
              itemCount: groups.length,
              separatorBuilder: (context, index) =>
                  const SizedBox(height: VynlSpacing.sm),
              itemBuilder: (context, index) {
                final group = groups[index];
                final first = group.first;
                return VynlSurfacePanel(
                  padding: const EdgeInsets.all(VynlSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${first.title} · ${first.artist}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${group.length} copies · '
                        '${formatPlaybackDuration(first.duration)}',
                        style: VynlTypography.tabular(textTheme.labelSmall),
                      ),
                      const SizedBox(height: VynlSpacing.xs),
                      for (final copy in group) ...<Widget>[
                        const Divider(),
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            copy.filePath,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.inkPrimary,
                            ),
                          ),
                          subtitle: Text(
                            formatStorageBytes(copy.fileSizeBytes),
                            style: VynlTypography.tabular(textTheme.labelSmall),
                          ),
                          trailing: IconButton(
                            tooltip: 'Play copy',
                            onPressed: () {
                              unawaited(
                                ref
                                    .read(playbackControllerProvider.notifier)
                                    .playQueue(
                                      <TrackSummary>[copy.toTrackSummary()],
                                      initialIndex: 0,
                                    ),
                              );
                            },
                            icon: const Icon(Icons.play_arrow_rounded),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }
}
