import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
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
                    colors: colors,
                  ),
                ],
                const SizedBox(height: VynlSpacing.lg),
                const VynlSectionHeader(title: 'Personal library'),
                const SizedBox(height: VynlSpacing.sm),
                VynlEmptyState(
                  icon: Icons.album_outlined,
                  title: 'No local music indexed yet',
                  message:
                      'Recently played tracks, liked songs, playlists, '
                      'albums, artists, and recently added music appear here '
                      'once local media indexing is enabled.',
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

class _ContinueListeningPanel extends ConsumerWidget {
  const _ContinueListeningPanel({
    required this.playback,
    required this.track,
    required this.colors,
  });

  final PlaybackSessionState playback;
  final TrackSummary track;
  final VynlColors colors;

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
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: colors.surfaceMuted,
                  borderRadius: BorderRadius.circular(
                    VynlSpacing.artworkRadius,
                  ),
                  border: Border.all(color: colors.border),
                ),
                child: Icon(
                  playback.isPlaying
                      ? Icons.graphic_eq_rounded
                      : Icons.music_note_rounded,
                  color: playback.isPlaying ? colors.accent : colors.inkPrimary,
                ),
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
