import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/library_track_tile.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/presentation/full_player_screen.dart';
import 'package:vynl/features/settings/presentation/profile_summary_sheet.dart';
import 'package:vynl/features/shell/domain/vynl_tab.dart';

/// Personal listening home screen displaying only real user session/library data.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    required this.onSelectTab,
    super.key,
  });

  final ValueChanged<VynlTab> onSelectTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final playback = ref.watch(playbackControllerProvider);
    final library = ref.watch(libraryControllerProvider);
    final libraryController = ref.read(libraryControllerProvider.notifier);
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );
    final restoredTrack = playback.track;

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppInfo.appName),
        actions: const <Widget>[
          ProfileSettingsButton(),
          SizedBox(width: VynlSpacing.xs),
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
                Text('Home', style: textTheme.displaySmall),
                const SizedBox(height: VynlSpacing.xxs),
                Text(
                  'Your personal listening space — local activity and '
                  'library shortcuts only.',
                  style: textTheme.bodySmall,
                ),
                if (restoredTrack != null && !playback.isIdle) ...<Widget>[
                  const SizedBox(height: VynlSpacing.lg),
                  const VynlSectionHeader(title: 'Continue listening'),
                  const SizedBox(height: VynlSpacing.sm),
                  _ContinueListeningPanel(
                    playback: playback,
                    track: restoredTrack,
                  ),
                ],
                const SizedBox(height: VynlSpacing.lg),
                const VynlSectionHeader(title: 'Personal library'),
                const SizedBox(height: VynlSpacing.sm),
                if (library.totalTrackCount > 0) ...<Widget>[
                  _LibrarySummaryGrid(
                    library: library,
                    colors: colors,
                    onOpenSection: (section) {
                      libraryController.setSection(section);
                      onSelectTab(VynlTab.library);
                    },
                  ),
                  if (library.recentTracks.isNotEmpty) ...<Widget>[
                    const SizedBox(height: VynlSpacing.lg),
                    VynlSectionHeader(
                      title: 'Recently added',
                      trailing: TextButton(
                        onPressed: () {
                          libraryController.setSection(LibrarySection.songs);
                          onSelectTab(VynlTab.library);
                        },
                        child: const Text('See all'),
                      ),
                    ),
                    const SizedBox(height: VynlSpacing.xs),
                    VynlSurfacePanel(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: <Widget>[
                          for (
                            var i = 0;
                            i < library.recentTracks.length;
                            i++
                          ) ...<Widget>[
                            if (i > 0) const Divider(),
                            LibraryTrackTile(
                              track: library.recentTracks[i],
                              isSelected:
                                  library.recentTracks[i].sourceKey ==
                                  restoredTrack?.id,
                              onTap: () {
                                ref
                                    .read(playbackControllerProvider.notifier)
                                    .loadTrack(
                                      library.recentTracks[i].toTrackSummary(),
                                      autoPlay: false,
                                    );
                              },
                              onToggleLike: () {
                                unawaited(
                                  libraryController.toggleTrackLiked(
                                    library.recentTracks[i],
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ] else
                  VynlEmptyState(
                    icon: Icons.album_outlined,
                    title: 'No local music indexed yet',
                    message:
                        'Scan your local audio files in Library to view '
                        'recently added music, liked songs, albums, and artists.',
                    action: Wrap(
                      spacing: VynlSpacing.sm,
                      runSpacing: VynlSpacing.xs,
                      children: <Widget>[
                        FilledButton.icon(
                          onPressed: () => onSelectTab(VynlTab.library),
                          icon: const Icon(Icons.library_music_outlined),
                          label: const Text('Browse Library'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => onSelectTab(VynlTab.search),
                          icon: const Icon(Icons.search_rounded),
                          label: const Text('Open Search'),
                        ),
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
}

class _LibrarySummaryGrid extends StatelessWidget {
  const _LibrarySummaryGrid({
    required this.library,
    required this.colors,
    required this.onOpenSection,
  });

  final LibraryState library;
  final VynlColors colors;
  final ValueChanged<LibrarySection> onOpenSection;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final items = <(String, int, IconData, LibrarySection)>[
      (
        'Songs',
        library.totalTrackCount,
        Icons.music_note_rounded,
        LibrarySection.songs,
      ),
      ('Albums', library.albums.length, Icons.album_outlined, LibrarySection.albums),
      (
        'Artists',
        library.artists.length,
        Icons.person_outline_rounded,
        LibrarySection.artists,
      ),
      ('Liked', library.likedCount, Icons.favorite_border_rounded, LibrarySection.liked),
    ];

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: VynlSpacing.sm,
      mainAxisSpacing: VynlSpacing.sm,
      childAspectRatio: 2.3,
      children: items
          .map(
            (entry) => VynlSurfacePanel(
              padding: EdgeInsets.zero,
              child: InkWell(
                onTap: () => onOpenSection(entry.$4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VynlSpacing.md,
                    vertical: VynlSpacing.sm,
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(entry.$3, color: colors.accent, size: 20),
                      const SizedBox(width: VynlSpacing.sm),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '${entry.$2}',
                              style: VynlTypography.tabular(
                                textTheme.titleMedium,
                              ),
                            ),
                            Text(entry.$1, style: textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
          .toList(growable: false),
    );
  }
}

class _ContinueListeningPanel extends ConsumerWidget {
  const _ContinueListeningPanel({
    required this.playback,
    required this.track,
  });

  final PlaybackSessionState playback;
  final TrackSummary track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final controller = ref.read(playbackControllerProvider.notifier);

    return VynlSurfacePanel(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(VynlSpacing.panelRadius),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const FullPlayerScreen(),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(VynlSpacing.md),
          child: Row(
            children: <Widget>[
              VynlArtwork(
                artworkPath: track.artworkPath,
                size: 52,
                fallbackIcon: playback.isPlaying
                    ? Icons.graphic_eq_rounded
                    : Icons.music_note_rounded,
                isActive: playback.isPlaying,
              ),
              const SizedBox(width: VynlSpacing.md),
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
                    const SizedBox(height: 2),
                    Text(
                      '${track.artist} · ${playback.statusLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatPlaybackDuration(playback.position)} / '
                      '${formatPlaybackDuration(track.duration)}',
                      style: VynlTypography.tabular(textTheme.labelSmall),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: playback.isPlaying
                    ? 'Pause playback'
                    : (playback.isCompleted
                          ? 'Replay track'
                          : 'Resume playback'),
                onPressed: controller.togglePlayPause,
                icon: Icon(
                  playback.isPlaying
                      ? Icons.pause_rounded
                      : (playback.isCompleted
                            ? Icons.replay_rounded
                            : Icons.play_arrow_rounded),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
