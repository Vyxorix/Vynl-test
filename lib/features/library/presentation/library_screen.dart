import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/album_detail_screen.dart';
import 'package:vynl/features/library/presentation/artist_detail_screen.dart';
import 'package:vynl/features/library/presentation/excluded_folders_screen.dart';
import 'package:vynl/features/library/presentation/library_track_tile.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/settings/presentation/profile_summary_sheet.dart';

/// Central personal music library supporting songs, albums, artists, and folders.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final TextEditingController _filterController = TextEditingController();

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(libraryControllerProvider);
    final controller = ref.read(libraryControllerProvider.notifier);
    final activeTrackId = ref.watch(playbackControllerProvider).track?.id;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Excluded folders',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ExcludedFoldersScreen(),
                ),
              );
            },
            icon: const Icon(Icons.folder_off_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: 'Library scan options',
            icon: const Icon(Icons.sync_rounded),
            onSelected: (value) {
              if (value == 'incremental') {
                unawaited(controller.refresh(forceFullRescan: false));
              } else if (value == 'full') {
                unawaited(controller.refresh(forceFullRescan: true));
              }
            },
            itemBuilder: (context) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'incremental',
                child: Text('Refresh library (incremental)'),
              ),
              PopupMenuItem<String>(
                value: 'full',
                child: Text('Full metadata rescan'),
              ),
            ],
          ),
          const ProfileSettingsButton(),
          const SizedBox(width: VynlSpacing.xs),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: VynlSpacing.maxContentWidth,
            ),
            child: RefreshIndicator(
              onRefresh: () => controller.refresh(forceFullRescan: false),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: VynlSpacing.md,
                ),
                children: <Widget>[
                  if (state.scanProgress.isScanning) ...<Widget>[
                    _ScanProgressBanner(progress: state.scanProgress),
                    const SizedBox(height: VynlSpacing.md),
                  ],
                  if (state.errorMessage != null) ...<Widget>[
                    VynlSurfacePanel(
                      child: Row(
                        children: <Widget>[
                          Icon(Icons.error_outline_rounded,
                              color: colors.error),
                          const SizedBox(width: VynlSpacing.sm),
                          Expanded(
                            child: Text(
                              state.errorMessage!,
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: VynlSpacing.md),
                  ],
                  _SectionPillsRow(
                    selectedSection: state.selectedSection,
                    onSelected: controller.setSection,
                  ),
                  const SizedBox(height: VynlSpacing.md),
                  if ((state.isLoading || state.scanProgress.isScanning) &&
                      state.totalTrackCount == 0)
                    const VynlEmptyState(
                      icon: Icons.sync_rounded,
                      title: 'Scanning local library',
                      message:
                          'Reading indexed tracks and audio metadata from this device.',
                    )
                  else if (state.permissionStatus !=
                          MediaPermissionStatus.granted &&
                      state.totalTrackCount == 0)
                    _PermissionStateCard(
                      status: state.permissionStatus,
                      onGrantAccess: () {
                        unawaited(controller.requestPermissionAndScan());
                      },
                      onOpenSettings: () {
                        unawaited(controller.openAppSettings());
                      },
                    )
                  else ...<Widget>[
                    if (state.selectedSection == LibrarySection.songs ||
                        state.selectedSection == LibrarySection.liked ||
                        state.selectedSection == LibrarySection.albums ||
                        state.selectedSection ==
                            LibrarySection.artists) ...<Widget>[
                      _FilterAndSortBar(
                        state: state,
                        filterController: _filterController,
                        onQueryChanged: (query) {
                          unawaited(controller.setSearchFilter(query));
                        },
                        onClearQuery: () {
                          _filterController.clear();
                          unawaited(controller.setSearchFilter(''));
                        },
                        onSortChanged: (sortOption) {
                          unawaited(controller.setSortOption(sortOption));
                        },
                        onToggleDirection: () {
                          unawaited(controller.toggleSortDirection());
                        },
                        onGenreChanged: (genre) {
                          unawaited(controller.setGenreFilter(genre));
                        },
                      ),
                      const SizedBox(height: VynlSpacing.md),
                    ],
                    _buildSectionContent(
                      context,
                      state,
                      controller,
                      activeTrackId,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionContent(
    BuildContext context,
    LibraryState state,
    LibraryController controller,
    String? activeTrackId,
  ) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;

    switch (state.selectedSection) {
      case LibrarySection.songs:
      case LibrarySection.liked:
        final tracks = state.selectedSection == LibrarySection.liked
            ? state.tracks
                .where((track) => track.isLiked)
                .toList(growable: false)
            : state.tracks;

        if (tracks.isEmpty) {
          final isFiltered = state.filter.searchQuery.trim().isNotEmpty ||
              state.filter.genre != null;
          return VynlEmptyState(
            icon: state.selectedSection == LibrarySection.liked
                ? Icons.favorite_border_rounded
                : Icons.library_music_outlined,
            title: isFiltered
                ? 'No matching tracks'
                : (state.selectedSection == LibrarySection.liked
                    ? 'No liked songs yet'
                    : 'No music files indexed'),
            message: isFiltered
                ? 'Adjust your filter or clear the search text to view tracks.'
                : (state.selectedSection == LibrarySection.liked
                    ? 'Tracks you favorite appear here and stay strictly on this device.'
                    : 'Add audio files to your device or review excluded folders, then refresh.'),
            action: isFiltered
                ? OutlinedButton(
                    onPressed: () {
                      _filterController.clear();
                      unawaited(
                        controller.updateFilter(const LibraryQueryFilter()),
                      );
                    },
                    child: const Text('Clear filters'),
                  )
                : OutlinedButton.icon(
                    onPressed: () {
                      unawaited(controller.refresh(forceFullRescan: false));
                    },
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Scan library'),
                  ),
          );
        }

        return VynlSurfacePanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              for (var i = 0; i < tracks.length; i++) ...<Widget>[
                if (i > 0) const Divider(),
                LibraryTrackTile(
                  track: tracks[i],
                  isSelected: tracks[i].sourceKey == activeTrackId,
                  onTap: () {
                    ref
                        .read(playbackControllerProvider.notifier)
                        .loadTrack(tracks[i].toTrackSummary(), autoPlay: false);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Loaded "${tracks[i].title}"'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                  onToggleLike: () {
                    unawaited(controller.toggleTrackLiked(tracks[i]));
                  },
                ),
              ],
            ],
          ),
        );

      case LibrarySection.albums:
        if (state.albums.isEmpty) {
          return const VynlEmptyState(
            icon: Icons.album_outlined,
            title: 'No albums indexed',
            message: 'Albums from your local audio collection appear here.',
          );
        }
        return _AlbumsView(albums: state.albums);

      case LibrarySection.artists:
        if (state.artists.isEmpty) {
          return const VynlEmptyState(
            icon: Icons.person_outline_rounded,
            title: 'No artists indexed',
            message: 'Artists from your local audio collection appear here.',
          );
        }
        return VynlSurfacePanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              for (var i = 0; i < state.artists.length; i++) ...<Widget>[
                if (i > 0) const Divider(),
                InkWell(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ArtistDetailScreen(artist: state.artists[i]),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: VynlSpacing.md,
                      vertical: VynlSpacing.sm,
                    ),
                    child: Row(
                      children: <Widget>[
                        VynlArtwork(
                          artworkPath: state.artists[i].artworkPath,
                          size: 44,
                          fallbackIcon: Icons.person_outline_rounded,
                        ),
                        const SizedBox(width: VynlSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                state.artists[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                '${state.artists[i].albumCount} '
                                '${state.artists[i].albumCount == 1 ? 'album' : 'albums'} · '
                                '${state.artists[i].trackCount} '
                                '${state.artists[i].trackCount == 1 ? 'track' : 'tracks'}',
                                style: VynlTypography.tabular(
                                  textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: colors.inkSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );

      case LibrarySection.folders:
        if (state.folders.isEmpty) {
          return VynlEmptyState(
            icon: Icons.folder_outlined,
            title: 'No audio folders yet',
            message: 'Folders containing scanned music appear here so you can '
                'exclude directories.',
            action: OutlinedButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ExcludedFoldersScreen(),
                  ),
                );
              },
              child: const Text('Configure folder path'),
            ),
          );
        }
        return VynlSurfacePanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              for (var i = 0; i < state.folders.length; i++) ...<Widget>[
                if (i > 0) const Divider(),
                SwitchListTile(
                  value: !state.folders[i].isExcluded,
                  onChanged: (included) {
                    unawaited(
                      controller.setFolderExcluded(
                        state.folders[i].folderPath,
                        excluded: !included,
                      ),
                    );
                  },
                  title: Text(
                    state.folders[i].folderName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitle: Text(
                    state.folders[i].isExcluded
                        ? '${state.folders[i].folderPath} · Excluded'
                        : '${state.folders[i].folderPath} · '
                            '${state.folders[i].trackCount} '
                            '${state.folders[i].trackCount == 1 ? 'track' : 'tracks'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: VynlTypography.tabular(textTheme.bodySmall),
                  ),
                ),
              ],
            ],
          ),
        );

      case LibrarySection.playlists:
        return const VynlEmptyState(
          icon: Icons.queue_music_rounded,
          title: 'No playlists yet',
          message:
              'Local playlist creation and M3U import/export arrive in Phase 4.',
        );
    }
  }
}

class _ScanProgressBanner extends StatelessWidget {
  const _ScanProgressBanner({required this.progress});

  final LibraryScanProgress progress;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return VynlSurfacePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            progress.phaseLabel.isNotEmpty
                ? progress.phaseLabel
                : 'Scanning local audio...',
            style: VynlTypography.tabular(textTheme.labelMedium),
          ),
          const SizedBox(height: VynlSpacing.xs),
          LinearProgressIndicator(value: progress.fraction),
        ],
      ),
    );
  }
}

class _PermissionStateCard extends StatelessWidget {
  const _PermissionStateCard({
    required this.status,
    required this.onGrantAccess,
    required this.onOpenSettings,
  });

  final MediaPermissionStatus status;
  final VoidCallback onGrantAccess;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final isPermanent = status == MediaPermissionStatus.permanentlyDenied;
    return VynlEmptyState(
      icon: Icons.lock_outline_rounded,
      title: isPermanent
          ? 'Audio permission disabled in settings'
          : 'Allow local audio access',
      message: isPermanent
          ? 'Vynl needs permission to read audio files on this device. '
              'Open app settings to enable audio access. All indexing stays on-device.'
          : 'Grant read access to local audio files so Vynl can index songs, '
              'albums, artists, and embedded artwork strictly on your device.',
      action: FilledButton.icon(
        onPressed: isPermanent ? onOpenSettings : onGrantAccess,
        icon: Icon(
          isPermanent ? Icons.settings_outlined : Icons.folder_open_rounded,
        ),
        label: Text(
          isPermanent ? 'Open App Settings' : 'Grant Audio Access',
        ),
      ),
    );
  }
}

class _SectionPillsRow extends StatelessWidget {
  const _SectionPillsRow({
    required this.selectedSection,
    required this.onSelected,
  });

  final LibrarySection selectedSection;
  final ValueChanged<LibrarySection> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;

    return SizedBox(
      height: VynlSpacing.minTouchTarget,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: LibrarySection.values.length,
        separatorBuilder: (context, index) =>
            const SizedBox(width: VynlSpacing.xs),
        itemBuilder: (context, index) {
          final section = LibrarySection.values[index];
          final isSelected = section == selectedSection;

          return Semantics(
            selected: isSelected,
            button: true,
            label: '${section.label} library category',
            child: Material(
              color: isSelected ? colors.accent : colors.surface,
              borderRadius: BorderRadius.circular(VynlSpacing.controlRadius),
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(VynlSpacing.controlRadius),
                side: BorderSide(
                  color: isSelected ? colors.accent : colors.border,
                ),
              ),
              child: InkWell(
                onTap: () => onSelected(section),
                child: Container(
                  constraints: const BoxConstraints(
                    minHeight: VynlSpacing.minTouchTarget,
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: VynlSpacing.md),
                  alignment: Alignment.center,
                  child: Text(
                    section.label,
                    style: textTheme.labelMedium?.copyWith(
                      color: isSelected ? colors.onAccent : colors.inkPrimary,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FilterAndSortBar extends StatelessWidget {
  const _FilterAndSortBar({
    required this.state,
    required this.filterController,
    required this.onQueryChanged,
    required this.onClearQuery,
    required this.onSortChanged,
    required this.onToggleDirection,
    required this.onGenreChanged,
  });

  final LibraryState state;
  final TextEditingController filterController;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClearQuery;
  final ValueChanged<LibrarySortOption> onSortChanged;
  final VoidCallback onToggleDirection;
  final ValueChanged<String?> onGenreChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final showTrackSortOptions =
        state.selectedSection == LibrarySection.songs ||
            state.selectedSection == LibrarySection.liked;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: filterController,
                onChanged: onQueryChanged,
                decoration: InputDecoration(
                  hintText:
                      'Filter ${state.selectedSection.label.toLowerCase()}',
                  prefixIcon: Icon(
                    Icons.filter_list_rounded,
                    color: colors.inkSecondary,
                  ),
                  suffixIcon: state.filter.searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear filter text',
                          onPressed: onClearQuery,
                          icon: const Icon(Icons.close_rounded),
                        )
                      : null,
                ),
              ),
            ),
            if (showTrackSortOptions) ...<Widget>[
              const SizedBox(width: VynlSpacing.xs),
              PopupMenuButton<LibrarySortOption>(
                tooltip: 'Sort tracks by',
                onSelected: onSortChanged,
                itemBuilder: (context) => LibrarySortOption.values
                    .map(
                      (option) => PopupMenuItem<LibrarySortOption>(
                        value: option,
                        child: Row(
                          children: <Widget>[
                            Icon(
                              option == state.filter.sortBy
                                  ? Icons.check_rounded
                                  : Icons.sort_rounded,
                              size: 18,
                              color: option == state.filter.sortBy
                                  ? colors.accent
                                  : colors.inkSecondary,
                            ),
                            const SizedBox(width: VynlSpacing.xs),
                            Text(option.label),
                          ],
                        ),
                      ),
                    )
                    .toList(growable: false),
                child: Container(
                  height: VynlSpacing.minTouchTarget,
                  padding:
                      const EdgeInsets.symmetric(horizontal: VynlSpacing.sm),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(
                      VynlSpacing.controlRadius,
                    ),
                    border: Border.all(color: colors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(Icons.sort_rounded,
                          size: 18, color: colors.inkPrimary),
                      const SizedBox(width: VynlSpacing.xxs),
                      Text(
                        state.filter.sortBy.label,
                        style: textTheme.labelMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(width: VynlSpacing.xxs),
            IconButton(
              tooltip: state.filter.direction == SortDirection.ascending
                  ? 'Sort descending'
                  : 'Sort ascending',
              onPressed: onToggleDirection,
              icon: Icon(
                state.filter.direction == SortDirection.ascending
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
              ),
            ),
          ],
        ),
        if (showTrackSortOptions && state.genres.isNotEmpty) ...<Widget>[
          const SizedBox(height: VynlSpacing.xs),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(right: VynlSpacing.xs),
                  child: ChoiceChip(
                    label: const Text('All genres'),
                    selected: state.filter.genre == null,
                    onSelected: (_) => onGenreChanged(null),
                  ),
                ),
                for (final genre in state.genres)
                  Padding(
                    padding: const EdgeInsets.only(right: VynlSpacing.xs),
                    child: ChoiceChip(
                      label: Text(genre),
                      selected: state.filter.genre == genre,
                      onSelected: (selected) {
                        onGenreChanged(selected ? genre : null);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _AlbumsView extends StatelessWidget {
  const _AlbumsView({required this.albums});

  final List<LibraryAlbum> albums;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colors = context.vynlColors;
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= VynlSpacing.expandedBreakpoint ? 3 : 2;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: VynlSpacing.sm,
        mainAxisSpacing: VynlSpacing.sm,
        childAspectRatio: 0.78,
      ),
      itemCount: albums.length,
      itemBuilder: (context, index) {
        final album = albums[index];
        return VynlSurfacePanel(
          padding: EdgeInsets.zero,
          child: InkWell(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AlbumDetailScreen(album: album),
                ),
              );
            },
            child: Padding(
              padding: const EdgeInsets.all(VynlSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) => Center(
                        child: VynlArtwork(
                          artworkPath: album.artworkPath,
                          size: constraints.maxHeight,
                          useEmblemFallback: true,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: VynlSpacing.xs),
                  Text(
                    album.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    album.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${album.trackCount} '
                    '${album.trackCount == 1 ? 'track' : 'tracks'}',
                    style: VynlTypography.tabular(
                      textTheme.labelSmall
                          ?.copyWith(color: colors.inkSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
