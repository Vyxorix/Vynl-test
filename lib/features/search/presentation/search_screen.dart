import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/settings/presentation/profile_summary_sheet.dart';
import 'package:vynl/features/sources/application/sources_providers.dart';
import 'package:vynl/features/sources/domain/music_source.dart';

/// Search screen querying only local indexed music and user-enabled sources.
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
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: VynlSpacing.md,
              ),
              children: <Widget>[
                TextField(
                  controller: _queryController,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) {
                    unawaited(_onQueryChanged(value));
                  },
                  decoration: InputDecoration(
                    hintText: 'Search local library or enabled sources',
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
                          'Scope: ${source.descriptor.displayName}',
                          style: textTheme.labelSmall,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: VynlSpacing.lg),
                if (trimmed.isEmpty)
                  const VynlEmptyState(
                    icon: Icons.manage_search_rounded,
                    title: 'Search your music',
                    message:
                        'Search queries only your locally indexed music and '
                        'sources you explicitly enable.',
                  )
                else if (_isSearching)
                  const Center(child: CircularProgressIndicator())
                else if (_results.isEmpty)
                  VynlEmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No matches for "$trimmed"',
                    message:
                        'No indexed tracks in your local library matched your query.',
                    action: OutlinedButton.icon(
                      onPressed: _clearQuery,
                      icon: const Icon(Icons.close_rounded),
                      label: const Text('Clear search'),
                    ),
                  )
                else ...<Widget>[
                  VynlSectionHeader(
                    title: 'Results',
                    trailing: Text(
                      '${_results.length} '
                      '${_results.length == 1 ? 'match' : 'matches'}',
                      style: VynlTypography.tabular(textTheme.labelSmall),
                    ),
                  ),
                  const SizedBox(height: VynlSpacing.sm),
                  VynlSurfacePanel(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: <Widget>[
                        for (var i = 0; i < _results.length; i++) ...<Widget>[
                          if (i > 0) const Divider(),
                          InkWell(
                            onTap: () {
                              ref
                                  .read(playbackControllerProvider.notifier)
                                  .loadTrack(
                                    _results[i].toTrackSummary(),
                                    autoPlay: false,
                                  );
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Loaded "${_results[i].title}"',
                                  ),
                                  duration: const Duration(seconds: 2),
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
                                    artworkPath: _results[i].artworkPath,
                                    size: 44,
                                  ),
                                  const SizedBox(width: VynlSpacing.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          _results[i].title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.bodyMedium?.copyWith(
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        Text(
                                          '${_results[i].artist} · ${_results[i].album}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: VynlSpacing.sm),
                                  Text(
                                    formatPlaybackDuration(
                                      _results[i].duration,
                                    ),
                                    style: VynlTypography.tabular(
                                      textTheme.labelSmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
