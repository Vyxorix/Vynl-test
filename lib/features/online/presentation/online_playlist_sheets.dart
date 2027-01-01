import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/online/domain/online_models.dart';

/// Opens a sheet to add an online track to an existing or brand-new online
/// playlist stored separately from the local device library.
Future<void> showAddOnlineTrackToPlaylistSheet(
  BuildContext context, {
  required OnlineTrack track,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => _AddOnlineTrackSheet(track: track),
  );
}

class _AddOnlineTrackSheet extends ConsumerStatefulWidget {
  const _AddOnlineTrackSheet({required this.track});

  final OnlineTrack track;

  @override
  ConsumerState<_AddOnlineTrackSheet> createState() =>
      _AddOnlineTrackSheetState();
}

class _AddOnlineTrackSheetState extends ConsumerState<_AddOnlineTrackSheet> {
  final TextEditingController _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onlineState = ref.watch(onlineControllerProvider);
    final onlineCtrl = ref.read(onlineControllerProvider.notifier);
    final allowNetwork = !ref.watch(
      downloadsControllerProvider.select((d) => d.offlineMode),
    );
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.lg + bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Add to playlist', style: textTheme.titleMedium),
          const SizedBox(height: VynlSpacing.sm),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    hintText: 'New online playlist name',
                  ),
                ),
              ),
              const SizedBox(width: VynlSpacing.xs),
              FilledButton(
                onPressed: () async {
                  final name = _nameController.text.trim();
                  if (name.isEmpty) return;
                  await onlineCtrl.createOnlinePlaylist(
                    name,
                    tracks: <OnlineTrack>[widget.track],
                  );
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
                child: const Text('Create'),
              ),
            ],
          ),
          if (onlineState.savedPlaylists.isNotEmpty) ...<Widget>[
            const SizedBox(height: VynlSpacing.md),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: onlineState.savedPlaylists.length,
                itemBuilder: (_, index) {
                  final pl = onlineState.savedPlaylists[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: VynlArtwork(
                      artworkPath: pl.customArtworkPath,
                      artworkUrl: pl.thumbnailUrl,
                      allowNetwork: allowNetwork,
                      size: 42,
                      borderRadius: 10,
                      fallbackSeed: pl.title,
                    ),
                    title: Text(pl.title),
                    subtitle: Text('${pl.tracks.length} songs'),
                    onTap: () async {
                      await onlineCtrl.addTrackToOnlinePlaylist(
                        pl.id,
                        widget.track,
                      );
                      if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Edits the title and custom cover image of any saved online or artist
/// playlist.
Future<void> showOnlinePlaylistEditorSheet(
  BuildContext context, {
  required OnlineSavedPlaylist playlist,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => _OnlinePlaylistEditorSheet(playlist: playlist),
  );
}

class _OnlinePlaylistEditorSheet extends ConsumerStatefulWidget {
  const _OnlinePlaylistEditorSheet({required this.playlist});

  final OnlineSavedPlaylist playlist;

  @override
  ConsumerState<_OnlinePlaylistEditorSheet> createState() =>
      _OnlinePlaylistEditorSheetState();
}

class _OnlinePlaylistEditorSheetState
    extends ConsumerState<_OnlinePlaylistEditorSheet> {
  late final TextEditingController _titleController;
  String? _artworkPath;
  bool _clearArtwork = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.playlist.title);
    _artworkPath = widget.playlist.customArtworkPath;
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    final picked =
        await ref.read(localAudioScannerProvider).pickPlaylistArtwork();
    if (!mounted || picked == null || picked.isEmpty) {
      return;
    }
    setState(() {
      _artworkPath = picked;
      _clearArtwork = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final allowNetwork = !ref.watch(
      downloadsControllerProvider.select((d) => d.offlineMode),
    );
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.lg + bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Edit playlist', style: textTheme.titleMedium),
          const SizedBox(height: VynlSpacing.md),
          Row(
            children: <Widget>[
              VynlArtwork(
                artworkPath: _clearArtwork ? null : _artworkPath,
                artworkUrl: _clearArtwork ? null : widget.playlist.thumbnailUrl,
                allowNetwork: allowNetwork,
                size: 72,
                borderRadius: 14,
                fallbackSeed: widget.playlist.title,
              ),
              const SizedBox(width: VynlSpacing.md),
              Expanded(
                child: Wrap(
                  spacing: VynlSpacing.xs,
                  runSpacing: VynlSpacing.xs,
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed: () => unawaited(_pickCover()),
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: const Text('Choose cover'),
                    ),
                    if (_artworkPath != null && !_clearArtwork)
                      TextButton(
                        onPressed: () => setState(() => _clearArtwork = true),
                        child: Text(
                          'Reset cover',
                          style: TextStyle(color: colors.inkSecondary),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: VynlSpacing.md),
          TextField(
            controller: _titleController,
            decoration: const InputDecoration(labelText: 'Playlist name'),
          ),
          const SizedBox(height: VynlSpacing.md),
          FilledButton(
            onPressed: () async {
              await ref
                  .read(onlineControllerProvider.notifier)
                  .updateOnlinePlaylist(
                    playlistId: widget.playlist.id,
                    title: _titleController.text.trim(),
                    customArtworkPath: _artworkPath,
                    clearCustomArtwork: _clearArtwork,
                  );
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
            child: const Text('Save changes'),
          ),
        ],
      ),
    );
  }
}
