import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Draggable modal sheet for viewing, jumping, reordering, or clearing queue.
Future<void> showPlaybackQueueSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => const _PlaybackQueueSheet(),
  );
}

class _PlaybackQueueSheet extends ConsumerWidget {
  const _PlaybackQueueSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(playbackControllerProvider);
    final controller = ref.read(playbackControllerProvider.notifier);
    final queue = state.queue;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.92,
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
                : ReorderableListView.builder(
                    scrollController: scrollController,
                    itemCount: queue.length,
                    onReorderItem: (oldIndex, newIndex) {
                      unawaited(controller.reorderQueue(oldIndex, newIndex));
                    },
                    itemBuilder: (context, index) {
                      final item = queue[index];
                      final isActive = index == state.currentIndex;
                      return ListTile(
                        key: ValueKey<String>('${item.id}#$index'),
                        leading: VynlArtwork(
                          artworkPath: item.artworkPath,
                          size: 44,
                          isActive: isActive,
                        ),
                        title: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight:
                                isActive ? FontWeight.w600 : FontWeight.w500,
                            color: isActive ? colors.accent : colors.inkPrimary,
                          ),
                        ),
                        subtitle: Text(
                          '${item.artist} · '
                          '${formatPlaybackDuration(item.duration)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: VynlTypography.tabular(textTheme.bodySmall),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            IconButton(
                              tooltip: 'Remove from queue',
                              onPressed: () {
                                unawaited(controller.removeFromQueue(index));
                              },
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                            ReorderableDragStartListener(
                              index: index,
                              child: Icon(
                                Icons.drag_handle_rounded,
                                color: colors.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                        onTap: () {
                          unawaited(controller.skipToQueueIndex(index));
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
