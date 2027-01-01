import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/features/backup/application/backup_controller.dart';
import 'package:vynl/features/lyrics/application/lyrics_controller.dart';
import 'package:vynl/features/lyrics/domain/lyrics_models.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Tap-along real-time lyrics timestamp editor generating standard `.lrc`.
class LyricsSyncEditorScreen extends ConsumerStatefulWidget {
  const LyricsSyncEditorScreen({
    required this.track,
    required this.initialPlainText,
    super.key,
  });

  final TrackSummary track;
  final String initialPlainText;

  @override
  ConsumerState<LyricsSyncEditorScreen> createState() =>
      _LyricsSyncEditorScreenState();
}

class _LyricsSyncEditorScreenState
    extends ConsumerState<LyricsSyncEditorScreen> {
  final TextEditingController _inputController = TextEditingController();
  List<String> _lines = const <String>[];
  final Map<int, Duration> _stamps = <int, Duration>{};
  int _cursor = 0;

  @override
  void initState() {
    super.initState();
    _inputController.text = widget.initialPlainText;
    _rebuildLines(widget.initialPlainText);
  }

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  void _rebuildLines(String raw) {
    setState(() {
      _lines = raw
          .split(RegExp(r'\r?\n'))
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList(growable: false);
      _cursor = 0;
      _stamps.clear();
    });
  }

  void _stampCurrentLine() {
    if (_cursor >= _lines.length) {
      return;
    }
    final pos = ref.read(playbackControllerProvider).position;
    setState(() {
      _stamps[_cursor] = pos;
      _cursor++;
    });
  }

  String _formatLrc() {
    final buffer = StringBuffer();
    for (var i = 0; i < _lines.length; i++) {
      final ts = _stamps[i];
      if (ts != null) {
        final mins = ts.inMinutes.toString().padLeft(2, '0');
        final secs = ts.inSeconds.remainder(60).toString().padLeft(2, '0');
        final cs = (ts.inMilliseconds.remainder(1000) ~/ 10)
            .toString()
            .padLeft(2, '0');
        buffer.writeln('[$mins:$secs.$cs]${_lines[i]}');
      }
    }
    return buffer.toString().trim();
  }

  Future<void> _saveSynced() async {
    final lrc = _formatLrc();
    if (lrc.isEmpty) {
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final doc = LyricsDocument(
      trackSourceKey: widget.track.id,
      sourceName: 'Manual sync',
      syncedLrc: lrc,
      plainLyrics: _lines.join('\n'),
      isUserEdited: true,
      fetchedAtMs: now,
      updatedAtMs: now,
    );
    await ref.read(lyricsRepositoryProvider).upsert(doc);
    await ref
        .read(lyricsControllerProvider.notifier)
        .loadCachedForTrack(widget.track.id, filePath: widget.track.filePath);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _exportLrc() async {
    final lrc = _formatLrc();
    if (lrc.isEmpty) return;
    final safe = widget.track.title
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
        .toLowerCase();
    await ref.read(backupFileBridgeProvider).saveBackupFile(
          fileName: '${safe.isEmpty ? 'lyrics' : safe}.lrc',
          content: lrc,
        );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final playback = ref.watch(playbackControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sync lyrics'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Export .lrc',
            onPressed: _stamps.isEmpty ? null : () => unawaited(_exportLrc()),
            icon: const Icon(Icons.file_download_outlined),
          ),
          TextButton(
            onPressed: _stamps.isEmpty ? null : () => unawaited(_saveSynced()),
            child: const Text('Save'),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(VynlSpacing.md),
          child: Row(
            children: <Widget>[
              Text(
                formatPlaybackDuration(playback.position),
                style: VynlTypography.tabular(textTheme.labelMedium),
              ),
              const SizedBox(width: VynlSpacing.sm),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _cursor < _lines.length ? _stampCurrentLine : null,
                  icon: const Icon(Icons.touch_app_rounded),
                  label: Text(
                    _cursor < _lines.length ? 'Stamp line' : 'All stamped',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(VynlSpacing.md),
            child: TextField(
              controller: _inputController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Paste plain lyrics (one line per cue)',
              ),
              onChanged: _rebuildLines,
            ),
          ),
          const Divider(),
          Expanded(
            child: ListView.builder(
              itemCount: _lines.length,
              itemBuilder: (context, index) {
                final ts = _stamps[index];
                final isNext = index == _cursor;
                return ListTile(
                  selected: isNext,
                  leading: Text(
                    ts != null ? formatPlaybackDuration(ts) : '--:--',
                    style: VynlTypography.tabular(
                      textTheme.labelSmall?.copyWith(
                        color: ts != null ? colors.accent : colors.inkSecondary,
                      ),
                    ),
                  ),
                  title: Text(
                    _lines[index],
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: isNext ? FontWeight.w700 : FontWeight.w400,
                      color: isNext ? colors.accent : colors.inkPrimary,
                    ),
                  ),
                  onTap: () => setState(() => _cursor = index),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
