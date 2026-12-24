import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/domain/metadata_sanitizer.dart';

/// Screen for managing excluded audio directories with bulk select/deselect.
class ExcludedFoldersScreen extends ConsumerWidget {
  const ExcludedFoldersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(libraryControllerProvider);
    final controller = ref.read(libraryControllerProvider.notifier);
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );

    final folders = state.folders;
    final allExcluded =
        folders.isNotEmpty && folders.every((folder) => folder.isExcluded);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Excluded Folders'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Add folder path',
            onPressed: () => _showAddFolderDialog(context, controller),
            icon: const Icon(Icons.create_new_folder_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: VynlSpacing.maxContentWidth,
            ),
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: VynlSpacing.md,
              ),
              children: <Widget>[
                Text(
                  'Tracks inside excluded folders (and their subfolders) '
                  'are omitted from your library and search.',
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: VynlSpacing.md),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _showAddFolderDialog(context, controller),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add path'),
                      ),
                    ),
                    if (folders.isNotEmpty) ...<Widget>[
                      const SizedBox(width: VynlSpacing.sm),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () {
                            unawaited(
                              controller.setAllFoldersExcluded(
                                folders.map((f) => f.folderPath),
                                excluded: !allExcluded,
                              ),
                            );
                          },
                          icon: Icon(
                            allExcluded
                                ? Icons.deselect_rounded
                                : Icons.select_all_rounded,
                          ),
                          label: Text(
                            allExcluded ? 'Deselect all' : 'Select all',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: VynlSpacing.lg),
                VynlSectionHeader(
                  title: 'Audio folders',
                  trailing: Text(
                    '${state.excludedFolders.length} excluded',
                    style: VynlTypography.tabular(textTheme.labelSmall),
                  ),
                ),
                const SizedBox(height: VynlSpacing.sm),
                if (folders.isEmpty)
                  const VynlEmptyState(
                    icon: Icons.folder_outlined,
                    title: 'No folders discovered yet',
                    message:
                        'Scan your local audio library or add a folder path '
                        'manually to exclude directories like voice recordings.',
                  )
                else
                  VynlSurfacePanel(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: <Widget>[
                        for (var i = 0; i < folders.length; i++) ...<Widget>[
                          if (i > 0) const Divider(),
                          _FolderExclusionTile(
                            folder: folders[i],
                            colors: colors,
                            onChanged: (excluded) {
                              unawaited(
                                controller.setFolderExcluded(
                                  folders[i].folderPath,
                                  excluded: excluded,
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showAddFolderDialog(
    BuildContext context,
    LibraryController controller,
  ) async {
    final textController = TextEditingController();
    final added = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Exclude folder path'),
          content: TextField(
            controller: textController,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: '/storage/emulated/0/Recordings',
              labelText: 'Folder path',
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final normalized = MetadataSanitizer.normalizeFolderPath(
                  textController.text,
                );
                if (textController.text.trim().isNotEmpty) {
                  Navigator.of(dialogContext).pop(normalized);
                }
              },
              child: const Text('Exclude'),
            ),
          ],
        );
      },
    );
    textController.dispose();

    if (added != null && added.isNotEmpty) {
      await controller.setFolderExcluded(added, excluded: true);
    }
  }
}

class _FolderExclusionTile extends StatelessWidget {
  const _FolderExclusionTile({
    required this.folder,
    required this.colors,
    required this.onChanged,
  });

  final AudioFolderInfo folder;
  final VynlColors colors;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final subtitle = folder.isExcluded
        ? '${folder.folderPath} · Excluded'
        : '${folder.folderPath} · ${folder.trackCount} '
            '${folder.trackCount == 1 ? 'track' : 'tracks'}';

    return SwitchListTile(
      value: folder.isExcluded,
      onChanged: onChanged,
      title: Text(
        folder.folderName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w500,
          color: folder.isExcluded ? colors.inkSecondary : colors.inkPrimary,
        ),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: VynlTypography.tabular(textTheme.bodySmall),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: VynlSpacing.md,
        vertical: VynlSpacing.xxs,
      ),
    );
  }
}
