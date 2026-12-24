import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/features/playlists/application/playlists_controller.dart';
import 'package:vynl/features/playlists/domain/playlist_models.dart';
import 'package:vynl/features/playlists/presentation/playlist_artwork.dart';
import 'package:vynl/features/playlists/presentation/playlist_editor_sheet.dart';

/// Opens a sheet to add one or multiple tracks to an existing/new playlist.
Future<void> showAddToPlaylistSheet(
  BuildContext context, {
  required List<String> trackSourceKeys,
}) async {
  if (trackSourceKeys.isEmpty) {
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => _PlaylistPickerSheet(trackSourceKeys: trackSourceKeys),
  );
}

class _PlaylistPickerSheet extends ConsumerWidget {
  const _PlaylistPickerSheet({required this.trackSourceKeys});

  final List<String> trackSourceKeys;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(playlistsControllerProvider);
    final playlists = state.playlists;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.55,
      minChildSize: 0.35,
      maxChildSize: 0.85,
      builder: (sheetContext, scrollController) => Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              VynlSpacing.md,
              VynlSpacing.md,
              VynlSpacing.md,
              VynlSpacing.xs,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    trackSourceKeys.length == 1
                        ? 'Add to playlist'
                        : 'Add ${trackSourceKeys.length} songs to playlist',
                    style: textTheme.titleLarge,
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final newId = await showPlaylistEditorSheet(context);
                    if (newId != null && sheetContext.mounted) {
                      final result = await ref
                          .read(playlistsControllerProvider.notifier)
                          .addTracksToPlaylist(newId, trackSourceKeys);
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                        _showAddResultFeedback(context, result);
                      }
                    }
                  },
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('New'),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: playlists.isEmpty
                ? Center(
                    child: Text(
                      'Create a playlist to save these songs.',
                      style: textTheme.bodySmall,
                    ),
                  )
                : ListView.builder(
                    controller: scrollController,
                    itemCount: playlists.length,
                    itemBuilder: (context, index) {
                      final playlist = playlists[index];
                      return ListTile(
                        leading: PlaylistArtwork(
                          customArtworkPath: playlist.artworkPath,
                          previewArtPaths: playlist.previewArtPaths,
                          size: 44,
                        ),
                        title: Text(
                          playlist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${playlist.trackCount} '
                          '${playlist.trackCount == 1 ? 'song' : 'songs'}',
                          style: VynlTypography.tabular(textTheme.bodySmall),
                        ),
                        onTap: () async {
                          final result = await ref
                              .read(playlistsControllerProvider.notifier)
                              .addTracksToPlaylist(
                                playlist.id,
                                trackSourceKeys,
                              );
                          if (sheetContext.mounted) {
                            Navigator.of(sheetContext).pop();
                            _showAddResultFeedback(context, result);
                          }
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  static void _showAddResultFeedback(
    BuildContext context,
    PlaylistAddResult result,
  ) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) {
      return;
    }
    final text = result.addedCount == 0
        ? 'Already in playlist'
        : (result.duplicateCount > 0
            ? 'Added ${result.addedCount} '
                '(${result.duplicateCount} skipped as duplicate)'
            : 'Added ${result.addedCount} '
                '${result.addedCount == 1 ? 'song' : 'songs'}');
    messenger.showSnackBar(
      SnackBar(
        content: Text(text),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}
