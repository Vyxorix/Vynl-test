import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/track_actions_sheet.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/settings/presentation/profile_summary_sheet.dart';
import 'package:vynl/features/sources/application/sources_providers.dart';
import 'package:vynl/features/sources/application/unified_search_service.dart';
import 'package:vynl/features/sources/data/local_music_source_provider.dart';

/// Unified, fault-isolated search screen across enabled music sources.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _queryController = TextEditingController();
  String _query = '';
  bool _isSearching = false;
  UnifiedSearchResult _result = const UnifiedSearchResult();
  int _searchTicket = 0;

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  void _clearQuery() {
    _queryController.clear();
    _searchTicket++;
    setState(() {
      _query = '';
      _isSearching = false;
      _result = const UnifiedSearchResult();
    });
  }

  Future<void> _onQueryChanged(String value) async {
    final trimmed = value.trim();
    final ticket = ++_searchTicket;
    setState(() {
      _query = value;
      _isSearching = trimmed.isNotEmpty;
    });

    if (trimmed.isEmpty) {
      setState(() {
        _result = const UnifiedSearchResult();
        _isSearching = false;
      });
      return;
    }

    final providers = ref.read(activeSearchSourcesProvider);
    final offlineMode = ref.read(downloadsControllerProvider).offlineMode;
    final searchService = ref.read(unifiedSearchServiceProvider);

    final aggregated = await searchService.search(
      query: trimmed,
      providers: providers,
      offlineMode: offlineMode,
    );

    if (!mounted || ticket != _searchTicket) {
      return;
    }

    ref
        .read(sourceRegistryProvider.notifier)
        .recordSearchOutcomes(aggregated.outcomes);

    setState(() {
      _result = aggregated;
      _isSearching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final enabledSources = ref.watch(enabledMusicSourcesProvider);
    final selectedFilterIds = ref.watch(
      sourceRegistryProvider.select((s) => s.selectedSearchSourceIds),
    );
    final downloadsState = ref.watch(downloadsControllerProvider);
    final activeTrackId = ref.watch(playbackControllerProvider).track?.id;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );
    final trimmed = _query.trim();
    final showSourceBadges = enabledSources.length > 1;
    final failures = _result.failures;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Search'),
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
            child: CustomScrollView(
              slivers: <Widget>[
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    VynlSpacing.sm,
                    horizontalPadding,
                    VynlSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        TextField(
                          controller: _queryController,
                          textInputAction: TextInputAction.search,
                          onChanged: (value) {
                            unawaited(_onQueryChanged(value));
                          },
                          decoration: InputDecoration(
                            hintText: 'Search songs, artists, albums',
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              color: colors.inkSecondary,
                            ),
                            suffixIcon: trimmed.isNotEmpty
                                ? IconButton(
                                    tooltip: 'Clear search query',
                                    onPressed: _clearQuery,
                                    icon: const Icon(Icons.close_rounded),
                                  )
                                : null,
                          ),
                        ),
                        if (downloadsState.offlineMode) ...<Widget>[
                          const SizedBox(height: VynlSpacing.xs),
                          Row(
                            children: <Widget>[
                              Icon(
                                Icons.cloud_off_rounded,
                                size: 15,
                                color: colors.inkSecondary,
                              ),
                              const SizedBox(width: VynlSpacing.xxs),
                              Text(
                                'Offline mode · local and saved music',
                                style: textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ],
                        if (enabledSources.length > 1) ...<Widget>[
                          const SizedBox(height: VynlSpacing.sm),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: <Widget>[
                                FilterChip(
                                  label: const Text('All'),
                                  selected: selectedFilterIds.isEmpty,
                                  onSelected: (_) {
                                    unawaited(
                                      ref
                                          .read(sourceRegistryProvider.notifier)
                                          .clearSearchSourceFilter()
                                          .then(
                                            (_) => _onQueryChanged(_query),
                                          ),
                                    );
                                  },
                                ),
                                for (final source
                                    in enabledSources) ...<Widget>[
                                  const SizedBox(width: VynlSpacing.xs),
                                  FilterChip(
                                    label: Text(source.descriptor.displayName),
                                    selected: selectedFilterIds
                                        .contains(source.descriptor.id),
                                    onSelected: (_) {
                                      unawaited(
                                        ref
                                            .read(
                                              sourceRegistryProvider.notifier,
                                            )
                                            .toggleSearchSourceFilter(
                                              source.descriptor.id,
                                            )
                                            .then(
                                              (_) => _onQueryChanged(_query),
                                            ),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        if (failures.isNotEmpty) ...<Widget>[
                          const SizedBox(height: VynlSpacing.xs),
                          for (final failure in failures)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Row(
                                children: <Widget>[
                                  Icon(
                                    failure.status ==
                                            ProviderSearchStatus.timeout
                                        ? Icons.timer_off_outlined
                                        : Icons.error_outline_rounded,
                                    size: 14,
                                    color: colors.error,
                                  ),
                                  const SizedBox(width: VynlSpacing.xxs),
                                  Expanded(
                                    child: Text(
                                      '${failure.displayName}: '
                                      '${failure.errorMessage ?? 'Unavailable'}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.labelSmall?.copyWith(
                                        color: colors.error,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (trimmed.isEmpty)
                  SliverPadding(
                    padding:
                        EdgeInsets.symmetric(horizontal: horizontalPadding),
                    sliver: const SliverToBoxAdapter(
                      child: VynlEmptyState(
                        icon: Icons.manage_search_rounded,
                        title: 'Search your music',
                        message:
                            'Find songs, artists, and albums in your library.',
                      ),
                    ),
                  )
                else if (_isSearching)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(VynlSpacing.xl),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  )
                else if (_result.isEmpty)
                  SliverPadding(
                    padding:
                        EdgeInsets.symmetric(horizontal: horizontalPadding),
                    sliver: SliverToBoxAdapter(
                      child: VynlEmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No matches for "$trimmed"',
                        message: failures.isNotEmpty
                            ? 'Some sources could not be reached. Try again.'
                            : 'No matching tracks, albums, or artists found.',
                        action: OutlinedButton.icon(
                          onPressed: _clearQuery,
                          icon: const Icon(Icons.close_rounded),
                          label: const Text('Clear search'),
                        ),
                      ),
                    ),
                  )
                else ...<Widget>[
                  if (_result.tracks.isNotEmpty) ...<Widget>[
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        0,
                        horizontalPadding,
                        VynlSpacing.xs,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: VynlSectionHeader(
                          title: 'Songs',
                          trailing: Text(
                            '${_result.tracks.length} '
                            '${_result.tracks.length == 1 ? 'match' : 'matches'}',
                            style: VynlTypography.tabular(textTheme.labelSmall),
                          ),
                        ),
                      ),
                    ),
                    SliverList.separated(
                      itemCount: _result.tracks.length,
                      separatorBuilder: (context, index) => const Divider(),
                      itemBuilder: (context, i) {
                        final match = _result.tracks[i];
                        final item = match.track;
                        final isActive = item.trackId == activeTrackId;
                        final showLabel = showSourceBadges ||
                            item.sourceId != LocalMusicSourceProvider.sourceId;
                        final subtitle = showLabel
                            ? '${item.artist} · ${item.sourceLabel}'
                                '${match.hasDuplicateAcrossSources ? ' · Multiple sources' : ''}'
                            : '${item.artist} · ${item.album}';

                        return InkWell(
                          onTap: () {
                            unawaited(
                              ref
                                  .read(playbackControllerProvider.notifier)
                                  .playQueue(
                                    _result.tracks
                                        .map((m) => m.track.toTrackSummary())
                                        .toList(growable: false),
                                    initialIndex: i,
                                  ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: VynlSpacing.md,
                              vertical: VynlSpacing.xs,
                            ),
                            child: Row(
                              children: <Widget>[
                                VynlArtwork(
                                  artworkPath: item.artworkPath,
                                  size: 48,
                                  isActive: isActive,
                                ),
                                const SizedBox(width: VynlSpacing.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodyMedium?.copyWith(
                                          fontWeight: isActive
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                          color: isActive
                                              ? colors.accent
                                              : colors.inkPrimary,
                                        ),
                                      ),
                                      Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: VynlSpacing.xs),
                                if (downloadsState.completedTrackKeys.contains(
                                  DownloadRecord.composeTrackKey(
                                    item.sourceId,
                                    item.trackId,
                                  ),
                                )) ...<Widget>[
                                  Semantics(
                                    label: 'Available offline',
                                    child: Icon(
                                      Icons.offline_pin_outlined,
                                      size: 16,
                                      color: colors.inkSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: VynlSpacing.xxs),
                                ],
                                Text(
                                  formatPlaybackDuration(item.duration),
                                  style: VynlTypography.tabular(
                                    textTheme.labelSmall,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'More actions for ${item.title}',
                                  onPressed: () {
                                    final libraryMatch = ref
                                        .read(libraryControllerProvider)
                                        .tracks
                                        .where(
                                          (t) => t.sourceKey == item.trackId,
                                        )
                                        .firstOrNull;
                                    final track = libraryMatch ??
                                        LibraryTrack(
                                          sourceKey: item.trackId,
                                          contentUri: item.contentUri ?? '',
                                          filePath: item.filePath ?? '',
                                          folderPath: '/',
                                          title: item.title,
                                          artist: item.artist,
                                          album: item.album,
                                          duration: item.duration,
                                          artworkPath: item.artworkPath,
                                          dateAddedMs: 0,
                                          dateModifiedMs: 0,
                                          fileSizeBytes: 0,
                                        );
                                    unawaited(
                                      showTrackActionsSheet(
                                        context,
                                        track: track,
                                        onToggleLike: () => ref
                                            .read(
                                              libraryControllerProvider
                                                  .notifier,
                                            )
                                            .toggleTrackLiked(track),
                                      ),
                                    );
                                  },
                                  icon: Icon(
                                    Icons.more_vert_rounded,
                                    size: 20,
                                    color: colors.inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  if (_result.albums.isNotEmpty) ...<Widget>[
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        VynlSpacing.md,
                        horizontalPadding,
                        VynlSpacing.xs,
                      ),
                      sliver: const SliverToBoxAdapter(
                        child: VynlSectionHeader(title: 'Albums'),
                      ),
                    ),
                    SliverList.separated(
                      itemCount: _result.albums.length,
                      separatorBuilder: (context, index) => const Divider(),
                      itemBuilder: (context, i) {
                        final album = _result.albums[i];
                        return ListTile(
                          leading: VynlArtwork(
                            artworkPath: album.artworkPath,
                            size: 44,
                          ),
                          title: Text(
                            album.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            showSourceBadges
                                ? '${album.artist} · ${album.sourceLabel}'
                                : album.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      },
                    ),
                  ],
                  if (_result.artists.isNotEmpty) ...<Widget>[
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        VynlSpacing.md,
                        horizontalPadding,
                        VynlSpacing.xs,
                      ),
                      sliver: const SliverToBoxAdapter(
                        child: VynlSectionHeader(title: 'Artists'),
                      ),
                    ),
                    SliverList.separated(
                      itemCount: _result.artists.length,
                      separatorBuilder: (context, index) => const Divider(),
                      itemBuilder: (context, i) {
                        final artist = _result.artists[i];
                        return ListTile(
                          leading: VynlArtwork(
                            artworkPath: artist.artworkPath,
                            size: 44,
                          ),
                          title: Text(
                            artist.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            showSourceBadges
                                ? '${artist.trackCount} '
                                    '${artist.trackCount == 1 ? 'song' : 'songs'} · '
                                    '${artist.sourceLabel}'
                                : '${artist.trackCount} '
                                    '${artist.trackCount == 1 ? 'song' : 'songs'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      },
                    ),
                  ],
                ],
                const SliverToBoxAdapter(
                  child: SizedBox(height: VynlSpacing.xl),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
