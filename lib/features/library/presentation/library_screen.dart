import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/core/theme/artwork_palette.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/backup/application/backup_controller.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/album_detail_screen.dart';
import 'package:vynl/features/library/presentation/artist_detail_screen.dart';
import 'package:vynl/features/library/presentation/duplicates_screen.dart';
import 'package:vynl/features/library/presentation/excluded_folders_screen.dart';
import 'package:vynl/features/library/presentation/folder_tree_screen.dart';
import 'package:vynl/features/library/presentation/library_track_tile.dart';
import 'package:vynl/features/library/presentation/track_actions_sheet.dart';
import 'package:vynl/features/online/presentation/online_library_view.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playlists/application/playlists_controller.dart';
import 'package:vynl/features/playlists/data/m3u_codec.dart';
import 'package:vynl/features/playlists/domain/custom_smart_rules.dart';
import 'package:vynl/features/playlists/domain/smart_playlists.dart';
import 'package:vynl/features/playlists/presentation/custom_smart_playlists_screen.dart';
import 'package:vynl/features/playlists/presentation/playlist_artwork.dart';
import 'package:vynl/features/playlists/presentation/playlist_detail_screen.dart';
import 'package:vynl/features/playlists/presentation/playlist_editor_sheet.dart';
import 'package:vynl/features/playlists/presentation/playlist_picker_sheet.dart';
import 'package:vynl/features/playlists/presentation/smart_playlist_detail_screen.dart';
import 'package:vynl/features/settings/application/visual_preferences.dart';
import 'package:vynl/features/settings/presentation/profile_summary_sheet.dart';

/// Virtualized personal library with Songs, Albums, Artists, Playlists,
/// Folders, Liked, sorting/filtering, and multi-select batch actions.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final TextEditingController _filterController = TextEditingController();
  final ScrollController _libraryScrollController = ScrollController();
  bool _selectionMode = false;
  bool _showOnlineLibrary = false;
  final Set<String> _selectedKeys = <String>{};

  @override
  void initState() {
    super.initState();
    _showOnlineLibrary = ref
            .read(localKeyValueStoreProvider)
            .getBool(StorageKeys.libraryShowOnline) ??
        false;
  }

  @override
  void dispose() {
    _filterController.dispose();
    _libraryScrollController.dispose();
    super.dispose();
  }

  Future<void> _cleanMissingFiles(LibraryController controller) async {
    final missing = await controller.findMissingFileTracks();
    if (!mounted) {
      return;
    }
    if (missing.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Clean missing files'),
          content: const Text('All indexed local files are present on disk.'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove missing entries?'),
        content: Text(
          '${missing.length} '
          '${missing.length == 1 ? 'track points' : 'tracks point'} '
          'to files no longer found on disk. Remove them from your library?',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await controller.removeMissingTracks(
        missing.map((t) => t.sourceKey).toList(growable: false),
      );
    }
  }

  List<LibraryTrack> _visibleTrackList(LibraryState state) {
    if (state.selectedSection == LibrarySection.liked) {
      return state.tracks
          .where((track) => track.isLiked)
          .toList(growable: false);
    }
    return state.tracks;
  }

  void _exitSelection() {
    setState(() {
      _selectionMode = false;
      _selectedKeys.clear();
    });
  }

  void _toggleSelection(String sourceKey) {
    setState(() {
      if (_selectedKeys.contains(sourceKey)) {
        _selectedKeys.remove(sourceKey);
        if (_selectedKeys.isEmpty) {
          _selectionMode = false;
        }
      } else {
        _selectionMode = true;
        _selectedKeys.add(sourceKey);
      }
    });
  }

  void _toggleSelectAll(List<LibraryTrack> tracks) {
    setState(() {
      if (_selectedKeys.length == tracks.length) {
        _selectedKeys.clear();
        _selectionMode = false;
      } else {
        _selectionMode = true;
        _selectedKeys
          ..clear()
          ..addAll(tracks.map((track) => track.sourceKey));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(libraryControllerProvider);
    final controller = ref.read(libraryControllerProvider.notifier);
    final playlistsState = ref.watch(playlistsControllerProvider);
    final disableBlur = ref.watch(
      visualAndScanPrefsProvider.select((p) => p.disableBlur),
    );
    final activeTrack = ref.watch(
      playbackControllerProvider.select((s) => s.track),
    );
    final activeTrackId = activeTrack?.id;
    final hasEmbeddedArt = activeTrack?.artworkPath != null &&
        activeTrack!.artworkPath!.isNotEmpty;
    final paletteAsync = ref.watch(
      artworkPaletteProvider(
        (
          artworkPath: activeTrack?.artworkPath,
          fallbackSeed: activeTrack != null
              ? '${activeTrack.album}|${activeTrack.artist}'
              : null,
        ),
      ),
    );
    final palette = paletteAsync.value ??
        ArtworkPalette.fallbackFor(
          colors,
          seed: activeTrack != null
              ? '${activeTrack.album}|${activeTrack.artist}'
              : null,
          preferFixedAccent: hasEmbeddedArt,
        );
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );
    final isTrackSection = state.selectedSection == LibrarySection.songs ||
        state.selectedSection == LibrarySection.liked;
    final visibleTracks = _visibleTrackList(state);
    final allSelected = visibleTracks.isNotEmpty &&
        _selectedKeys.length == visibleTracks.length;

    return Scaffold(
      appBar: _selectionMode && isTrackSection
          ? AppBar(
              leading: IconButton(
                tooltip: 'Cancel selection',
                onPressed: _exitSelection,
                icon: const Icon(Icons.close_rounded),
              ),
              title: Text('${_selectedKeys.length} selected'),
              actions: <Widget>[
                TextButton(
                  onPressed: () => _toggleSelectAll(visibleTracks),
                  child: Text(allSelected ? 'Deselect all' : 'Select all'),
                ),
              ],
            )
          : AppBar(
              title: const Text('Library'),
              actions: <Widget>[
                if (state.selectedSection == LibrarySection.playlists)
                  IconButton(
                    tooltip: 'New playlist',
                    onPressed: () => showPlaylistEditorSheet(context),
                    icon: const Icon(Icons.playlist_add_rounded),
                  )
                else if (isTrackSection && visibleTracks.isNotEmpty)
                  IconButton(
                    tooltip: 'Select songs',
                    onPressed: () => setState(() => _selectionMode = true),
                    icon: const Icon(Icons.checklist_rounded),
                  ),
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
                  tooltip: 'Library actions',
                  onSelected: (value) {
                    if (value == 'refresh') {
                      unawaited(controller.refresh(forceFullRescan: false));
                    } else if (value == 'full_rescan') {
                      unawaited(controller.refresh(forceFullRescan: true));
                    } else if (value == 'duplicates') {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const DuplicatesScreen(),
                        ),
                      );
                    } else if (value == 'clean_missing') {
                      unawaited(_cleanMissingFiles(controller));
                    }
                  },
                  itemBuilder: (context) => const <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(
                      value: 'refresh',
                      child: Text('Refresh library'),
                    ),
                    PopupMenuItem<String>(
                      value: 'full_rescan',
                      child: Text('Rescan all songs'),
                    ),
                    PopupMenuItem<String>(
                      value: 'duplicates',
                      child: Text('Find duplicates'),
                    ),
                    PopupMenuItem<String>(
                      value: 'clean_missing',
                      child: Text('Clean missing files'),
                    ),
                  ],
                ),
                const ProfileSettingsButton(),
                const SizedBox(width: VynlSpacing.xs),
              ],
            ),
      bottomNavigationBar: _selectionMode && isTrackSection
          ? SafeArea(
              child: Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: VynlSpacing.sm,
                  vertical: VynlSpacing.xs,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: <Widget>[
                    IconButton(
                      tooltip: 'Play next',
                      onPressed: () async {
                        final selected = visibleTracks
                            .where((t) => _selectedKeys.contains(t.sourceKey))
                            .map((t) => t.toTrackSummary())
                            .toList(growable: false);
                        await ref
                            .read(playbackControllerProvider.notifier)
                            .playNext(selected);
                        _exitSelection();
                      },
                      icon: const Icon(Icons.queue_play_next_rounded),
                    ),
                    IconButton(
                      tooltip: 'Add to queue',
                      onPressed: () async {
                        final selected = visibleTracks
                            .where((t) => _selectedKeys.contains(t.sourceKey))
                            .map((t) => t.toTrackSummary())
                            .toList(growable: false);
                        await ref
                            .read(playbackControllerProvider.notifier)
                            .addToQueue(selected);
                        _exitSelection();
                      },
                      icon: const Icon(Icons.add_to_queue_rounded),
                    ),
                    IconButton(
                      tooltip: 'Add to playlist',
                      onPressed: () async {
                        await showAddToPlaylistSheet(
                          context,
                          trackSourceKeys: _selectedKeys.toList(),
                        );
                        _exitSelection();
                      },
                      icon: const Icon(Icons.playlist_add_rounded),
                    ),
                    IconButton(
                      tooltip: 'Like selected',
                      onPressed: () async {
                        await controller.setTracksLikedBatch(
                          _selectedKeys.toList(),
                          isLiked: true,
                        );
                        _exitSelection();
                      },
                      icon: Icon(
                        Icons.favorite_rounded,
                        color: colors.accent,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: Stack(
        children: <Widget>[
          if (activeTrack != null && !disableBlur)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AmbientArtworkGlow(
                palette: palette,
                height: 220,
                intensity: 0.75,
              ),
            ),
          SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: VynlSpacing.maxContentWidth,
                ),
                child: RefreshIndicator(
                  onRefresh: () => controller.refresh(forceFullRescan: false),
                  child: CustomScrollView(
                    controller: _libraryScrollController,
                    slivers: <Widget>[
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          VynlSpacing.sm,
                          horizontalPadding,
                          0,
                        ),
                        sliver: SliverList.list(
                          children: <Widget>[
                            if (state.scanProgress.isScanning) ...<Widget>[
                              _ScanProgressBanner(progress: state.scanProgress),
                              const SizedBox(height: VynlSpacing.sm),
                            ],
                            if (state.errorMessage != null) ...<Widget>[
                              VynlSurfacePanel(
                                child: Row(
                                  children: <Widget>[
                                    Icon(
                                      Icons.error_outline_rounded,
                                      color: colors.error,
                                    ),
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
                              const SizedBox(height: VynlSpacing.sm),
                            ],
                            SegmentedButton<bool>(
                              segments: const <ButtonSegment<bool>>[
                                ButtonSegment<bool>(
                                  value: false,
                                  label: Text('Local'),
                                  icon: Icon(
                                    Icons.phone_android_rounded,
                                    size: 16,
                                  ),
                                ),
                                ButtonSegment<bool>(
                                  value: true,
                                  label: Text('Online'),
                                  icon: Icon(Icons.cloud_outlined, size: 16),
                                ),
                              ],
                              selected: <bool>{_showOnlineLibrary},
                              showSelectedIcon: false,
                              onSelectionChanged: (selection) {
                                final nextOnline = selection.first;
                                if (_selectionMode) {
                                  _exitSelection();
                                }
                                setState(
                                  () => _showOnlineLibrary = nextOnline,
                                );
                                unawaited(
                                  ref
                                      .read(localKeyValueStoreProvider)
                                      .setBool(
                                        StorageKeys.libraryShowOnline,
                                        nextOnline,
                                      ),
                                );
                              },
                            ),
                            const SizedBox(height: VynlSpacing.sm),
                            if (!_showOnlineLibrary) ...<Widget>[
                              _SectionPillsRow(
                                selectedSection: state.selectedSection,
                                onSelected: (section) {
                                  if (_selectionMode) {
                                    _exitSelection();
                                  }
                                  controller.setSection(section);
                                },
                              ),
                              const SizedBox(height: VynlSpacing.md),
                            ],
                          ],
                        ),
                      ),
                      if (_showOnlineLibrary)
                        OnlineLibrarySlivers(
                          horizontalPadding: horizontalPadding,
                        )
                      else
                        ..._buildSectionSlivers(
                          context,
                          state,
                          controller,
                          playlistsState,
                          activeTrackId,
                          visibleTracks,
                          horizontalPadding,
                        ),
                      const SliverToBoxAdapter(
                        child: SizedBox(height: 156),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (!_showOnlineLibrary &&
              state.selectedSection == LibrarySection.songs &&
              !_selectionMode &&
              visibleTracks.length >= 15 &&
              (state.filter.sortBy == LibrarySortOption.title ||
                  state.filter.sortBy == LibrarySortOption.artist))
            Positioned(
              right: 2,
              top: 120,
              bottom: 168,
              width: 88,
              child: _AlphaIndexRail(
                tracks: visibleTracks,
                sortBy: state.filter.sortBy,
                onJumpToIndex: (index) {
                  if (!_libraryScrollController.hasClients) {
                    return;
                  }
                  final targetOffset = (210.0 + index * 72.0).clamp(
                    0.0,
                    _libraryScrollController.position.maxScrollExtent,
                  );
                  _libraryScrollController.jumpTo(targetOffset);
                },
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildSectionSlivers(
    BuildContext context,
    LibraryState state,
    LibraryController controller,
    PlaylistsState playlistsState,
    String? activeTrackId,
    List<LibraryTrack> visibleTracks,
    double horizontalPadding,
  ) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;

    if (state.selectedSection == LibrarySection.playlists) {
      return _buildPlaylistsSlivers(
        context,
        playlistsState,
        horizontalPadding,
      );
    }

    if ((state.isLoading || state.scanProgress.isScanning) &&
        state.totalTrackCount == 0) {
      return <Widget>[
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          sliver: const SliverToBoxAdapter(
            child: VynlEmptyState(
              icon: Icons.sync_rounded,
              title: 'Scanning local library',
              message:
                  'Reading indexed tracks and audio metadata from this device.',
            ),
          ),
        ),
      ];
    }

    if (state.permissionStatus != MediaPermissionStatus.granted &&
        state.totalTrackCount == 0) {
      return <Widget>[
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          sliver: SliverToBoxAdapter(
            child: _PermissionStateCard(
              status: state.permissionStatus,
              onGrantAccess: () {
                unawaited(controller.requestPermissionAndScan());
              },
              onOpenSettings: () {
                unawaited(controller.openAppSettings());
              },
            ),
          ),
        ),
      ];
    }

    final showFilterBar = state.selectedSection == LibrarySection.songs ||
        state.selectedSection == LibrarySection.liked ||
        state.selectedSection == LibrarySection.albums ||
        state.selectedSection == LibrarySection.artists;

    final headerSlivers = <Widget>[
      if (showFilterBar)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            0,
            horizontalPadding,
            VynlSpacing.sm,
          ),
          sliver: SliverToBoxAdapter(
            child: _FilterAndSortBar(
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
          ),
        ),
    ];

    switch (state.selectedSection) {
      case LibrarySection.songs:
      case LibrarySection.liked:
        if (visibleTracks.isEmpty) {
          final isFiltered = state.filter.searchQuery.trim().isNotEmpty ||
              state.filter.genre != null;
          return <Widget>[
            ...headerSlivers,
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              sliver: SliverToBoxAdapter(
                child: VynlEmptyState(
                  icon: state.selectedSection == LibrarySection.liked
                      ? Icons.favorite_border_rounded
                      : Icons.library_music_outlined,
                  title: isFiltered
                      ? 'No matching tracks'
                      : (state.selectedSection == LibrarySection.liked
                          ? 'No liked songs yet'
                          : 'No music files indexed'),
                  message: isFiltered
                      ? 'Adjust your filter or clear the search text to view songs.'
                      : (state.selectedSection == LibrarySection.liked
                          ? 'Songs you like appear here.'
                          : 'Add audio files to your device or check excluded folders, then refresh.'),
                  action: isFiltered
                      ? OutlinedButton(
                          onPressed: () {
                            _filterController.clear();
                            unawaited(
                              controller.updateFilter(
                                const LibraryQueryFilter(),
                              ),
                            );
                          },
                          child: const Text('Clear filters'),
                        )
                      : OutlinedButton.icon(
                          onPressed: () {
                            unawaited(
                              controller.refresh(forceFullRescan: false),
                            );
                          },
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Scan library'),
                        ),
                ),
              ),
            ),
          ];
        }

        return <Widget>[
          ...headerSlivers,
          if (!_selectionMode)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                0,
                horizontalPadding,
                VynlSpacing.xs,
              ),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '${visibleTracks.length} '
                        '${visibleTracks.length == 1 ? 'song' : 'songs'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: VynlTypography.tabular(textTheme.labelSmall),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        unawaited(
                          ref
                              .read(playbackControllerProvider.notifier)
                              .playQueue(
                                visibleTracks
                                    .map((t) => t.toTrackSummary())
                                    .toList(growable: false),
                                initialIndex: 0,
                              ),
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.surfaceMuted,
                        foregroundColor: colors.inkPrimary,
                        minimumSize: const Size(64, 40),
                        tapTargetSize: MaterialTapTargetSize.padded,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                        ),
                        shape: const StadiumBorder(),
                        textStyle: textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Play'),
                    ),
                    const SizedBox(width: VynlSpacing.xs),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        final shuffled = List<LibraryTrack>.of(visibleTracks)
                          ..shuffle();
                        await ref
                            .read(playbackControllerProvider.notifier)
                            .playQueue(
                              shuffled
                                  .map((t) => t.toTrackSummary())
                                  .toList(growable: false),
                              initialIndex: 0,
                            );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.surfaceMuted,
                        foregroundColor: colors.inkPrimary,
                        minimumSize: const Size(64, 40),
                        tapTargetSize: MaterialTapTargetSize.padded,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                        ),
                        shape: const StadiumBorder(),
                        textStyle: textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      icon: const Icon(Icons.shuffle_rounded, size: 18),
                      label: const Text('Shuffle'),
                    ),
                  ],
                ),
              ),
            ),
          SliverList.builder(
            itemCount: visibleTracks.length,
            itemBuilder: (context, i) {
              final track = visibleTracks[i];
              return LibraryTrackTile(
                track: track,
                isSelected: track.sourceKey == activeTrackId,
                isSelectionMode: _selectionMode,
                isChecked: _selectedKeys.contains(track.sourceKey),
                onTap: () {
                  if (_selectionMode) {
                    _toggleSelection(track.sourceKey);
                    return;
                  }
                  unawaited(
                    ref.read(playbackControllerProvider.notifier).playQueue(
                          visibleTracks
                              .map((t) => t.toTrackSummary())
                              .toList(growable: false),
                          initialIndex: i,
                        ),
                  );
                },
                onLongPress: () => _toggleSelection(track.sourceKey),
                onMorePressed: _selectionMode
                    ? null
                    : () {
                        unawaited(
                          showTrackActionsSheet(
                            context,
                            track: track,
                            onToggleLike: () =>
                                controller.toggleTrackLiked(track),
                          ),
                        );
                      },
              );
            },
          ),
        ];

      case LibrarySection.albums:
        if (state.albums.isEmpty) {
          return <Widget>[
            ...headerSlivers,
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              sliver: const SliverToBoxAdapter(
                child: VynlEmptyState(
                  icon: Icons.album_outlined,
                  title: 'No albums indexed',
                  message:
                      'Albums appear automatically after scanning local music.',
                ),
              ),
            ),
          ];
        }
        return <Widget>[
          ...headerSlivers,
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 200,
                crossAxisSpacing: VynlSpacing.sm,
                mainAxisSpacing: VynlSpacing.sm,
                childAspectRatio: 0.78,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final album = state.albums[index];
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
                                    fallbackSeed:
                                        '${album.name}|${album.artist}',
                                    size: constraints.maxWidth <
                                            constraints.maxHeight
                                        ? constraints.maxWidth
                                        : constraints.maxHeight,
                                    fallbackIcon: Icons.album_outlined,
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
                            Text(
                              '${album.trackCount} '
                              '${album.trackCount == 1 ? 'song' : 'songs'}',
                              style: VynlTypography.tabular(
                                textTheme.labelSmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
                childCount: state.albums.length,
              ),
            ),
          ),
        ];

      case LibrarySection.artists:
        if (state.artists.isEmpty) {
          return <Widget>[
            ...headerSlivers,
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              sliver: const SliverToBoxAdapter(
                child: VynlEmptyState(
                  icon: Icons.person_outline_rounded,
                  title: 'No artists indexed',
                  message:
                      'Artists appear automatically after scanning local music.',
                ),
              ),
            ),
          ];
        }
        return <Widget>[
          ...headerSlivers,
          SliverList.separated(
            itemCount: state.artists.length,
            separatorBuilder: (context, index) => const Divider(),
            itemBuilder: (context, i) {
              final artist = state.artists[i];
              return InkWell(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ArtistDetailScreen(artist: artist),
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
                        artworkPath: artist.artworkPath,
                        fallbackSeed: artist.name,
                        size: 48,
                        borderRadius: 24,
                        fallbackIcon: Icons.person_outline_rounded,
                      ),
                      const SizedBox(width: VynlSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              artist.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              '${artist.albumCount} '
                              '${artist.albumCount == 1 ? 'album' : 'albums'} · '
                              '${artist.trackCount} '
                              '${artist.trackCount == 1 ? 'track' : 'tracks'}',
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
              );
            },
          ),
        ];

      case LibrarySection.folders:
        if (state.folders.isEmpty) {
          return <Widget>[
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              sliver: SliverToBoxAdapter(
                child: VynlEmptyState(
                  icon: Icons.folder_outlined,
                  title: 'No folders discovered',
                  message:
                      'Scan local audio or add custom folder exclusions manually.',
                  action: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ExcludedFoldersScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.folder_off_outlined),
                    label: const Text('Manage excluded folders'),
                  ),
                ),
              ),
            ),
          ];
        }
        final allExcluded = state.folders.every((folder) => folder.isExcluded);
        return <Widget>[
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              0,
              horizontalPadding,
              VynlSpacing.sm,
            ),
            sliver: SliverToBoxAdapter(
              child: Wrap(
                spacing: VynlSpacing.xs,
                runSpacing: VynlSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: () {
                      unawaited(
                        controller.setAllFoldersExcluded(
                          state.folders.map((f) => f.folderPath),
                          excluded: !allExcluded,
                        ),
                      );
                    },
                    icon: Icon(
                      allExcluded
                          ? Icons.deselect_rounded
                          : Icons.select_all_rounded,
                      size: 18,
                    ),
                    label: Text(
                      allExcluded ? 'Deselect all' : 'Select all',
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const FolderTreeScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.account_tree_outlined, size: 18),
                    label: const Text('Browse tree'),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ExcludedFoldersScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('Manage'),
                  ),
                ],
              ),
            ),
          ),
          SliverList.separated(
            itemCount: state.folders.length,
            separatorBuilder: (context, index) => const Divider(),
            itemBuilder: (context, i) {
              final folder = state.folders[i];
              return SwitchListTile(
                value: folder.isExcluded,
                onChanged: (excluded) {
                  unawaited(
                    controller.setFolderExcluded(
                      folder.folderPath,
                      excluded: excluded,
                    ),
                  );
                },
                title: Text(
                  folder.folderName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  folder.isExcluded
                      ? '${folder.folderPath} · Excluded'
                      : '${folder.folderPath} · ${folder.trackCount} '
                          '${folder.trackCount == 1 ? 'track' : 'tracks'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: VynlTypography.tabular(textTheme.bodySmall),
                ),
              );
            },
          ),
        ];

      case LibrarySection.playlists:
        return const <Widget>[];
    }
  }

  List<Widget> _buildPlaylistsSlivers(
    BuildContext context,
    PlaylistsState playlistsState,
    double horizontalPadding,
  ) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final controller = ref.read(playlistsControllerProvider.notifier);
    final playlists = playlistsState.filteredPlaylists;

    return <Widget>[
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          0,
          horizontalPadding,
          VynlSpacing.sm,
        ),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: VynlSpacing.xs,
                runSpacing: VynlSpacing.xs,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: () => showPlaylistEditorSheet(context),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('New playlist'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await ref
                          .read(backupFileBridgeProvider)
                          .pickBackupFile();
                      if (picked == null || picked.content.trim().isEmpty) {
                        return;
                      }
                      final allTracks =
                          ref.read(libraryControllerProvider).tracks;
                      final matched = M3uCodec.decodeAndMatch(
                        picked.content,
                        allTracks,
                      );
                      if (matched.isEmpty) {
                        return;
                      }
                      final baseName = picked.name
                          .replaceAll(
                            RegExp(r'\.(m3u8?|txt)$', caseSensitive: false),
                            '',
                          )
                          .trim();
                      final id = await controller.createPlaylist(
                        name: baseName.isEmpty ? 'Imported playlist' : baseName,
                      );
                      await controller.addTracksToPlaylist(
                        id,
                        matched.map((t) => t.sourceKey),
                      );
                    },
                    icon: const Icon(Icons.file_open_outlined, size: 18),
                    label: const Text('Import .m3u8'),
                  ),
                ],
              ),
              const SizedBox(height: VynlSpacing.md),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Smart lists',
                      style: textTheme.titleSmall?.copyWith(
                        color: colors.inkSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      unawaited(
                        showModalBottomSheet<void>(
                          context: context,
                          useSafeArea: true,
                          isScrollControlled: true,
                          builder: (_) => const CustomSmartRuleEditorSheet(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Rule'),
                  ),
                ],
              ),
              const SizedBox(height: VynlSpacing.xs),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: <Widget>[
                    for (final custom in ref.watch(customSmartRulesProvider))
                      Padding(
                        padding: const EdgeInsets.only(right: VynlSpacing.xs),
                        child: ActionChip(
                          avatar: Icon(
                            Icons.filter_alt_outlined,
                            size: 16,
                            color: colors.accent,
                          ),
                          label: Text(custom.name),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    CustomSmartRuleDetailScreen(rule: custom),
                              ),
                            );
                          },
                        ),
                      ),
                    for (final rule in SmartPlaylistRule.values)
                      Padding(
                        padding: const EdgeInsets.only(right: VynlSpacing.xs),
                        child: ActionChip(
                          avatar: Icon(
                            switch (rule) {
                              SmartPlaylistRule.neverPlayed =>
                                Icons.fiber_new_outlined,
                              SmartPlaylistRule.mostPlayedMonth =>
                                Icons.local_fire_department_outlined,
                              SmartPlaylistRule.recentlyAdded =>
                                Icons.schedule_rounded,
                              SmartPlaylistRule.longTracks =>
                                Icons.timelapse_rounded,
                              SmartPlaylistRule.losslessAudio =>
                                Icons.high_quality_outlined,
                            },
                            size: 16,
                            color: colors.inkPrimary,
                          ),
                          label: Text(rule.title),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    SmartPlaylistDetailScreen(rule: rule),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
              if (playlistsState.folders.isNotEmpty) ...<Widget>[
                const SizedBox(height: VynlSpacing.sm),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: <Widget>[
                      ChoiceChip(
                        label: const Text('All'),
                        selected: playlistsState.selectedFolderId == null,
                        onSelected: (_) => controller.selectFolderFilter(null),
                      ),
                      const SizedBox(width: VynlSpacing.xs),
                      for (final folder in playlistsState.folders) ...<Widget>[
                        ChoiceChip(
                          label: Text(folder.name),
                          selected:
                              playlistsState.selectedFolderId == folder.id,
                          onSelected: (_) =>
                              controller.selectFolderFilter(folder.id),
                        ),
                        const SizedBox(width: VynlSpacing.xs),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      if (playlists.isEmpty)
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          sliver: SliverToBoxAdapter(
            child: VynlEmptyState(
              icon: Icons.queue_music_rounded,
              title: 'No playlists yet',
              message: 'Create a playlist to organize your music.',
              action: FilledButton.icon(
                onPressed: () => showPlaylistEditorSheet(context),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create playlist'),
              ),
            ),
          ),
        )
      else
        SliverList.separated(
          itemCount: playlists.length,
          separatorBuilder: (context, index) => const Divider(),
          itemBuilder: (context, index) {
            final playlist = playlists[index];
            return ListTile(
              leading: PlaylistArtwork(
                customArtworkPath: playlist.artworkPath,
                previewArtPaths: playlist.previewArtPaths,
                size: 52,
              ),
              title: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (playlist.isPinned)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Icon(
                        Icons.push_pin_rounded,
                        size: 14,
                        color: colors.accent,
                      ),
                    ),
                ],
              ),
              subtitle: Text(
                '${playlist.trackCount} '
                '${playlist.trackCount == 1 ? 'song' : 'songs'}'
                '${playlist.description.isNotEmpty ? ' · ${playlist.description}' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: VynlTypography.tabular(textTheme.bodySmall),
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: colors.inkSecondary,
              ),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        PlaylistDetailScreen(playlistId: playlist.id),
                  ),
                );
              },
            );
          },
        ),
    ];
  }
}

class _AlphaIndexRail extends StatefulWidget {
  const _AlphaIndexRail({
    required this.tracks,
    required this.sortBy,
    required this.onJumpToIndex,
  });

  final List<LibraryTrack> tracks;
  final LibrarySortOption sortBy;
  final ValueChanged<int> onJumpToIndex;

  @override
  State<_AlphaIndexRail> createState() => _AlphaIndexRailState();
}

class _AlphaIndexRailState extends State<_AlphaIndexRail> {
  static const String _letters = '#ABCDEFGHIJKLMNOPQRSTUVWXYZ';

  String? _activeLetter;
  String _displayedLetter = '';
  int _activeSlot = -1;
  double _activeDy = 0;
  int? _lastJumpedIndex;

  Map<String, int> _buildIndexMap() {
    final map = <String, int>{};
    for (var i = 0; i < widget.tracks.length; i++) {
      final raw = (widget.sortBy == LibrarySortOption.artist
              ? widget.tracks[i].artist
              : widget.tracks[i].title)
          .trim()
          .toUpperCase();
      if (raw.isEmpty) {
        continue;
      }
      final ch = raw[0];
      final bucket =
          ch.compareTo('A') >= 0 && ch.compareTo('Z') <= 0 ? ch : '#';
      map.putIfAbsent(bucket, () => i);
    }
    return map;
  }

  int? _resolveNearestTarget(int slot, Map<String, int> indexMap) {
    final exact = indexMap[_letters[slot]];
    if (exact != null) {
      return exact;
    }
    for (var offset = 1; offset < _letters.length; offset++) {
      final prev = slot - offset;
      if (prev >= 0) {
        final match = indexMap[_letters[prev]];
        if (match != null) {
          return match;
        }
      }
      final next = slot + offset;
      if (next < _letters.length) {
        final match = indexMap[_letters[next]];
        if (match != null) {
          return match;
        }
      }
    }
    return null;
  }

  void _updateAtDy(double dy, double height, Map<String, int> indexMap) {
    if (height <= 0 || indexMap.isEmpty) {
      return;
    }
    final clampedDy = dy.clamp(0.0, height);
    final ratio = (clampedDy / height).clamp(0.0, 0.9999);
    final slot = (ratio * _letters.length).floor();
    final letter = _letters[slot];
    final target = _resolveNearestTarget(slot, indexMap);

    if (_activeLetter != letter || (_activeDy - clampedDy).abs() > 0.5) {
      setState(() {
        _activeLetter = letter;
        _displayedLetter = letter;
        _activeSlot = slot;
        _activeDy = clampedDy;
      });
    }
    if (target != null && target != _lastJumpedIndex) {
      _lastJumpedIndex = target;
      HapticFeedback.selectionClick();
      widget.onJumpToIndex(target);
    }
  }

  void _clearActive() {
    if (_activeLetter == null && _lastJumpedIndex == null) {
      return;
    }
    setState(() {
      _activeLetter = null;
      _activeSlot = -1;
      _lastJumpedIndex = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final animDuration =
        disableAnimations ? Duration.zero : const Duration(milliseconds: 120);
    final indexMap = _buildIndexMap();
    if (indexMap.length < 3) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        final bubbleTop = (_activeDy - 22).clamp(
          0.0,
          (height - 44).clamp(0.0, height),
        );

        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.centerRight,
          children: <Widget>[
            Positioned(
              right: 36,
              top: bubbleTop,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _activeLetter != null ? 1.0 : 0.0,
                  duration: animDuration,
                  child: AnimatedScale(
                    scale: _activeLetter != null ? 1.0 : 0.78,
                    duration: animDuration,
                    curve: Curves.easeOutCubic,
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.inkPrimary,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.24),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Text(
                        _displayedLetter,
                        style: TextStyle(
                          color: colors.canvas,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => _updateAtDy(
                  d.localPosition.dy,
                  height,
                  indexMap,
                ),
                onTapUp: (_) => _clearActive(),
                onTapCancel: _clearActive,
                onLongPressStart: (d) => _updateAtDy(
                  d.localPosition.dy,
                  height,
                  indexMap,
                ),
                onLongPressMoveUpdate: (d) => _updateAtDy(
                  d.localPosition.dy,
                  height,
                  indexMap,
                ),
                onLongPressEnd: (_) => _clearActive(),
                onLongPressCancel: _clearActive,
                onVerticalDragStart: (d) => _updateAtDy(
                  d.localPosition.dy,
                  height,
                  indexMap,
                ),
                onVerticalDragUpdate: (d) => _updateAtDy(
                  d.localPosition.dy,
                  height,
                  indexMap,
                ),
                onVerticalDragEnd: (_) => _clearActive(),
                onVerticalDragCancel: _clearActive,
                child: SizedBox(
                  width: 28,
                  height: height,
                  child: Center(
                    child: AnimatedContainer(
                      duration: animDuration,
                      width: _activeLetter != null ? 24 : 20,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: colors.canvas.withValues(
                          alpha: _activeLetter != null ? 0.82 : 0.40,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: _activeLetter != null
                            ? Border.all(
                                color: colors.border.withValues(alpha: 0.7),
                              )
                            : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: <Widget>[
                          for (var i = 0; i < _letters.length; i++)
                            Builder(
                              builder: (_) {
                                final ch = _letters[i];
                                final hasBucket = indexMap.containsKey(ch);
                                final distance = _activeSlot >= 0
                                    ? (i - _activeSlot).abs()
                                    : 99;
                                final isHeld = distance == 0;
                                final isNeighbor = distance == 1;
                                final fontSize = isHeld
                                    ? 13.0
                                    : isNeighbor
                                        ? 10.5
                                        : 9.0;
                                final color = isHeld
                                    ? colors.accent
                                    : isNeighbor
                                        ? colors.inkPrimary
                                        : hasBucket
                                            ? colors.inkPrimary
                                            : colors.inkSecondary.withValues(
                                                alpha: 0.35,
                                              );
                                return AnimatedDefaultTextStyle(
                                  duration: animDuration,
                                  style: TextStyle(
                                    fontSize: fontSize,
                                    height: 1.0,
                                    fontWeight: isHeld
                                        ? FontWeight.w800
                                        : hasBucket || isNeighbor
                                            ? FontWeight.w700
                                            : FontWeight.w400,
                                    color: color,
                                  ),
                                  child: Text(ch),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ScanProgressBanner extends StatelessWidget {
  const _ScanProgressBanner({required this.progress});

  final LibraryScanProgress progress;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return VynlSurfacePanel(
      padding: const EdgeInsets.all(VynlSpacing.sm),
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
          ? 'Open app settings to allow audio access.'
          : 'Allow access to audio files so Vynl can build your music library.',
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
              color: isSelected ? colors.inkPrimary : colors.surface,
              clipBehavior: Clip.antiAlias,
              shape: StadiumBorder(
                side: BorderSide(
                  color: isSelected ? colors.inkPrimary : colors.border,
                ),
              ),
              child: InkWell(
                onTap: () => onSelected(section),
                child: Container(
                  constraints: const BoxConstraints(
                    minHeight: VynlSpacing.minTouchTarget,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: VynlSpacing.md,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    section.label,
                    style: textTheme.labelMedium?.copyWith(
                      color: isSelected ? colors.canvas : colors.inkPrimary,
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
    final hasQuery = filterController.text.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: filterController,
                onChanged: onQueryChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText:
                      'Filter ${state.selectedSection.label.toLowerCase()}',
                  prefixIcon: Icon(
                    Icons.filter_list_rounded,
                    color: colors.inkSecondary,
                  ),
                  suffixIcon: hasQuery
                      ? IconButton(
                          tooltip: 'Clear filter',
                          onPressed: onClearQuery,
                          icon: const Icon(Icons.close_rounded),
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: VynlSpacing.xs),
            PopupMenuButton<LibrarySortOption>(
              tooltip: 'Sort library',
              initialValue: state.filter.sortBy,
              onSelected: onSortChanged,
              itemBuilder: (context) => LibrarySortOption.values
                  .map(
                    (option) => PopupMenuItem<LibrarySortOption>(
                      value: option,
                      child: Row(
                        children: <Widget>[
                          Expanded(child: Text(option.label)),
                          if (option == state.filter.sortBy)
                            Icon(
                              Icons.check_rounded,
                              size: 18,
                              color: colors.accent,
                            ),
                        ],
                      ),
                    ),
                  )
                  .toList(growable: false),
              child: Container(
                height: VynlSpacing.minTouchTarget,
                padding: const EdgeInsets.symmetric(horizontal: VynlSpacing.sm),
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
                    Icon(
                      Icons.sort_rounded,
                      size: 18,
                      color: colors.inkPrimary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      state.filter.sortBy.label,
                      style: textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: state.filter.direction == SortDirection.ascending
                  ? 'Sort descending'
                  : 'Sort ascending',
              onPressed: onToggleDirection,
              icon: Icon(
                state.filter.direction == SortDirection.ascending
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
                size: 20,
              ),
            ),
          ],
        ),
        if (state.genres.isNotEmpty &&
            (state.selectedSection == LibrarySection.songs ||
                state.selectedSection == LibrarySection.liked)) ...<Widget>[
          const SizedBox(height: VynlSpacing.xs),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: <Widget>[
                ChoiceChip(
                  label: const Text('All genres'),
                  selected: state.filter.genre == null,
                  onSelected: (_) => onGenreChanged(null),
                ),
                const SizedBox(width: VynlSpacing.xs),
                for (final genre in state.genres) ...<Widget>[
                  ChoiceChip(
                    label: Text(genre),
                    selected: state.filter.genre == genre,
                    onSelected: (_) => onGenreChanged(
                      state.filter.genre == genre ? null : genre,
                    ),
                  ),
                  const SizedBox(width: VynlSpacing.xs),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
