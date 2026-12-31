import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/application/playback_enhancements.dart';
import 'package:vynl/features/playback/data/bookmark_repository.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Modal sheet controlling Vynl's real countdown and end-of-track sleep timer.
Future<void> showSleepTimerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    builder: (sheetContext) => const _SleepTimerSheet(),
  );
}

class _SleepTimerSheet extends ConsumerWidget {
  const _SleepTimerSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final timer = ref.watch(sleepTimerProvider);
    final controller = ref.read(sleepTimerProvider.notifier);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text('Sleep timer', style: textTheme.titleMedium),
              ),
              if (timer.isActive)
                TextButton(
                  onPressed: () {
                    controller.cancel();
                    Navigator.of(context).pop();
                  },
                  child: const Text('Turn off'),
                ),
            ],
          ),
          if (timer.isActive) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              timer.stopAtEndOfTrack
                  ? 'Playback pauses after the current track finishes.'
                  : 'Pauses in ${timer.shortLabel} with a gentle 5s fade-out.',
              style: VynlTypography.tabular(textTheme.bodySmall),
            ),
          ],
          const SizedBox(height: VynlSpacing.md),
          Wrap(
            spacing: VynlSpacing.xs,
            runSpacing: VynlSpacing.xs,
            children: <Widget>[
              for (final minutes in SleepTimerController.presetMinutes)
                ChoiceChip(
                  label: Text('$minutes min'),
                  selected: false,
                  onSelected: (_) {
                    controller.startMinutes(minutes);
                    Navigator.of(context).pop();
                  },
                ),
              ChoiceChip(
                label: const Text('End of track'),
                selected: timer.stopAtEndOfTrack,
                selectedColor: colors.inkPrimary,
                onSelected: (_) {
                  controller.startEndOfTrack();
                  Navigator.of(context).pop();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Modal sheet for A–B loop points and persisted per-track bookmarks.
Future<void> showBookmarksAndLoopSheet(
  BuildContext context, {
  required TrackSummary track,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (sheetContext) => _BookmarksAndLoopSheet(track: track),
  );
}

class _BookmarksAndLoopSheet extends ConsumerStatefulWidget {
  const _BookmarksAndLoopSheet({required this.track});

  final TrackSummary track;

  @override
  ConsumerState<_BookmarksAndLoopSheet> createState() =>
      _BookmarksAndLoopSheetState();
}

class _BookmarksAndLoopSheetState
    extends ConsumerState<_BookmarksAndLoopSheet> {
  final TextEditingController _labelController = TextEditingController();
  List<TrackBookmark> _bookmarks = const <TrackBookmark>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final items = await ref
        .read(bookmarkRepositoryProvider)
        .loadForTrack(widget.track.id);
    if (!mounted) return;
    setState(() {
      _bookmarks = items;
      _loading = false;
    });
  }

  Future<void> _addBookmark() async {
    final pos = ref.read(playbackControllerProvider).position;
    await ref.read(bookmarkRepositoryProvider).addBookmark(
          trackSourceKey: widget.track.id,
          position: pos,
          label: _labelController.text,
        );
    _labelController.clear();
    await _load();
  }

  Future<void> _deleteBookmark(int id) async {
    await ref.read(bookmarkRepositoryProvider).deleteBookmark(id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final playback = ref.watch(playbackControllerProvider);
    final controller = ref.read(playbackControllerProvider.notifier);
    final loopA = playback.loopStart;
    final loopB = playback.loopEnd;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('A–B loop & bookmarks', style: textTheme.titleMedium),
          const SizedBox(height: VynlSpacing.sm),
          VynlSurfacePanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: controller.setLoopPointA,
                        child: Text(
                          loopA != null
                              ? 'A · ${formatPlaybackDuration(loopA)}'
                              : 'Set A',
                        ),
                      ),
                    ),
                    const SizedBox(width: VynlSpacing.xs),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: controller.setLoopPointB,
                        child: Text(
                          loopB != null
                              ? 'B · ${formatPlaybackDuration(loopB)}'
                              : 'Set B',
                        ),
                      ),
                    ),
                    if (loopA != null || loopB != null)
                      IconButton(
                        tooltip: 'Clear A–B loop',
                        onPressed: controller.clearAbLoop,
                        icon: const Icon(Icons.close_rounded),
                      ),
                  ],
                ),
                if (loopA != null &&
                    loopB != null &&
                    loopB > loopA) ...<Widget>[
                  const SizedBox(height: VynlSpacing.xs),
                  Text(
                    'Looping ${formatPlaybackDuration(loopA)} '
                    'to ${formatPlaybackDuration(loopB)}',
                    style: VynlTypography.tabular(
                      textTheme.labelSmall?.copyWith(color: colors.accent),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: VynlSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _labelController,
                  decoration: InputDecoration(
                    hintText: 'Note at '
                        '${formatPlaybackDuration(playback.position)}',
                  ),
                ),
              ),
              const SizedBox(width: VynlSpacing.xs),
              FilledButton(
                onPressed: () => unawaited(_addBookmark()),
                child: const Text('Save'),
              ),
            ],
          ),
          const SizedBox(height: VynlSpacing.sm),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(VynlSpacing.md),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_bookmarks.isEmpty)
            Text(
              'No bookmarks for this track yet.',
              style: textTheme.bodySmall,
            )
          else
            for (final bookmark in _bookmarks)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.bookmark_rounded,
                  size: 20,
                  color: colors.accent,
                ),
                title: Text(
                  bookmark.label.isNotEmpty ? bookmark.label : 'Bookmark',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  formatPlaybackDuration(bookmark.position),
                  style: VynlTypography.tabular(textTheme.labelSmall),
                ),
                trailing: IconButton(
                  tooltip: 'Delete bookmark',
                  onPressed: () => unawaited(_deleteBookmark(bookmark.id)),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: colors.inkSecondary,
                  ),
                ),
                onTap: () {
                  unawaited(controller.seekTo(bookmark.position));
                  Navigator.of(context).pop();
                },
              ),
        ],
      ),
    );
  }
}
