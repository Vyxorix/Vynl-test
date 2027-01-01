import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Displays an online artist's tracks with multi-select and Select all so
/// users can make selected tracks (or all tracks) available offline and store
/// them as an editable artist playlist inside Library → Online.
class OnlineArtistScreen extends ConsumerStatefulWidget {
  const OnlineArtistScreen({
    required this.artistUrl,
    required this.artistName,
    this.initialThumbnailUrl,
    super.key,
  });

  final String artistUrl;
  final String artistName;
  final String? initialThumbnailUrl;

  @override
  ConsumerState<OnlineArtistScreen> createState() => _OnlineArtistScreenState();
}

class _OnlineArtistScreenState extends ConsumerState<OnlineArtistScreen> {
  OnlineArtist? _artist;
  bool _loading = true;
  bool _savingBatch = false;
  final Set<String> _selectedIds = <String>{};
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final loaded = await ref
        .read(onlineControllerProvider.notifier)
        .loadArtist(widget.artistUrl);
    if (!mounted) return;
    setState(() {
      _artist = loaded;
      _loading = false;
    });
  }

  void _toggleSelectAll(List<OnlineTrack> tracks) {
    setState(() {
      if (_selectedIds.length == tracks.length) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(tracks.map((t) => t.id));
      }
    });
  }

  Future<void> _saveSelectedOffline(
    OnlineArtist artist,
    List<OnlineTrack> tracks,
  ) async {
    final chosen = tracks
        .where((t) => _selectedIds.contains(t.id))
        .toList(growable: false);
    if (chosen.isEmpty) return;
    setState(() {
      _savingBatch = true;
      _statusMessage = null;
    });
    final count = await ref
        .read(onlineControllerProvider.notifier)
        .saveArtistSelectionOffline(artist: artist, selectedTracks: chosen);
    if (!mounted) return;
    setState(() {
      _savingBatch = false;
      _selectedIds.clear();
      _statusMessage = count > 0
          ? 'Saved $count ${count == 1 ? 'song' : 'songs'} offline in '
              '"${artist.name}".'
          : 'Could not save selected songs offline right now.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final onlineState = ref.watch(onlineControllerProvider);
    final onlineCtrl = ref.read(onlineControllerProvider.notifier);
    final allowNetwork = !ref.watch(
      downloadsControllerProvider.select((d) => d.offlineMode),
    );
    final artist = _artist ??
        OnlineArtist(
          id: widget.artistUrl,
          url: widget.artistUrl,
          name: widget.artistName,
          thumbnailUrl: widget.initialThumbnailUrl,
        );
    final tracks = artist.tracks;
    final allSelected =
        tracks.isNotEmpty && _selectedIds.length == tracks.length;
    final queue = tracks
        .map(
          (t) => t.toTrackSummary(
            localFilePath: onlineCtrl.localFilePathForUrl(t.url),
          ),
        )
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          artist.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          if (tracks.isNotEmpty)
            TextButton(
              onPressed: _savingBatch ? null : () => _toggleSelectAll(tracks),
              child: Text(allSelected ? 'Deselect all' : 'Select all'),
            ),
        ],
      ),
      bottomNavigationBar: _selectedIds.isNotEmpty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(VynlSpacing.md),
                child: FilledButton.icon(
                  onPressed: _savingBatch
                      ? null
                      : () => unawaited(_saveSelectedOffline(artist, tracks)),
                  icon: _savingBatch
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.onAccent,
                          ),
                        )
                      : const Icon(Icons.offline_pin_outlined),
                  label: Text(
                    _savingBatch
                        ? 'Saving offline...'
                        : 'Make available offline (${_selectedIds.length})',
                  ),
                ),
              ),
            )
          : null,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : tracks.isEmpty
                ? const VynlEmptyState(
                    icon: Icons.person_outline_rounded,
                    title: 'No songs found',
                    message: 'Could not load songs for this artist right now.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 120),
                    itemCount: tracks.length + 1,
                    itemBuilder: (_, index) {
                      if (index == 0) {
                        return Padding(
                          padding: const EdgeInsets.all(VynlSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  VynlArtwork(
                                    artworkUrl: artist.thumbnailUrl ??
                                        tracks.first.thumbnailUrl,
                                    allowNetwork: allowNetwork,
                                    size: 76,
                                    borderRadius: 38,
                                    fallbackSeed: artist.name,
                                  ),
                                  const SizedBox(width: VynlSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          artist.name,
                                          style: textTheme.titleLarge,
                                        ),
                                        Text(
                                          '${tracks.length} songs · Tap '
                                          'checkboxes to save as playlist',
                                          style: textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (_statusMessage != null) ...<Widget>[
                                const SizedBox(height: VynlSpacing.sm),
                                Text(
                                  _statusMessage!,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.accent,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      }
                      final i = index - 1;
                      final track = tracks[i];
                      final isSelected = _selectedIds.contains(track.id);
                      final isSaved = onlineState.completedDownloadsById
                          .containsKey(track.id);
                      final durText = formatPlaybackDuration(
                        Duration(milliseconds: track.durationMs),
                      );
                      return ListTile(
                        leading: VynlArtwork(
                          artworkPath: track.localThumbPath,
                          artworkUrl: track.thumbnailUrl,
                          allowNetwork: allowNetwork,
                          size: 46,
                          borderRadius: 10,
                          fallbackSeed: '${track.title}|${track.artist}',
                        ),
                        title: Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          isSaved ? 'Saved offline · $durText' : durText,
                          style: VynlTypography.tabular(textTheme.bodySmall),
                        ),
                        trailing: Checkbox(
                          value: isSelected,
                          onChanged: _savingBatch
                              ? null
                              : (checked) {
                                  setState(() {
                                    if (checked == true) {
                                      _selectedIds.add(track.id);
                                    } else {
                                      _selectedIds.remove(track.id);
                                    }
                                  });
                                },
                        ),
                        onTap: () {
                          if (_selectedIds.isNotEmpty) {
                            setState(() {
                              if (isSelected) {
                                _selectedIds.remove(track.id);
                              } else {
                                _selectedIds.add(track.id);
                              }
                            });
                            return;
                          }
                          unawaited(
                            ref
                                .read(playbackControllerProvider.notifier)
                                .playQueue(queue, initialIndex: i),
                          );
                        },
                      );
                    },
                  ),
      ),
    );
  }
}
