import 'dart:async';
import 'dart:convert';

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
import 'package:vynl/core/widgets/vynl_filter_chip.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/track_actions_sheet.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/online/presentation/online_artist_screen.dart';
import 'package:vynl/features/online/presentation/online_playlist_screen.dart';
import 'package:vynl/features/online/presentation/online_playlist_sheets.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/settings/application/visual_preferences.dart';
import 'package:vynl/features/settings/presentation/profile_summary_sheet.dart';
import 'package:vynl/features/sources/application/sources_providers.dart';
import 'package:vynl/features/sources/application/unified_search_service.dart';
import 'package:vynl/features/sources/data/local_music_source_provider.dart';

final recentSearchesControllerProvider =
    NotifierProvider<RecentSearchesController, List<String>>(
  RecentSearchesController.new,
);

/// Strictly on-device recent search history with single-item & clear-all removal.
class RecentSearchesController extends Notifier<List<String>> {
  static const int maxEntries = 12;

  @override
  List<String> build() {
    final raw = ref.watch(localKeyValueStoreProvider).getString(
          StorageKeys.recentSearchQueries,
        );
    if (raw == null || raw.isEmpty) {
      return const <String>[];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<Object?>) {
        return const <String>[];
      }
      return decoded
          .whereType<String>()
          .map((q) => q.trim())
          .where((q) => q.isNotEmpty)
          .take(maxEntries)
          .toList(growable: false);
    } on FormatException {
      return const <String>[];
    }
  }

  Future<void> addQuery(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final next = <String>[
      trimmed,
      ...state.where((item) => item.toLowerCase() != trimmed.toLowerCase()),
    ].take(maxEntries).toList(growable: false);
    await _persist(next);
  }

  Future<void> removeQuery(String query) async {
    final next = state
        .where((item) => item.toLowerCase() != query.toLowerCase())
        .toList(growable: false);
    await _persist(next);
  }

  Future<void> clearAll() async {
    await _persist(const <String>[]);
  }

  Future<void> _persist(List<String> next) async {
    await ref
        .read(localKeyValueStoreProvider)
        .setString(StorageKeys.recentSearchQueries, jsonEncode(next));
    if (ref.mounted) {
      state = next;
    }
  }
}

/// Unified, fault-isolated search screen with persistent local search history.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _queryController = TextEditingController();
  Timer? _onlineDebounce;
  String _query = '';
  String? _selectedHistoryItem;
  bool _isSearching = false;
  UnifiedSearchResult _result = const UnifiedSearchResult();
  int _searchTicket = 0;

  @override
  void dispose() {
    _onlineDebounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  void _clearQuery() {
    _onlineDebounce?.cancel();
    _queryController.clear();
    _searchTicket++;
    setState(() {
      _query = '';
      _selectedHistoryItem = null;
      _isSearching = false;
      _result = const UnifiedSearchResult();
    });
  }

  void _applyHistoryQuery(String query) {
    if (_selectedHistoryItem != null) {
      setState(() => _selectedHistoryItem = null);
      return;
    }
    _queryController.text = query;
    _queryController.selection = TextSelection.collapsed(offset: query.length);
    unawaited(_onQueryChanged(query, immediateOnline: true));
  }

  Future<void> _onQueryChanged(
    String value, {
    bool immediateOnline = false,
  }) async {
    _onlineDebounce?.cancel();
    final trimmed = value.trim();
    final ticket = ++_searchTicket;
    setState(() {
      _query = value;
      _selectedHistoryItem = null;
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

    final localProviders = providers
        .where((p) => !p.descriptor.capabilities.requiresNetwork)
        .toList(growable: false);
    final onlineProviders = providers
        .where((p) => p.descriptor.capabilities.requiresNetwork)
        .toList(growable: false);

    // Search local library immediately so typing feels instant.
    if (localProviders.isNotEmpty) {
      final localAggregated = await searchService.search(
        query: trimmed,
        providers: localProviders,
        offlineMode: offlineMode,
      );
      if (!mounted || ticket != _searchTicket) {
        return;
      }
      setState(() {
        _result = localAggregated;
        _isSearching =
            onlineProviders.isNotEmpty && !offlineMode && trimmed.length >= 2;
      });
    }

    // Debounce direct YouTube requests (650ms, min 2 chars) to prevent spam.
    if (onlineProviders.isEmpty || offlineMode || trimmed.length < 2) {
      if (mounted && ticket == _searchTicket) {
        setState(() => _isSearching = false);
      }
      return;
    }

    Future<void> runFullSearch() async {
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

    if (immediateOnline) {
      await runFullSearch();
    } else {
      _onlineDebounce = Timer(
        const Duration(milliseconds: 650),
        () => unawaited(runFullSearch()),
      );
    }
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
    final recentSearches = ref.watch(recentSearchesControllerProvider);
    final onlineState = ref.watch(onlineControllerProvider);
    final onlineCtrl = ref.read(onlineControllerProvider.notifier);
    final disableBlur = ref.watch(
      visualAndScanPrefsProvider.select((p) => p.disableBlur),
    );
    final playback = ref.watch(
      playbackControllerProvider.select(
        (s) => (
          track: s.track,
          showMini: s.shouldShowMiniPlayer,
        ),
      ),
    );
    final activeTrackId = playback.showMini ? playback.track?.id : null;
    final activeTrack = playback.track;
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
    final hasEmbeddedArt = activeTrack?.artworkPath != null &&
        activeTrack!.artworkPath!.isNotEmpty;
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
    final trimmed = _query.trim();
    final showSourceBadges = enabledSources.length > 1;
    final failures = _result.failures;
    final bottomDockClearance = playback.showMini ? 152.0 : 96.0;

    return Scaffold(
      backgroundColor: colors.canvas,
      body: Stack(
        children: <Widget>[
          if (activeTrack != null && !disableBlur)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AmbientArtworkGlow(
                palette: palette,
                height: 240,
                intensity: 0.72,
              ),
            ),
          SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: VynlSpacing.maxContentWidth,
                ),
                child: CustomScrollView(
                  slivers: <Widget>[
                    SliverPadding(
                      padding: EdgeInsetsDirectional.fromSTEB(
                        horizontalPadding,
                        VynlSpacing.xs,
                        horizontalPadding,
                        VynlSpacing.md,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Text('Search', style: textTheme.headlineSmall),
                                const Spacer(),
                                const ProfileSettingsButton(),
                              ],
                            ),
                            const SizedBox(height: VynlSpacing.sm),
                            TextField(
                              controller: _queryController,
                              textInputAction: TextInputAction.search,
                              onChanged: (value) {
                                unawaited(_onQueryChanged(value));
                              },
                              onSubmitted: (value) {
                                unawaited(
                                  ref
                                      .read(
                                        recentSearchesControllerProvider
                                            .notifier,
                                      )
                                      .addQuery(value),
                                );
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
                                    VynlFilterChip(
                                      label: const Text('All'),
                                      selected: selectedFilterIds.isEmpty,
                                      onSelected: (_) {
                                        unawaited(
                                          ref
                                              .read(
                                                sourceRegistryProvider.notifier,
                                              )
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
                                      VynlFilterChip(
                                        label: Text(
                                          source.descriptor.displayName,
                                        ),
                                        selected: selectedFilterIds
                                            .contains(source.descriptor.id),
                                        onSelected: (_) {
                                          unawaited(
                                            ref
                                                .read(
                                                  sourceRegistryProvider
                                                      .notifier,
                                                )
                                                .toggleSearchSourceFilter(
                                                  source.descriptor.id,
                                                )
                                                .then(
                                                  (_) =>
                                                      _onQueryChanged(_query),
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
                    if (trimmed.isEmpty &&
                        (recentSearches.isNotEmpty ||
                            (!downloadsState.offlineMode &&
                                (!onlineState.recommendations.isEmpty ||
                                    onlineState.isBackedOff))))
                      SliverPadding(
                        padding:
                            EdgeInsets.symmetric(horizontal: horizontalPadding),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              if (recentSearches.isNotEmpty) ...<Widget>[
                                VynlSectionHeader(
                                  title: 'Recent searches',
                                  trailing: TextButton(
                                    onPressed: () {
                                      setState(
                                        () => _selectedHistoryItem = null,
                                      );
                                      unawaited(
                                        ref
                                            .read(
                                              recentSearchesControllerProvider
                                                  .notifier,
                                            )
                                            .clearAll(),
                                      );
                                    },
                                    child: Text(
                                      'Clear all',
                                      style: textTheme.labelMedium?.copyWith(
                                        color: colors.accent,
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: VynlSpacing.xs,
                                  ),
                                  child: Text(
                                    'Hold any item to remove it',
                                    style: textTheme.labelSmall,
                                  ),
                                ),
                                VynlSurfacePanel(
                                  padding: EdgeInsets.zero,
                                  borderRadius: VynlSpacing.panelRadius,
                                  child: Column(
                                    children: <Widget>[
                                      for (var i = 0;
                                          i < recentSearches.length;
                                          i++) ...<Widget>[
                                        if (i > 0) const Divider(),
                                        _RecentSearchTile(
                                          query: recentSearches[i],
                                          isSelected: _selectedHistoryItem ==
                                              recentSearches[i],
                                          onTap: () => _applyHistoryQuery(
                                            recentSearches[i],
                                          ),
                                          onLongPress: () {
                                            setState(() {
                                              _selectedHistoryItem =
                                                  recentSearches[i];
                                            });
                                          },
                                          onRemove: () {
                                            final target = recentSearches[i];
                                            setState(
                                              () => _selectedHistoryItem = null,
                                            );
                                            unawaited(
                                              ref
                                                  .read(
                                                    recentSearchesControllerProvider
                                                        .notifier,
                                                  )
                                                  .removeQuery(target),
                                            );
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(height: VynlSpacing.lg),
                              ],
                              if (!downloadsState.offlineMode) ...<Widget>[
                                if (onlineState.isBackedOff &&
                                    onlineState.backoffMessage !=
                                        null) ...<Widget>[
                                  VynlSurfacePanel(
                                    child: Row(
                                      children: <Widget>[
                                        Icon(
                                          Icons.cloud_off_rounded,
                                          size: 18,
                                          color: colors.accent,
                                        ),
                                        const SizedBox(width: VynlSpacing.sm),
                                        Expanded(
                                          child: Text(
                                            onlineState.backoffMessage!,
                                            style: textTheme.bodySmall,
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () => unawaited(
                                            onlineCtrl.clearBackoffAndRetry(),
                                          ),
                                          child: const Text('Retry'),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: VynlSpacing.md),
                                ],
                                if (onlineState.recommendations.playlists
                                    .isNotEmpty) ...<Widget>[
                                  const VynlSectionHeader(
                                    title: 'Recommended playlists',
                                  ),
                                  const SizedBox(height: VynlSpacing.xs),
                                  SizedBox(
                                    height: 158,
                                    child: ListView.separated(
                                      scrollDirection: Axis.horizontal,
                                      itemCount: onlineState
                                          .recommendations.playlists.length,
                                      separatorBuilder: (context, index) =>
                                          const SizedBox(width: VynlSpacing.sm),
                                      itemBuilder: (context, index) {
                                        final pl = onlineState
                                            .recommendations.playlists[index];
                                        return InkWell(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          onTap: () {
                                            Navigator.of(context).push(
                                              MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    OnlinePlaylistScreen(
                                                  playlist: pl,
                                                ),
                                              ),
                                            );
                                          },
                                          child: SizedBox(
                                            width: 112,
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: <Widget>[
                                                VynlArtwork(
                                                  artworkPath:
                                                      pl.localThumbPath,
                                                  artworkUrl: pl.thumbnailUrl,
                                                  allowNetwork: downloadsState
                                                      .hasNetwork,
                                                  fallbackSeed: '${pl.title}|'
                                                      '${pl.uploader}',
                                                  size: 112,
                                                  borderRadius: 14,
                                                ),
                                                const SizedBox(
                                                  height: VynlSpacing.xs,
                                                ),
                                                Text(
                                                  pl.title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: textTheme.bodyMedium
                                                      ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                Text(
                                                  pl.uploader,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: textTheme.labelSmall,
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(height: VynlSpacing.md),
                                ],
                                if (onlineState.recommendations.songs
                                    .isNotEmpty) ...<Widget>[
                                  const VynlSectionHeader(
                                    title: 'Recommended songs',
                                  ),
                                  const SizedBox(height: VynlSpacing.xxs),
                                  for (var i = 0;
                                      i <
                                              onlineState.recommendations.songs
                                                  .length &&
                                          i < 6;
                                      i++)
                                    Builder(
                                      builder: (_) {
                                        final rec = onlineState
                                            .recommendations.songs[i];
                                        final isSaved = onlineState
                                            .completedDownloadsById
                                            .containsKey(rec.id);
                                        final isSaving = onlineState
                                            .activeDownloadIds
                                            .contains(rec.id);
                                        return ListTile(
                                          contentPadding: EdgeInsets.zero,
                                          leading: VynlArtwork(
                                            artworkPath: rec.localThumbPath,
                                            artworkUrl: rec.thumbnailUrl,
                                            allowNetwork:
                                                downloadsState.hasNetwork,
                                            fallbackSeed:
                                                '${rec.title}|${rec.artist}',
                                            size: 44,
                                            borderRadius: 10,
                                          ),
                                          title: Text(
                                            rec.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          subtitle: Text(
                                            rec.artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          trailing: isSaving
                                              ? const Padding(
                                                  padding: EdgeInsets.all(12),
                                                  child: SizedBox(
                                                    width: 16,
                                                    height: 16,
                                                    child:
                                                        CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                                  ),
                                                )
                                              : PopupMenuButton<String>(
                                                  tooltip: 'More options',
                                                  onSelected: (value) {
                                                    final summary =
                                                        rec.toTrackSummary(
                                                      localFilePath: onlineCtrl
                                                          .localFilePathForUrl(
                                                        rec.url,
                                                      ),
                                                    );
                                                    final playbackCtrl =
                                                        ref.read(
                                                      playbackControllerProvider
                                                          .notifier,
                                                    );
                                                    if (value == 'next') {
                                                      unawaited(
                                                        playbackCtrl.playNext(
                                                          <TrackSummary>[
                                                            summary,
                                                          ],
                                                        ),
                                                      );
                                                    } else if (value ==
                                                        'queue') {
                                                      unawaited(
                                                        playbackCtrl.addToQueue(
                                                          <TrackSummary>[
                                                            summary,
                                                          ],
                                                        ),
                                                      );
                                                    } else if (value ==
                                                        'offline') {
                                                      unawaited(
                                                        onlineCtrl
                                                            .downloadOnlineTrack(
                                                          rec,
                                                        ),
                                                      );
                                                    } else if (value ==
                                                        'like') {
                                                      unawaited(
                                                        onlineCtrl
                                                            .toggleLikeTrack(
                                                          rec,
                                                        ),
                                                      );
                                                    } else if (value ==
                                                        'playlist') {
                                                      unawaited(
                                                        showAddOnlineTrackToPlaylistSheet(
                                                          context,
                                                          track: rec,
                                                        ),
                                                      );
                                                    } else if (value ==
                                                            'artist' &&
                                                        rec.artistUrl != null) {
                                                      Navigator.of(context)
                                                          .push(
                                                        MaterialPageRoute<void>(
                                                          builder: (_) =>
                                                              OnlineArtistScreen(
                                                            artistUrl:
                                                                rec.artistUrl!,
                                                            artistName:
                                                                rec.artist,
                                                            initialThumbnailUrl:
                                                                rec.thumbnailUrl,
                                                          ),
                                                        ),
                                                      );
                                                    }
                                                  },
                                                  itemBuilder: (_) =>
                                                      <PopupMenuEntry<String>>[
                                                    const PopupMenuItem<String>(
                                                      value: 'next',
                                                      child: Text('Play next'),
                                                    ),
                                                    const PopupMenuItem<String>(
                                                      value: 'queue',
                                                      child:
                                                          Text('Add to queue'),
                                                    ),
                                                    PopupMenuItem<String>(
                                                      value: 'like',
                                                      child: Text(
                                                        onlineCtrl.isTrackLiked(
                                                          rec.id,
                                                        )
                                                            ? 'Remove from Liked'
                                                            : 'Add to Liked',
                                                      ),
                                                    ),
                                                    const PopupMenuItem<String>(
                                                      value: 'playlist',
                                                      child: Text(
                                                        'Add to playlist',
                                                      ),
                                                    ),
                                                    if (rec.artistUrl != null &&
                                                        rec.artistUrl!
                                                            .isNotEmpty)
                                                      const PopupMenuItem<
                                                          String>(
                                                        value: 'artist',
                                                        child:
                                                            Text('View artist'),
                                                      ),
                                                    PopupMenuItem<String>(
                                                      value: 'offline',
                                                      enabled: !isSaved,
                                                      child: Text(
                                                        isSaved
                                                            ? 'Saved offline'
                                                            : 'Make available offline',
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                          onTap: () {
                                            final recs = onlineState
                                                .recommendations.songs;
                                            final queue = recs
                                                .map(
                                                  (t) => t.toTrackSummary(
                                                    localFilePath: onlineCtrl
                                                        .localFilePathForUrl(
                                                      t.url,
                                                    ),
                                                  ),
                                                )
                                                .toList(growable: false);
                                            unawaited(
                                              ref
                                                  .read(
                                                    playbackControllerProvider
                                                        .notifier,
                                                  )
                                                  .playQueue(
                                                    queue,
                                                    initialIndex: i,
                                                  ),
                                            );
                                          },
                                        );
                                      },
                                    ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      )
                    else if (trimmed.isEmpty)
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
                    else ...<Widget>[
                      if (_isSearching)
                        const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.only(bottom: VynlSpacing.xs),
                            child: LinearProgressIndicator(minHeight: 2),
                          ),
                        ),
                      if (_result.isEmpty)
                        SliverPadding(
                          padding: EdgeInsets.symmetric(
                            horizontal: horizontalPadding,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: VynlEmptyState(
                              icon: Icons.search_off_rounded,
                              title: 'No matches for "$trimmed"',
                              message: failures.isNotEmpty
                                  ? 'Some sources could not be reached. '
                                      'Try again.'
                                  : 'No matching tracks, albums, or artists '
                                      'found.',
                              action: OutlinedButton.icon(
                                onPressed: _clearQuery,
                                icon: const Icon(Icons.close_rounded),
                                label: const Text('Clear search'),
                              ),
                            ),
                          ),
                        ),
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
                                style: VynlTypography.tabular(
                                  textTheme.labelSmall,
                                ),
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
                                item.sourceId !=
                                    LocalMusicSourceProvider.sourceId;
                            final subtitle = showLabel
                                ? '${item.artist} · ${item.sourceLabel}'
                                    '${match.hasDuplicateAcrossSources ? ' · Multiple sources' : ''}'
                                : '${item.artist} · ${item.album}';

                            return InkWell(
                              onTap: () {
                                unawaited(
                                  ref
                                      .read(
                                        recentSearchesControllerProvider
                                            .notifier,
                                      )
                                      .addQuery(trimmed),
                                );
                                unawaited(
                                  ref
                                      .read(playbackControllerProvider.notifier)
                                      .playQueue(
                                        _result.tracks
                                            .map(
                                              (m) => m.track.toTrackSummary(
                                                localFilePath: onlineCtrl
                                                    .localFilePathForTrack(
                                                  trackId: m.track.trackId,
                                                  url: m.track.streamUri,
                                                ),
                                              ),
                                            )
                                            .toList(growable: false),
                                        initialIndex: i,
                                      ),
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsetsDirectional.symmetric(
                                  horizontal: VynlSpacing.md,
                                  vertical: VynlSpacing.xs,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    VynlArtwork(
                                      artworkPath: item.artworkPath,
                                      artworkUrl: item.artworkUri,
                                      allowNetwork: downloadsState.hasNetwork,
                                      fallbackSeed:
                                          '${item.album}|${item.artist}',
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
                                            style:
                                                textTheme.bodyMedium?.copyWith(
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
                                    if (downloadsState.completedTrackKeys
                                        .contains(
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
                                    if (item.sourceId ==
                                        OnlineSourceConstants.sourceId)
                                      IconButton(
                                        tooltip: onlineState
                                                .completedDownloadsById
                                                .containsKey(item.trackId)
                                            ? 'Available offline'
                                            : 'Download track',
                                        onPressed: onlineState
                                                    .completedDownloadsById
                                                    .containsKey(
                                                  item.trackId,
                                                ) ||
                                                onlineState.activeDownloadIds
                                                    .contains(item.trackId)
                                            ? null
                                            : () => unawaited(
                                                  onlineCtrl
                                                      .downloadOnlineTrack(
                                                    OnlineTrack(
                                                      id: item.trackId,
                                                      url: item.streamUri ?? '',
                                                      title: item.title,
                                                      artist: item.artist,
                                                      durationMs: item.duration
                                                          .inMilliseconds,
                                                      thumbnailUrl:
                                                          item.artworkUri,
                                                      localThumbPath:
                                                          item.artworkPath,
                                                    ),
                                                  ),
                                                ),
                                        icon: onlineState.activeDownloadIds
                                                .contains(item.trackId)
                                            ? const SizedBox(
                                                width: 16,
                                                height: 16,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                ),
                                              )
                                            : Icon(
                                                onlineState
                                                        .completedDownloadsById
                                                        .containsKey(
                                                  item.trackId,
                                                )
                                                    ? Icons.offline_pin_rounded
                                                    : Icons.download_outlined,
                                                size: 19,
                                                color: colors.inkSecondary,
                                              ),
                                      ),
                                    IconButton(
                                      tooltip: 'More actions for ${item.title}',
                                      onPressed: () {
                                        final libraryMatch = ref
                                            .read(libraryControllerProvider)
                                            .tracks
                                            .where(
                                              (t) =>
                                                  t.sourceKey == item.trackId,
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
                                artworkUrl: album.artworkUri,
                                allowNetwork: downloadsState.hasNetwork,
                                fallbackSeed: '${album.title}|${album.artist}',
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
                                artworkUrl: artist.artworkUri,
                                allowNetwork: downloadsState.hasNetwork,
                                fallbackSeed: artist.name,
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
                    SliverToBoxAdapter(
                      child: SizedBox(height: bottomDockClearance),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentSearchTile extends StatelessWidget {
  const _RecentSearchTile({
    required this.query,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
    required this.onRemove,
  });

  final String query;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: VynlSpacing.minTouchTarget,
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: VynlSpacing.md,
            vertical: VynlSpacing.xs,
          ),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.history_rounded,
                size: 18,
                color: colors.inkSecondary,
              ),
              const SizedBox(width: VynlSpacing.sm),
              Expanded(
                child: Text(
                  query,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium,
                ),
              ),
              if (isSelected)
                OutlinedButton(
                  onPressed: onRemove,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.error,
                    side: BorderSide(color: colors.error),
                    padding: const EdgeInsets.symmetric(
                      horizontal: VynlSpacing.sm,
                    ),
                    minimumSize: const Size(48, 36),
                  ),
                  child: const Text('Remove'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
