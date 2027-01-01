import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/track_annotation_sheet.dart';
import 'package:vynl/features/lyrics/presentation/lyrics_screen.dart';
import 'package:vynl/features/lyrics/presentation/metadata_editor_sheet.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playlists/presentation/playlist_picker_sheet.dart';

/// Unified overflow sheet for queue, playlist, and like actions on a track.
Future<void> showTrackActionsSheet(
  BuildContext context, {
  required LibraryTrack track,
  Future<void> Function()? onToggleLike,
  Future<void> Function()? onRemoveFromPlaylist,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    builder: (_) => _TrackActionsSheet(
      track: track,
      onToggleLike: onToggleLike,
      onRemoveFromPlaylist: onRemoveFromPlaylist,
    ),
  );
}

class _TrackActionsSheet extends ConsumerWidget {
  const _TrackActionsSheet({
    required this.track,
    this.onToggleLike,
    this.onRemoveFromPlaylist,
  });

  final LibraryTrack track;
  final Future<void> Function()? onToggleLike;
  final Future<void> Function()? onRemoveFromPlaylist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final playback = ref.read(playbackControllerProvider.notifier);
    final summary = track.toTrackSummary();

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(VynlSpacing.md),
            child: Row(
              children: <Widget>[
                VynlArtwork(artworkPath: track.artworkPath, size: 48),
                const SizedBox(width: VynlSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium,
                      ),
                      Text(
                        '${track.artist} · '
                        '${formatPlaybackDuration(track.duration)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.queue_play_next_rounded),
            title: const Text('Play next'),
            onTap: () {
              Navigator.of(context).pop();
              unawaited(playback.playNext(<TrackSummary>[summary]));
            },
          ),
          ListTile(
            leading: const Icon(Icons.add_to_queue_rounded),
            title: const Text('Add to queue'),
            onTap: () {
              Navigator.of(context).pop();
              unawaited(playback.addToQueue(<TrackSummary>[summary]));
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add_rounded),
            title: const Text('Add to playlist'),
            onTap: () {
              Navigator.of(context).pop();
              unawaited(
                showAddToPlaylistSheet(
                  context,
                  trackSourceKeys: <String>[track.sourceKey],
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.lyrics_outlined),
            title: const Text('Lyrics'),
            onTap: () {
              Navigator.of(context).pop();
              unawaited(
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => FullLyricsScreen(track: summary),
                  ),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.star_outline_rounded),
            title: const Text('Rating & notes'),
            onTap: () {
              Navigator.of(context).pop();
              unawaited(showTrackAnnotationSheet(context, track: track));
            },
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Edit metadata'),
            onTap: () {
              Navigator.of(context).pop();
              unawaited(showMetadataEditorSheet(context, track: summary));
            },
          ),
          if (onToggleLike != null)
            ListTile(
              leading: Icon(
                track.isLiked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: track.isLiked ? colors.accent : null,
              ),
              title: Text(
                track.isLiked ? 'Remove from Liked' : 'Add to Liked',
              ),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(onToggleLike!());
              },
            ),
          if (onRemoveFromPlaylist != null)
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: colors.error),
              title: Text(
                'Remove from playlist',
                style: TextStyle(color: colors.error),
              ),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(onRemoveFromPlaylist!());
              },
            ),
          const SizedBox(height: VynlSpacing.xs),
        ],
      ),
    );
  }
}
