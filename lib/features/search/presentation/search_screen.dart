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
import 'package:vynl/features/sources/domain/music_source.dart';

/// Fast, virtualized search screen across local library and enabled sources.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _queryController = TextEditingController();
  String _query = '';
  bool _isSearching = false;
  List<MusicSourceTrack> _results = const <MusicSourceTrack>[];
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
      _results = const <MusicSourceTrack>[];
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
        _results = const <MusicSourceTrack>[];
        _isSearching = false;
      });
      return;
    }

    final providers = ref.read(enabledMusicSourcesProvider);
    final aggregated = <MusicSourceTrack>[];
    for (final provider in providers) {
      if (!provider.descriptor.isEnabled) {
        continue;
      }
      final matches = await provider.search(trimmed);
      aggregated.addAll(matches);
    }

    if (!mounted || ticket != _searchTicket) {
      return;
    }

    setState(() {
      _results = aggregated;
      _isSearching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final sources = ref.watch(enabledMusicSourcesProvider);
    final downloadsState = ref.watch(downloadsControllerProvider);
    final activeTrackId = ref.watch(playbackControllerProvider).track?.id;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );
    final trimmed = _query.trim();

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
                        if (sources.length > 1) ...<Widget>[
                          const SizedBox(height: VynlSpacing.sm),
                          Wrap(
                            spacing: VynlSpacing.xs,
                            children: <Widget>[
                              for (final source in sources)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: VynlSpacing.sm,
                                    vertical: VynlSpacing.xxs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.surfaceMuted,
                                    borderRadius: BorderRadius.circular(
                                      VynlSpacing.artworkRadius,
                                    ),
                                    border: Border.all(color: colors.border),
                                  ),
                                  child: Text(
                                    source.descriptor.displayName,
                                    style: textTheme.labelSmall,
                                  ),
                                ),
                            ],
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
                else if (_results.isEmpty)
                  SliverPadding(
                    padding:
                        EdgeInsets.symmetric(horizontal: horizontalPadding),
                    sliver: SliverToBoxAdapter(
                      child: VynlEmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No matches for "$trimmed"',
                        message:
                            'No indexed tracks in your local library matched your query.',
                        action: OutlinedButton.icon(
                          onPressed: _clearQuery,
                          icon: const Icon(Icons.close_rounded),
                          label: const Text('Clear search'),
                        ),
                      ),
                    ),
                  )
                else ...<Widget>[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      0,
                      horizontalPadding,
                      VynlSpacing.xs,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: VynlSectionHeader(
                        title: 'Results',
                        trailing: Text(
                          '${_results.length} '
                          '${_results.length == 1 ? 'match' : 'matches'}',
                          style: VynlTypography.tabular(textTheme.labelSmall),
                        ),
                      ),
                    ),
                  ),
                  SliverList.separated(
                    itemCount: _results.length,
                    separatorBuilder: (context, index) => const Divider(),
                    itemBuilder: (context, i) {
                      final item = _results[i];
                      final isActive = item.trackId == activeTrackId;
                      return InkWell(
                        onTap: () {
                          unawaited(
                            ref
                                .read(playbackControllerProvider.notifier)
                                .playQueue(
                                  _results
                                      .map((t) => t.toTrackSummary())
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
                                  crossAxisAlignment: CrossAxisAlignment.start,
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
                                      '${item.artist} · ${item.album}',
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
                                      .where((t) => t.sourceKey == item.trackId)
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
                                            libraryControllerProvider.notifier,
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
