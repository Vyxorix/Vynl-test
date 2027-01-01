import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/library_track_tile.dart';
import 'package:vynl/features/library/presentation/track_actions_sheet.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';

/// Hierarchical directory tree browser supporting nested drill-down and
/// recursive folder playback.
class FolderTreeScreen extends ConsumerStatefulWidget {
  const FolderTreeScreen({
    this.initialPath,
    super.key,
  });

  final String? initialPath;

  @override
  ConsumerState<FolderTreeScreen> createState() => _FolderTreeScreenState();
}

class _FolderTreeScreenState extends ConsumerState<FolderTreeScreen> {
  String _currentPath = '';

  @override
  void initState() {
    super.initState();
    _currentPath = widget.initialPath ?? '';
  }

  List<String> _computeRoots(List<LibraryTrack> tracks) {
    final dirs = tracks.map((t) => _normDir(t.folderPath)).toSet().toList()
      ..sort();
    if (dirs.isEmpty) return const <String>[];
    var prefix = dirs.first.split('/');
    for (final dir in dirs.skip(1)) {
      final parts = dir.split('/');
      var matchLen = 0;
      while (matchLen < prefix.length &&
          matchLen < parts.length &&
          prefix[matchLen] == parts[matchLen]) {
        matchLen++;
      }
      prefix = prefix.sublist(0, matchLen);
    }
    return <String>[prefix.join('/').isEmpty ? '/' : prefix.join('/')];
  }

  String _normDir(String raw) {
    final cleaned = raw.replaceAll('\\', '/').trim();
    if (cleaned.length > 1 && cleaned.endsWith('/')) {
      return cleaned.substring(0, cleaned.length - 1);
    }
    return cleaned.isEmpty ? '/' : cleaned;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final tracks = ref.watch(libraryControllerProvider.select((s) => s.tracks));
    final activeTrackId = ref.watch(
      playbackControllerProvider.select((s) => s.track?.id),
    );
    final libraryController = ref.read(libraryControllerProvider.notifier);

    final roots = _computeRoots(tracks);
    final effectivePath = _currentPath.isEmpty
        ? (roots.isEmpty ? '/' : roots.first)
        : _currentPath;
    final prefix = effectivePath == '/' ? '/' : '$effectivePath/';

    final recursiveTracks = tracks.where((t) {
      final dir = _normDir(t.folderPath);
      return dir == effectivePath || dir.startsWith(prefix);
    }).toList(growable: false);

    final childFolders = <String, int>{};
    final directTracks = <LibraryTrack>[];
    for (final track in recursiveTracks) {
      final dir = _normDir(track.folderPath);
      if (dir == effectivePath) {
        directTracks.add(track);
      } else {
        final rest = dir.substring(prefix.length);
        final nextSeg = rest.split('/').first;
        if (nextSeg.isNotEmpty) {
          final childPath =
              effectivePath == '/' ? '/$nextSeg' : '$effectivePath/$nextSeg';
          childFolders[childPath] = (childFolders[childPath] ?? 0) + 1;
        }
      }
    }
    final sortedSubfolders = childFolders.keys.toList()..sort();
    final canGoUp = roots.isNotEmpty &&
        effectivePath != roots.first &&
        effectivePath != '/';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          effectivePath == '/' ? 'Folders' : p.basename(effectivePath),
        ),
        actions: <Widget>[
          if (recursiveTracks.isNotEmpty)
            IconButton(
              tooltip: 'Play folder recursively',
              onPressed: () {
                unawaited(
                  ref.read(playbackControllerProvider.notifier).playQueue(
                        recursiveTracks
                            .map((t) => t.toTrackSummary())
                            .toList(growable: false),
                        initialIndex: 0,
                      ),
                );
              },
              icon: const Icon(Icons.play_arrow_rounded),
            ),
        ],
      ),
      body: tracks.isEmpty
          ? const Center(
              child: VynlEmptyState(
                icon: Icons.folder_outlined,
                title: 'No indexed folders',
                message: 'Scan your device audio files first.',
              ),
            )
          : CustomScrollView(
              slivers: <Widget>[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      VynlSpacing.md,
                      VynlSpacing.xs,
                      VynlSpacing.md,
                      VynlSpacing.xs,
                    ),
                    child: Row(
                      children: <Widget>[
                        if (canGoUp) ...<Widget>[
                          ActionChip(
                            avatar: const Icon(
                              Icons.arrow_upward_rounded,
                              size: 16,
                            ),
                            label: const Text('Up'),
                            onPressed: () {
                              setState(() {
                                _currentPath = _normDir(
                                  p.dirname(effectivePath),
                                );
                              });
                            },
                          ),
                          const SizedBox(width: VynlSpacing.xs),
                        ],
                        Expanded(
                          child: Text(
                            effectivePath,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: colors.inkSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: sortedSubfolders.length,
                  itemBuilder: (context, index) {
                    final folderPath = sortedSubfolders[index];
                    final count = childFolders[folderPath] ?? 0;
                    return ListTile(
                      leading: Icon(
                        Icons.folder_rounded,
                        color: colors.accent,
                      ),
                      title: Text(
                        p.basename(folderPath),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '$count ${count == 1 ? 'track' : 'tracks'}',
                        style: VynlTypography.tabular(textTheme.labelSmall),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: colors.inkSecondary,
                      ),
                      onTap: () => setState(() => _currentPath = folderPath),
                    );
                  },
                ),
                SliverList.builder(
                  itemCount: directTracks.length,
                  itemBuilder: (context, i) {
                    final track = directTracks[i];
                    return LibraryTrackTile(
                      track: track,
                      isSelected: track.sourceKey == activeTrackId,
                      onTap: () {
                        unawaited(
                          ref
                              .read(playbackControllerProvider.notifier)
                              .playQueue(
                                directTracks
                                    .map((t) => t.toTrackSummary())
                                    .toList(growable: false),
                                initialIndex: i,
                              ),
                        );
                      },
                      onMorePressed: () {
                        unawaited(
                          showTrackActionsSheet(
                            context,
                            track: track,
                            onToggleLike: () =>
                                libraryController.toggleTrackLiked(track),
                          ),
                        );
                      },
                    );
                  },
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 120)),
              ],
            ),
    );
  }
}
