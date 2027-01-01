import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_filter_chip.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/application/playback_enhancements.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Draggable modal sheet for viewing, searching, saving, pruning, reordering,
/// and clearing the active playback queue.
Future<void> showPlaybackQueueSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => const _PlaybackQueueSheet(),
  );
}

class _PlaybackQueueSheet extends ConsumerStatefulWidget {
  const _PlaybackQueueSheet();

  @override
  ConsumerState<_PlaybackQueueSheet> createState() =>
      _PlaybackQueueSheetState();
}

class _PlaybackQueueSheetState extends ConsumerState<_PlaybackQueueSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _promptSaveQueue(PlaybackSessionState state) async {
    final nameController = TextEditingController();
    final saved = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Save queue'),
        content: TextField(
          controller: nameController,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Queue name'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(nameController.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    nameController.dispose();
    if (saved == null || !mounted) return;
    await ref.read(savedQueuesProvider.notifier).saveQueue(
          name: saved,
          tracks: state.queue,
          currentIndex: state.currentIndex,
          position: state.position,
        );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(playbackControllerProvider);
    final controller = ref.read(playbackControllerProvider.notifier);
    final savedQueues = ref.watch(savedQueuesProvider);
    final sleepTimer = ref.watch(sleepTimerProvider);
    final allowNetwork = !ref.watch(
      downloadsControllerProvider.select((d) => d.offlineMode),
    );
    final queue = state.queue;
    final trimmedQuery = _query.trim().toLowerCase();
    final filteredEntries = <(int, TrackSummary)>[
      for (var i = 0; i < queue.length; i++)
        if (trimmedQuery.isEmpty ||
            queue[i].title.toLowerCase().contains(trimmedQuery) ||
            queue[i].artist.toLowerCase().contains(trimmedQuery))
          (i, queue[i]),
    ];

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.42,
      maxChildSize: 0.94,
      builder: (sheetContext, scrollController) => Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              VynlSpacing.md,
              VynlSpacing.md,
              VynlSpacing.xs,
              VynlSpacing.xs,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('Queue', style: textTheme.titleLarge),
                      Text(
                        '${queue.length} '
                        '${queue.length == 1 ? 'song' : 'songs'}',
                        style: VynlTypography.tabular(textTheme.bodySmall),
                      ),
                    ],
                  ),
                ),
                if (controller.canUndoQueueEdit)
                  TextButton(
                    onPressed: () {
                      unawaited(controller.undoLastQueueEdit());
                    },
                    child: const Text('Undo'),
                  ),
                if (queue.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      unawaited(controller.clearTrack());
                      Navigator.of(sheetContext).pop();
                    },
                    child: const Text('Clear'),
                  ),
                IconButton(
                  tooltip: 'Close queue',
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          if (queue.isNotEmpty) ...<Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: VynlSpacing.md),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: 'Filter queue',
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear queue filter',
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(height: VynlSpacing.xs),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: VynlSpacing.md),
                children: <Widget>[
                  VynlFilterChip(
                    label: const Text('Stop after track'),
                    selected: sleepTimer.stopAtEndOfTrack,
                    onSelected: (selected) {
                      final notifier = ref.read(sleepTimerProvider.notifier);
                      if (selected) {
                        notifier.startEndOfTrack();
                      } else {
                        notifier.cancel();
                      }
                    },
                  ),
                  if (state.currentIndex > 0) ...<Widget>[
                    const SizedBox(width: VynlSpacing.xs),
                    ActionChip(
                      label: const Text('Remove played'),
                      onPressed: () {
                        unawaited(controller.removePlayedFromQueue());
                      },
                    ),
                  ],
                  const SizedBox(width: VynlSpacing.xs),
                  ActionChip(
                    avatar: const Icon(Icons.bookmark_add_outlined, size: 16),
                    label: const Text('Save queue'),
                    onPressed: () => unawaited(_promptSaveQueue(state)),
                  ),
                ],
              ),
            ),
          ],
          if (savedQueues.isNotEmpty) ...<Widget>[
            const SizedBox(height: VynlSpacing.xs),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: VynlSpacing.md),
                itemCount: savedQueues.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(width: VynlSpacing.xs),
                itemBuilder: (context, index) {
                  final saved = savedQueues[index];
                  return InputChip(
                    label: Text(saved.name),
                    onPressed: () {
                      unawaited(
                        controller.playQueue(
                          saved.tracks,
                          initialIndex: saved.currentIndex,
                          initialPosition:
                              Duration(milliseconds: saved.positionMs),
                        ),
                      );
                    },
                    onDeleted: () {
                      unawaited(
                        ref
                            .read(savedQueuesProvider.notifier)
                            .deleteQueue(saved.id),
                      );
                    },
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: VynlSpacing.xs),
          const Divider(),
          Expanded(
            child: queue.isEmpty
                ? Center(
                    child: Text(
                      'Queue is empty',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.inkSecondary,
                      ),
                    ),
                  )
                : trimmedQuery.isNotEmpty
                    ? ListView.builder(
                        controller: scrollController,
                        itemCount: filteredEntries.length,
                        itemBuilder: (context, idx) {
                          final (originalIdx, item) = filteredEntries[idx];
                          final isActive = originalIdx == state.currentIndex;
                          return _QueueItemTile(
                            key: ValueKey<String>('${item.id}#$originalIdx'),
                            item: item,
                            index: originalIdx,
                            isActive: isActive,
                            showDragHandle: false,
                            allowNetwork: allowNetwork,
                            onTap: () {
                              unawaited(
                                controller.skipToQueueIndex(originalIdx),
                              );
                            },
                            onRemove: () {
                              unawaited(
                                controller.removeFromQueue(originalIdx),
                              );
                            },
                          );
                        },
                      )
                    : ReorderableListView.builder(
                        scrollController: scrollController,
                        itemCount: queue.length,
                        onReorderItem: (oldIndex, newIndex) {
                          unawaited(
                            controller.reorderQueue(oldIndex, newIndex),
                          );
                        },
                        itemBuilder: (context, index) {
                          final item = queue[index];
                          final isActive = index == state.currentIndex;
                          return _QueueItemTile(
                            key: ValueKey<String>('${item.id}#$index'),
                            item: item,
                            index: index,
                            isActive: isActive,
                            showDragHandle: true,
                            allowNetwork: allowNetwork,
                            onTap: () {
                              unawaited(controller.skipToQueueIndex(index));
                            },
                            onRemove: () {
                              unawaited(controller.removeFromQueue(index));
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _QueueItemTile extends StatelessWidget {
  const _QueueItemTile({
    required this.item,
    required this.index,
    required this.isActive,
    required this.showDragHandle,
    required this.allowNetwork,
    required this.onTap,
    required this.onRemove,
    super.key,
  });

  final TrackSummary item;
  final int index;
  final bool isActive;
  final bool showDragHandle;
  final bool allowNetwork;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;

    return ListTile(
      leading: VynlArtwork(
        artworkPath: item.artworkPath,
        artworkUrl: item.artworkUri,
        allowNetwork: allowNetwork,
        fallbackSeed: '${item.album}|${item.artist}',
        size: 44,
        borderRadius: 10,
        isActive: isActive,
      ),
      title: Text(
        item.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: textTheme.bodyMedium?.copyWith(
          fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
          color: isActive ? colors.accent : colors.inkPrimary,
        ),
      ),
      subtitle: Text(
        '${item.artist} · ${formatPlaybackDuration(item.duration)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: VynlTypography.tabular(textTheme.bodySmall),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          IconButton(
            tooltip: 'Remove from queue',
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
          if (showDragHandle)
            ReorderableDragStartListener(
              index: index,
              child: Icon(
                Icons.drag_handle_rounded,
                color: colors.inkSecondary,
              ),
            ),
        ],
      ),
      onTap: onTap,
    );
  }
}
