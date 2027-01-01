import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/lyrics/application/lyrics_controller.dart';
import 'package:vynl/features/lyrics/domain/lyrics_models.dart';
import 'package:vynl/features/lyrics/presentation/lyrics_sync_editor_screen.dart';
import 'package:vynl/features/lyrics/presentation/metadata_editor_sheet.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Full-screen lyrics view supporting synced LRC playback, tap-to-seek, timing
/// offsets, optional genuine translations, offline cache, and manual editing.
class FullLyricsScreen extends ConsumerStatefulWidget {
  const FullLyricsScreen({
    required this.track,
    super.key,
  });

  final TrackSummary track;

  @override
  ConsumerState<FullLyricsScreen> createState() => _FullLyricsScreenState();
}

class _FullLyricsScreenState extends ConsumerState<FullLyricsScreen> {
  final ScrollController _scrollController = ScrollController();
  String? _loadedTrackId;
  int _lastActiveIndex = -1;

  @override
  void initState() {
    super.initState();
    _loadedTrackId = widget.track.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
          ref.read(lyricsControllerProvider.notifier).loadCachedForTrack(
                widget.track.id,
                filePath: widget.track.filePath,
                track: widget.track,
              ),
        );
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _syncScroll(int activeIndex, bool disableAnimations) {
    if (activeIndex == _lastActiveIndex || activeIndex < 0) {
      return;
    }
    _lastActiveIndex = activeIndex;
    if (!_scrollController.hasClients) {
      return;
    }
    final targetOffset = ((activeIndex - 2) * 56.0).clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    if (disableAnimations) {
      _scrollController.jumpTo(targetOffset);
    } else {
      unawaited(
        _scrollController.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  Future<void> _openEditorSheet(
    TrackSummary track,
    LyricsDocument? current,
  ) async {
    final initialText = current?.syncedLrc ?? current?.plainLyrics ?? '';
    final saved = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _LyricsEditorSheet(initialText: initialText),
    );
    if (saved != null && saved.trim().isNotEmpty && mounted) {
      await ref.read(lyricsControllerProvider.notifier).saveManualLyrics(
            trackSourceKey: track.id,
            rawText: saved,
          );
    }
  }

  Future<void> _showCandidatesSheet(TrackSummary track) async {
    final candidates = ref.read(lyricsControllerProvider).candidates;
    if (candidates.isEmpty) {
      return;
    }
    final picked = await showModalBottomSheet<LyricsLookupCandidate>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(VynlSpacing.md),
          children: <Widget>[
            Text(
              'Choose lyrics match',
              style: Theme.of(sheetContext).textTheme.titleMedium,
            ),
            const SizedBox(height: VynlSpacing.sm),
            for (final candidate in candidates)
              ListTile(
                title: Text(candidate.trackName),
                subtitle: Text(
                  '${candidate.artistName}'
                  '${candidate.hasSynced ? ' · Synced' : ''}'
                  '${!candidate.hasSynced && candidate.isInstrumental ? ' · Instrumental' : ''}'
                  '${!candidate.hasSynced && !candidate.isInstrumental ? ' · Plain' : ''}',
                ),
                onTap: () => Navigator.of(sheetContext).pop(candidate),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      await ref
          .read(lyricsControllerProvider.notifier)
          .applyCandidate(track.id, picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final playbackState = ref.watch(playbackControllerProvider);
    final activeTrack = playbackState.track ?? widget.track;
    final isSameAsPlayer = playbackState.track?.id == activeTrack.id;

    if (_loadedTrackId != activeTrack.id) {
      _loadedTrackId = activeTrack.id;
      _lastActiveIndex = -1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(
            ref.read(lyricsControllerProvider.notifier).loadCachedForTrack(
                  activeTrack.id,
                  filePath: activeTrack.filePath,
                  track: activeTrack,
                ),
          );
        }
      });
    }

    final lyricsState = ref.watch(lyricsControllerProvider);
    final controller = ref.read(lyricsControllerProvider.notifier);
    final downloads = ref.watch(downloadsControllerProvider);
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final doc = lyricsState.document?.trackSourceKey == activeTrack.id
        ? lyricsState.document
        : null;
    final lines = doc?.parsedLines ?? const <LyricLine>[];
    final isOnlineTrack =
        OnlineSourceConstants.isOnlineTrackUrl(activeTrack.streamUri);
    final canSearchOnline =
        (lyricsState.onlineLyricsEnabled || isOnlineTrack) &&
            !downloads.offlineMode &&
            downloads.networkType != NetworkConnectionType.none;

    final activeIndex = isSameAsPlayer && doc != null && lines.isNotEmpty
        ? LrcParser.findActiveLineIndex(
            lines,
            playbackState.position,
            offsetMs: doc.offsetMs,
          )
        : -1;
    if (activeIndex >= 0 && doc != null && doc.hasSynced) {
      final disableAnimations = MediaQuery.disableAnimationsOf(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _syncScroll(activeIndex, disableAnimations);
        }
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              activeTrack.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleMedium,
            ),
            Text(
              activeTrack.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall,
            ),
          ],
        ),
        actions: <Widget>[
          if (doc != null && doc.hasTranslation)
            IconButton(
              tooltip: lyricsState.showTranslation
                  ? 'Hide translation'
                  : 'Show translation',
              onPressed: () {
                controller.setShowTranslation(!lyricsState.showTranslation);
              },
              icon: Icon(
                Icons.translate_rounded,
                color: lyricsState.showTranslation
                    ? colors.accent
                    : colors.inkSecondary,
              ),
            ),
          PopupMenuButton<String>(
            tooltip: 'Lyrics options',
            onSelected: (action) {
              switch (action) {
                case 'search':
                  unawaited(
                    controller.fetchOnlineForTrack(
                      activeTrack,
                      forceRefresh: true,
                    ),
                  );
                case 'choose':
                  unawaited(_showCandidatesSheet(activeTrack));
                case 'import':
                  unawaited(controller.importLrcFile(activeTrack.id));
                case 'translation':
                  unawaited(controller.importTranslationFile(activeTrack.id));
                case 'edit':
                  unawaited(_openEditorSheet(activeTrack, doc));
                case 'tap_sync':
                  unawaited(
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => LyricsSyncEditorScreen(
                          track: activeTrack,
                          initialPlainText: doc?.plainLyrics ??
                              (doc?.syncedLrc != null
                                  ? LrcParser.stripTimestamps(doc!.syncedLrc!)
                                  : ''),
                        ),
                      ),
                    ),
                  );
                case 'metadata':
                  unawaited(
                    showMetadataEditorSheet(context, track: activeTrack),
                  );
                case 'clear':
                  unawaited(controller.clearLyrics(activeTrack.id));
              }
            },
            itemBuilder: (_) => <PopupMenuEntry<String>>[
              if (canSearchOnline)
                const PopupMenuItem<String>(
                  value: 'search',
                  child: Text('Find lyrics online'),
                ),
              if (lyricsState.candidates.length > 1)
                const PopupMenuItem<String>(
                  value: 'choose',
                  child: Text('Choose another match'),
                ),
              const PopupMenuItem<String>(
                value: 'import',
                child: Text('Import .lrc file'),
              ),
              if (doc != null && doc.hasSynced)
                const PopupMenuItem<String>(
                  value: 'translation',
                  child: Text('Attach translation .lrc'),
                ),
              const PopupMenuItem<String>(
                value: 'edit',
                child: Text('Edit lyrics'),
              ),
              const PopupMenuItem<String>(
                value: 'tap_sync',
                child: Text('Sync tap-editor'),
              ),
              const PopupMenuItem<String>(
                value: 'metadata',
                child: Text('Edit metadata'),
              ),
              if (doc != null)
                const PopupMenuItem<String>(
                  value: 'clear',
                  child: Text('Remove lyrics'),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            if (doc != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.xs,
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: VynlSpacing.xs,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceMuted,
                        borderRadius: BorderRadius.circular(
                          VynlSpacing.artworkRadius,
                        ),
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        'Source: ${doc.sourceName}',
                        style: textTheme.labelSmall,
                      ),
                    ),
                    const SizedBox(width: VynlSpacing.xs),
                    if (doc.hasSynced)
                      Text('Synced', style: textTheme.labelSmall)
                    else if (doc.hasPlain)
                      Text('Unsynchronized', style: textTheme.labelSmall),
                  ],
                ),
              ),
            if (lyricsState.statusMessage != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.xxs,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    lyricsState.statusMessage!,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.inkSecondary,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: lyricsState.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : doc == null || doc.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(VynlSpacing.lg),
                          child: VynlEmptyState(
                            icon: Icons.lyrics_outlined,
                            title: 'No lyrics yet',
                            message: canSearchOnline
                                ? 'Try searching again or paste lyrics manually.'
                                : 'Turn off Offline mode or add lyrics manually.',
                            action: Wrap(
                              alignment: WrapAlignment.center,
                              spacing: VynlSpacing.xs,
                              runSpacing: VynlSpacing.xs,
                              children: <Widget>[
                                if (canSearchOnline)
                                  FilledButton.icon(
                                    onPressed: () {
                                      unawaited(
                                        controller
                                            .fetchOnlineForTrack(activeTrack),
                                      );
                                    },
                                    icon: const Icon(Icons.search_rounded),
                                    label: const Text('Find lyrics'),
                                  ),
                                if (!isOnlineTrack)
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      unawaited(
                                        controller
                                            .importLrcFile(activeTrack.id),
                                      );
                                    },
                                    icon:
                                        const Icon(Icons.upload_file_outlined),
                                    label: const Text('Import .lrc'),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: () {
                                    unawaited(
                                      _openEditorSheet(activeTrack, doc),
                                    );
                                  },
                                  icon: const Icon(Icons.edit_outlined),
                                  label: const Text('Add lyrics'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : doc.isInstrumental
                          ? const Padding(
                              padding: EdgeInsets.all(VynlSpacing.lg),
                              child: VynlEmptyState(
                                icon: Icons.music_note_rounded,
                                title: 'Instrumental',
                                message: 'This track has no vocal lyrics.',
                              ),
                            )
                          : doc.hasSynced && lines.isNotEmpty
                              ? ListView.builder(
                                  controller: _scrollController,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: VynlSpacing.lg,
                                    vertical: VynlSpacing.xl,
                                  ),
                                  itemCount: lines.length,
                                  itemBuilder: (context, i) {
                                    final line = lines[i];
                                    final isCurrent = i == activeIndex;
                                    final isPast =
                                        activeIndex >= 0 && i < activeIndex;
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(
                                        VynlSpacing.controlRadius,
                                      ),
                                      onTap: isSameAsPlayer
                                          ? () {
                                              final rawMs = line.timestamp
                                                      .inMilliseconds -
                                                  doc.offsetMs;
                                              final target = Duration(
                                                milliseconds:
                                                    rawMs < 0 ? 0 : rawMs,
                                              );
                                              unawaited(
                                                ref
                                                    .read(
                                                      playbackControllerProvider
                                                          .notifier,
                                                    )
                                                    .seekTo(target),
                                              );
                                            }
                                          : null,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: VynlSpacing.sm,
                                          horizontal: VynlSpacing.xs,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: <Widget>[
                                            Text(
                                              line.text.isEmpty
                                                  ? '♪'
                                                  : line.text,
                                              style: textTheme.headlineSmall
                                                  ?.copyWith(
                                                fontSize: isCurrent ? 24 : 20,
                                                fontWeight: isCurrent
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: isCurrent
                                                    ? colors.accent
                                                    : isPast
                                                        ? colors.inkSecondary
                                                        : colors.inkPrimary
                                                            .withValues(
                                                            alpha: 0.72,
                                                          ),
                                              ),
                                            ),
                                            if (lyricsState.showTranslation &&
                                                line.translation != null &&
                                                line.translation!.isNotEmpty)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 4,
                                                ),
                                                child: Text(
                                                  line.translation!,
                                                  style: textTheme.bodyMedium
                                                      ?.copyWith(
                                                    color: colors.inkSecondary,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                )
                              : SingleChildScrollView(
                                  padding: const EdgeInsets.all(VynlSpacing.lg),
                                  child: Text(
                                    doc.plainLyrics ?? '',
                                    style: textTheme.titleMedium?.copyWith(
                                      height: 1.65,
                                    ),
                                  ),
                                ),
            ),
            if (doc != null && doc.hasSynced)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                child: Row(
                  children: <Widget>[
                    if (isSameAsPlayer)
                      IconButton(
                        tooltip: playbackState.isPlaying
                            ? 'Pause playback'
                            : 'Resume playback',
                        onPressed: () {
                          unawaited(
                            ref
                                .read(playbackControllerProvider.notifier)
                                .togglePlayPause(),
                          );
                        },
                        icon: Icon(
                          playbackState.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                      ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Delay lyrics by 0.5 seconds',
                      onPressed: () {
                        unawaited(
                          controller.adjustOffset(activeTrack.id, -500),
                        );
                      },
                      icon: const Icon(Icons.remove_rounded, size: 20),
                    ),
                    TextButton(
                      onPressed: doc.offsetMs == 0
                          ? null
                          : () {
                              unawaited(
                                controller.setOffset(activeTrack.id, 0),
                              );
                            },
                      child: Text(
                        'Offset ${formatLyricOffset(doc.offsetMs)}',
                        style: VynlTypography.tabular(textTheme.labelMedium),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Advance lyrics by 0.5 seconds',
                      onPressed: () {
                        unawaited(
                          controller.adjustOffset(activeTrack.id, 500),
                        );
                      },
                      icon: const Icon(Icons.add_rounded, size: 20),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LyricsEditorSheet extends StatefulWidget {
  const _LyricsEditorSheet({required this.initialText});

  final String initialText;

  @override
  State<_LyricsEditorSheet> createState() => _LyricsEditorSheetState();
}

class _LyricsEditorSheetState extends State<_LyricsEditorSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.lg + bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Edit lyrics or LRC',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: VynlSpacing.xs),
          Text(
            'Paste [mm:ss.xx] timed LRC lines or plain text.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: VynlSpacing.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: TextField(
              controller: _controller,
              maxLines: null,
              minLines: 8,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                hintText: '[00:12.00] First line...',
                alignLabelWithHint: true,
              ),
            ),
          ),
          const SizedBox(height: VynlSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: VynlSpacing.xs),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(_controller.text),
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
