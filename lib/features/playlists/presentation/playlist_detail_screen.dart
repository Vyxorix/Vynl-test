import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/features/backup/application/backup_controller.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/library_track_tile.dart';
import 'package:vynl/features/library/presentation/track_actions_sheet.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playlists/application/playlists_controller.dart';
import 'package:vynl/features/playlists/data/m3u_codec.dart';
import 'package:vynl/features/playlists/domain/playlist_models.dart';
import 'package:vynl/features/playlists/presentation/playlist_artwork.dart';
import 'package:vynl/features/playlists/presentation/playlist_editor_sheet.dart';
import 'package:vynl/features/playlists/presentation/playlist_picker_sheet.dart';

/// Full playlist view supporting reorder, multi-select, batch edits, and play.
class PlaylistDetailScreen extends ConsumerStatefulWidget {
  const PlaylistDetailScreen({
    required this.playlistId,
    super.key,
  });

  final int playlistId;

  @override
  ConsumerState<PlaylistDetailScreen> createState() =>
      _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends ConsumerState<PlaylistDetailScreen> {
  List<LibraryTrack> _tracks = const <LibraryTrack>[];
  bool _loading = true;
  bool _selectionMode = false;
  final Set<String> _selectedKeys = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_loadTracks());
  }

  Future<void> _loadTracks() async {
    final loaded = await ref
        .read(playlistsControllerProvider.notifier)
        .loadPlaylistTracks(widget.playlistId);
    if (!mounted) {
      return;
    }
    setState(() {
      _tracks = loaded;
      _loading = false;
      _selectedKeys.removeWhere(
        (key) => !loaded.any((track) => track.sourceKey == key),
      );
    });
  }

  void _toggleSelection(String sourceKey) {
    setState(() {
      if (_selectedKeys.contains(sourceKey)) {
        _selectedKeys.remove(sourceKey);
        if (_selectedKeys.isEmpty) {
          _selectionMode = false;
        }
      } else {
        _selectionMode = true;
        _selectedKeys.add(sourceKey);
      }
    });
  }

  void _toggleSelectAll() {
    setState(() {
      if (_selectedKeys.length == _tracks.length) {
        _selectedKeys.clear();
        _selectionMode = false;
      } else {
        _selectionMode = true;
        _selectedKeys
          ..clear()
          ..addAll(_tracks.map((track) => track.sourceKey));
      }
    });
  }

  Future<void> _deletePlaylist(PlaylistSummary playlist) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete playlist?'),
        content: Text('Remove "${playlist.name}"? Your audio files are kept.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(playlistsControllerProvider.notifier)
          .deletePlaylist(playlist.id);
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final playlistsState = ref.watch(playlistsControllerProvider);
    final playlist = playlistsState.playlists
        .cast<PlaylistSummary?>()
        .firstWhere((p) => p?.id == widget.playlistId, orElse: () => null);
    final activeTrackId = ref.watch(playbackControllerProvider).track?.id;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );

    if (playlist == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Playlist')),
        body: const Center(child: Text('Playlist not found')),
      );
    }

    final allSelected =
        _tracks.isNotEmpty && _selectedKeys.length == _tracks.length;

    return Scaffold(
      appBar: _selectionMode
          ? AppBar(
              leading: IconButton(
                tooltip: 'Cancel selection',
                onPressed: () => setState(() {
                  _selectionMode = false;
                  _selectedKeys.clear();
                }),
                icon: const Icon(Icons.close_rounded),
              ),
              title: Text('${_selectedKeys.length} selected'),
              actions: <Widget>[
                TextButton(
                  onPressed: _toggleSelectAll,
                  child: Text(allSelected ? 'Deselect all' : 'Select all'),
                ),
              ],
            )
          : AppBar(
              title: Text(playlist.name),
              actions: <Widget>[
                IconButton(
                  tooltip:
                      playlist.isPinned ? 'Unpin from Home' : 'Pin to Home',
                  onPressed: () {
                    unawaited(
                      ref
                          .read(playlistsControllerProvider.notifier)
                          .togglePinned(playlist),
                    );
                  },
                  icon: Icon(
                    playlist.isPinned
                        ? Icons.push_pin_rounded
                        : Icons.push_pin_outlined,
                    color:
                        playlist.isPinned ? colors.accent : colors.inkPrimary,
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Playlist options',
                  onSelected: (value) async {
                    if (value == 'edit') {
                      await showPlaylistEditorSheet(
                        context,
                        existing: playlist,
                      );
                    } else if (value == 'select' && _tracks.isNotEmpty) {
                      setState(() => _selectionMode = true);
                    } else if (value == 'export_m3u' && _tracks.isNotEmpty) {
                      final safeName = playlist.name
                          .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
                          .toLowerCase();
                      final base = safeName.isEmpty ? 'playlist' : safeName;
                      await ref.read(backupFileBridgeProvider).saveBackupFile(
                            fileName: '$base.m3u8',
                            content: M3uCodec.encode(_tracks),
                          );
                    } else if (value == 'delete') {
                      await _deletePlaylist(playlist);
                    }
                  },
                  itemBuilder: (_) => <PopupMenuEntry<String>>[
                    const PopupMenuItem<String>(
                      value: 'edit',
                      child: Text('Edit playlist'),
                    ),
                    if (_tracks.isNotEmpty)
                      const PopupMenuItem<String>(
                        value: 'select',
                        child: Text('Select tracks'),
                      ),
                    if (_tracks.isNotEmpty)
                      const PopupMenuItem<String>(
                        value: 'export_m3u',
                        child: Text('Export .m3u8'),
                      ),
                    const PopupMenuItem<String>(
                      value: 'delete',
                      child: Text('Delete playlist'),
                    ),
                  ],
                ),
              ],
            ),
      bottomNavigationBar: _selectionMode
          ? SafeArea(
              child: Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: VynlSpacing.sm,
                  vertical: VynlSpacing.xs,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: <Widget>[
                    IconButton(
                      tooltip: 'Play next',
                      onPressed: () async {
                        final selectedTracks = _tracks
                            .where(
                              (t) => _selectedKeys.contains(t.sourceKey),
                            )
                            .map((t) => t.toTrackSummary())
                            .toList(growable: false);
                        await ref
                            .read(playbackControllerProvider.notifier)
                            .playNext(selectedTracks);
                        if (mounted) {
                          setState(() {
                            _selectionMode = false;
                            _selectedKeys.clear();
                          });
                        }
                      },
                      icon: const Icon(Icons.queue_play_next_rounded),
                    ),
                    IconButton(
                      tooltip: 'Add to queue',
                      onPressed: () async {
                        final selectedTracks = _tracks
                            .where(
                              (t) => _selectedKeys.contains(t.sourceKey),
                            )
                            .map((t) => t.toTrackSummary())
                            .toList(growable: false);
                        await ref
                            .read(playbackControllerProvider.notifier)
                            .addToQueue(selectedTracks);
                        if (mounted) {
                          setState(() {
                            _selectionMode = false;
                            _selectedKeys.clear();
                          });
                        }
                      },
                      icon: const Icon(Icons.add_to_queue_rounded),
                    ),
                    IconButton(
                      tooltip: 'Add to playlist',
                      onPressed: () async {
                        await showAddToPlaylistSheet(
                          context,
                          trackSourceKeys: _selectedKeys.toList(),
                        );
                        if (mounted) {
                          setState(() {
                            _selectionMode = false;
                            _selectedKeys.clear();
                          });
                        }
                      },
                      icon: const Icon(Icons.playlist_add_rounded),
                    ),
                    IconButton(
                      tooltip: 'Remove from playlist',
                      onPressed: () async {
                        await ref
                            .read(playlistsControllerProvider.notifier)
                            .removeTracksFromPlaylist(
                              playlist.id,
                              _selectedKeys.toList(),
                            );
                        _selectionMode = false;
                        _selectedKeys.clear();
                        await _loadTracks();
                      },
                      icon: Icon(Icons.delete_outline_rounded,
                          color: colors.error),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ReorderableListView.builder(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                VynlSpacing.md,
                horizontalPadding,
                VynlSpacing.xl,
              ),
              header: Padding(
                padding: const EdgeInsets.only(bottom: VynlSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        PlaylistArtwork(
                          customArtworkPath: playlist.artworkPath,
                          previewArtPaths: playlist.previewArtPaths,
                          size: 96,
                          borderRadius: VynlSpacing.panelRadius,
                        ),
                        const SizedBox(width: VynlSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                playlist.name,
                                style: textTheme.headlineSmall,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (playlist.description.isNotEmpty) ...<Widget>[
                                const SizedBox(height: VynlSpacing.xxs),
                                Text(
                                  playlist.description,
                                  style: textTheme.bodySmall,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                              const SizedBox(height: VynlSpacing.xs),
                              Text(
                                '${playlist.trackCount} '
                                '${playlist.trackCount == 1 ? 'song' : 'songs'} · '
                                '${formatPlaybackDuration(playlist.totalDuration)}',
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
                                      .read(playbackControllerProvider.notifier)
                                      .playQueue(
                                        _tracks
                                            .map((t) => t.toTrackSummary())
                                            .toList(growable: false),
                                        initialIndex: 0,
                                      ),
                                );
                              },
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text('Play'),
                            ),
                          ),
                          const SizedBox(width: VynlSpacing.sm),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final shuffled = List<LibraryTrack>.of(_tracks)
                                  ..shuffle();
                                await ref
                                    .read(playbackControllerProvider.notifier)
                                    .playQueue(
                                      shuffled
                                          .map((t) => t.toTrackSummary())
                                          .toList(growable: false),
                                      initialIndex: 0,
                                    );
                              },
                              icon: const Icon(Icons.shuffle_rounded),
                              label: const Text('Shuffle'),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (_tracks.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: VynlSpacing.lg),
                        child: VynlEmptyState(
                          icon: Icons.queue_music_rounded,
                          title: 'Empty playlist',
                          message: 'Use the menu on any song to add it here.',
                        ),
                      ),
                  ],
                ),
              ),
              itemCount: _tracks.length,
              onReorderItem: (oldIndex, newIndex) async {
                final updated = List<LibraryTrack>.of(_tracks);
                final moved = updated.removeAt(oldIndex);
                updated.insert(newIndex, moved);
                setState(() => _tracks = updated);
                await ref
                    .read(playlistsControllerProvider.notifier)
                    .reorderPlaylistTracks(
                      playlist.id,
                      updated.map((t) => t.sourceKey).toList(growable: false),
                    );
              },
              itemBuilder: (context, index) {
                final track = _tracks[index];
                final isChecked = _selectedKeys.contains(track.sourceKey);
                return Column(
                  key: ValueKey<String>(track.sourceKey),
                  children: <Widget>[
                    LibraryTrackTile(
                      track: track,
                      isSelected: track.sourceKey == activeTrackId,
                      isSelectionMode: _selectionMode,
                      isChecked: isChecked,
                      trailing: _selectionMode
                          ? null
                          : ReorderableDragStartListener(
                              index: index,
                              child: Icon(
                                Icons.drag_handle_rounded,
                                color: colors.inkSecondary,
                              ),
                            ),
                      onTap: () {
                        if (_selectionMode) {
                          _toggleSelection(track.sourceKey);
                          return;
                        }
                        unawaited(
                          ref
                              .read(playbackControllerProvider.notifier)
                              .playQueue(
                                _tracks
                                    .map((t) => t.toTrackSummary())
                                    .toList(growable: false),
                                initialIndex: index,
                              ),
                        );
                      },
                      onLongPress: () => _toggleSelection(track.sourceKey),
                      onMorePressed: _selectionMode
                          ? null
                          : () {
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
                                  onRemoveFromPlaylist: () async {
                                    await ref
                                        .read(
                                      playlistsControllerProvider.notifier,
                                    )
                                        .removeTracksFromPlaylist(
                                      playlist.id,
                                      <String>[track.sourceKey],
                                    );
                                    await _loadTracks();
                                  },
                                ),
                              );
                            },
                    ),
                    const Divider(),
                  ],
                );
              },
            ),
    );
  }
}
