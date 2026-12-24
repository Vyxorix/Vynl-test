import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/playlists/application/playlists_controller.dart';
import 'package:vynl/features/playlists/domain/playlist_models.dart';
import 'package:vynl/features/playlists/presentation/playlist_artwork.dart';

/// Opens a sheet to create or edit a playlist with optional folder and artwork.
Future<int?> showPlaylistEditorSheet(
  BuildContext context, {
  PlaylistSummary? existing,
}) {
  return showModalBottomSheet<int>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => _PlaylistEditorSheet(existing: existing),
  );
}

class _PlaylistEditorSheet extends ConsumerStatefulWidget {
  const _PlaylistEditorSheet({this.existing});

  final PlaylistSummary? existing;

  @override
  ConsumerState<_PlaylistEditorSheet> createState() =>
      _PlaylistEditorSheetState();
}

class _PlaylistEditorSheetState extends ConsumerState<_PlaylistEditorSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  String? _artworkPath;
  bool _clearArtwork = false;
  int? _folderId;
  bool _isPinned = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _descController = TextEditingController(text: existing?.description ?? '');
    _artworkPath = existing?.artworkPath;
    _folderId = existing?.folderId;
    _isPinned = existing?.isPinned ?? false;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _pickArtwork() async {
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

  Future<void> _createFolder() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('New playlist folder'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Folder name',
            hintText: 'e.g. Driving, Focus',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final trimmed = controller.text.trim();
              if (trimmed.isNotEmpty) {
                Navigator.of(dialogContext).pop(trimmed);
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) {
      return;
    }
    final newId =
        await ref.read(playlistsControllerProvider.notifier).createFolder(name);
    if (mounted) {
      setState(() => _folderId = newId);
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _saving) {
      return;
    }
    setState(() => _saving = true);
    final controller = ref.read(playlistsControllerProvider.notifier);
    final existing = widget.existing;
    if (existing == null) {
      final createdId = await controller.createPlaylist(
        name: name,
        description: _descController.text.trim(),
        artworkPath: _artworkPath,
        folderId: _folderId,
        isPinned: _isPinned,
      );
      if (mounted) {
        Navigator.of(context).pop(createdId);
      }
    } else {
      await controller.updatePlaylist(
        id: existing.id,
        name: name,
        description: _descController.text.trim(),
        artworkPath: _artworkPath,
        clearArtwork: _clearArtwork,
        folderId: _folderId,
        updateFolder: true,
        isPinned: _isPinned,
      );
      if (mounted) {
        Navigator.of(context).pop(existing.id);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final folders = ref.watch(playlistsControllerProvider).folders;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final isEditing = widget.existing != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.lg + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              isEditing ? 'Edit playlist' : 'New playlist',
              style: textTheme.titleLarge,
            ),
            const SizedBox(height: VynlSpacing.md),
            Row(
              children: <Widget>[
                PlaylistArtwork(
                  customArtworkPath: _clearArtwork ? null : _artworkPath,
                  previewArtPaths:
                      widget.existing?.previewArtPaths ?? const <String>[],
                  size: 72,
                ),
                const SizedBox(width: VynlSpacing.md),
                Expanded(
                  child: Wrap(
                    spacing: VynlSpacing.xs,
                    runSpacing: VynlSpacing.xs,
                    children: <Widget>[
                      OutlinedButton.icon(
                        onPressed: _pickArtwork,
                        icon: const Icon(Icons.image_outlined, size: 18),
                        label: const Text('Choose cover'),
                      ),
                      if (_artworkPath != null && !_clearArtwork)
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _artworkPath = null;
                              _clearArtwork = true;
                            });
                          },
                          child: const Text('Remove'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: VynlSpacing.md),
            TextField(
              controller: _nameController,
              autofocus: !isEditing,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'Playlist title',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: VynlSpacing.sm),
            TextField(
              controller: _descController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Description',
                hintText: 'Optional note about this playlist',
              ),
            ),
            const SizedBox(height: VynlSpacing.sm),
            Row(
              children: <Widget>[
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    initialValue: folders.any((f) => f.id == _folderId)
                        ? _folderId
                        : null,
                    decoration: const InputDecoration(labelText: 'Folder'),
                    items: <DropdownMenuItem<int?>>[
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('None'),
                      ),
                      for (final folder in folders)
                        DropdownMenuItem<int?>(
                          value: folder.id,
                          child: Text(folder.name),
                        ),
                    ],
                    onChanged: (value) => setState(() => _folderId = value),
                  ),
                ),
                const SizedBox(width: VynlSpacing.xs),
                IconButton(
                  tooltip: 'New folder',
                  onPressed: _createFolder,
                  icon: const Icon(Icons.create_new_folder_outlined),
                ),
              ],
            ),
            const SizedBox(height: VynlSpacing.xs),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _isPinned,
              onChanged: (value) => setState(() => _isPinned = value),
              title: const Text('Pin to Home'),
            ),
            const SizedBox(height: VynlSpacing.md),
            FilledButton(
              onPressed:
                  _nameController.text.trim().isEmpty || _saving ? null : _save,
              child: Text(isEditing ? 'Save changes' : 'Create playlist'),
            ),
          ],
        ),
      ),
    );
  }
}
