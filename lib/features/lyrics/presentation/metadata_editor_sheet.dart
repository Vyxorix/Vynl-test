import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/lyrics/application/lyrics_controller.dart';
import 'package:vynl/features/lyrics/domain/lyrics_models.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

/// Opens a sheet to edit track metadata safely and optionally review external
/// suggestions from LRCLIB with explicit per-field consent.
Future<void> showMetadataEditorSheet(
  BuildContext context, {
  required TrackSummary track,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => _MetadataEditorSheet(track: track),
  );
}

class _MetadataEditorSheet extends ConsumerStatefulWidget {
  const _MetadataEditorSheet({required this.track});

  final TrackSummary track;

  @override
  ConsumerState<_MetadataEditorSheet> createState() =>
      _MetadataEditorSheetState();
}

class _MetadataEditorSheetState extends ConsumerState<_MetadataEditorSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  late final TextEditingController _albumController;
  late final TextEditingController _genreController;

  Set<String> _editedFields = const <String>{};
  String _initialTitle = '';
  String _initialArtist = '';
  String _initialAlbum = '';
  String _initialGenre = '';
  bool _isSaving = false;
  bool _isLookingUp = false;
  String? _statusMessage;
  List<LyricsLookupCandidate> _suggestions = const <LyricsLookupCandidate>[];
  LyricsLookupCandidate? _reviewCandidate;
  final Set<String> _approvedFields = <String>{};

  @override
  void initState() {
    super.initState();
    final libraryMatch = ref
        .read(libraryControllerProvider)
        .tracks
        .where((t) => t.sourceKey == widget.track.id)
        .firstOrNull;
    _initialTitle = libraryMatch?.title ?? widget.track.title;
    _initialArtist = libraryMatch?.artist ?? widget.track.artist;
    _initialAlbum = libraryMatch?.album ?? widget.track.album;
    _initialGenre = libraryMatch?.genre ?? '';

    _titleController = TextEditingController(text: _initialTitle);
    _artistController = TextEditingController(text: _initialArtist);
    _albumController = TextEditingController(text: _initialAlbum);
    _genreController = TextEditingController(text: _initialGenre);

    unawaited(_loadEditedFields());
  }

  Future<void> _loadEditedFields() async {
    final fields = await ref
        .read(localLibraryRepositoryProvider)
        .getUserEditedFields(widget.track.id);
    if (!mounted) {
      return;
    }
    setState(() => _editedFields = fields);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _albumController.dispose();
    _genreController.dispose();
    super.dispose();
  }

  Future<void> _saveManualEdits() async {
    final title = _titleController.text.trim();
    final artist = _artistController.text.trim();
    final album = _albumController.text.trim();
    final genre = _genreController.text.trim();

    final changed = <String>{};
    if (title.isNotEmpty && title != _initialTitle) changed.add('title');
    if (artist.isNotEmpty && artist != _initialArtist) changed.add('artist');
    if (album != _initialAlbum) changed.add('album');
    if (genre != _initialGenre) changed.add('genre');

    if (changed.isEmpty) {
      Navigator.of(context).pop();
      return;
    }

    setState(() => _isSaving = true);
    await ref.read(localLibraryRepositoryProvider).updateTrackMetadata(
          sourceKey: widget.track.id,
          title: changed.contains('title') ? title : null,
          artist: changed.contains('artist') ? artist : null,
          album: changed.contains('album') ? album : null,
          genre: changed.contains('genre') ? genre : null,
          editedFields: changed,
        );
    await ref.read(libraryControllerProvider.notifier).refreshFromDatabase();
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _lookupSuggestions() async {
    setState(() {
      _isLookingUp = true;
      _statusMessage = null;
      _suggestions = const <LyricsLookupCandidate>[];
    });
    final query = '${_artistController.text} ${_titleController.text}'.trim();
    final result = await ref
        .read(lyricsControllerProvider.notifier)
        .searchCandidates(query);
    if (!mounted) {
      return;
    }
    setState(() {
      _isLookingUp = false;
      _suggestions = result.candidates.take(5).toList(growable: false);
      if (_suggestions.isEmpty) {
        _statusMessage =
            result.errorMessage ?? 'No matching entries found on LRCLIB.';
      }
    });
  }

  void _selectForReview(LyricsLookupCandidate candidate) {
    final approved = <String>{};
    if (candidate.trackName.isNotEmpty &&
        candidate.trackName != _titleController.text.trim() &&
        !_editedFields.contains('title')) {
      approved.add('title');
    }
    if (candidate.artistName.isNotEmpty &&
        candidate.artistName != _artistController.text.trim() &&
        !_editedFields.contains('artist')) {
      approved.add('artist');
    }
    if (candidate.albumName.isNotEmpty &&
        candidate.albumName != _albumController.text.trim() &&
        !_editedFields.contains('album')) {
      approved.add('album');
    }
    setState(() {
      _reviewCandidate = candidate;
      _approvedFields
        ..clear()
        ..addAll(approved);
    });
  }

  Future<void> _applyReviewedCandidate() async {
    final candidate = _reviewCandidate;
    if (candidate == null || _approvedFields.isEmpty) {
      setState(() => _reviewCandidate = null);
      return;
    }
    setState(() => _isSaving = true);
    await ref.read(localLibraryRepositoryProvider).updateTrackMetadata(
          sourceKey: widget.track.id,
          title:
              _approvedFields.contains('title') ? candidate.trackName : null,
          artist:
              _approvedFields.contains('artist') ? candidate.artistName : null,
          album:
              _approvedFields.contains('album') ? candidate.albumName : null,
          editedFields: _approvedFields,
        );
    await ref.read(libraryControllerProvider.notifier).refreshFromDatabase();
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final onlineEnabled = ref.watch(
      lyricsControllerProvider.select((s) => s.onlineLyricsEnabled),
    );
    final offlineMode = ref.watch(
      downloadsControllerProvider.select((s) => s.offlineMode),
    );
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.lg + bottomInset,
      ),
      child: SingleChildScrollView(
        child: _reviewCandidate != null
            ? _buildReviewView(colors, textTheme)
            : _buildEditorView(colors, textTheme, onlineEnabled, offlineMode),
      ),
    );
  }

  Widget _buildEditorView(
    VynlColors colors,
    TextTheme textTheme,
    bool onlineEnabled,
    bool offlineMode,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('Edit metadata', style: textTheme.titleMedium),
        const SizedBox(height: VynlSpacing.xs),
        Text(
          'Your edits stay protected during library rescans and online lookups.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: VynlSpacing.md),
        TextField(
          controller: _titleController,
          decoration: InputDecoration(
            labelText: 'Title',
            suffixText: _editedFields.contains('title') ? 'Edited' : null,
          ),
        ),
        const SizedBox(height: VynlSpacing.sm),
        TextField(
          controller: _artistController,
          decoration: InputDecoration(
            labelText: 'Artist',
            suffixText: _editedFields.contains('artist') ? 'Edited' : null,
          ),
        ),
        const SizedBox(height: VynlSpacing.sm),
        TextField(
          controller: _albumController,
          decoration: InputDecoration(
            labelText: 'Album',
            suffixText: _editedFields.contains('album') ? 'Edited' : null,
          ),
        ),
        const SizedBox(height: VynlSpacing.sm),
        TextField(
          controller: _genreController,
          decoration: InputDecoration(
            labelText: 'Genre',
            suffixText: _editedFields.contains('genre') ? 'Edited' : null,
          ),
        ),
        if (onlineEnabled && !offlineMode) ...<Widget>[
          const SizedBox(height: VynlSpacing.md),
          OutlinedButton.icon(
            onPressed:
                _isLookingUp ? null : () => unawaited(_lookupSuggestions()),
            icon: _isLookingUp
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.travel_explore_rounded, size: 18),
            label: const Text('Find matches on LRCLIB'),
          ),
        ],
        if (_statusMessage != null) ...<Widget>[
          const SizedBox(height: VynlSpacing.xs),
          Text(
            _statusMessage!,
            style: textTheme.bodySmall?.copyWith(color: colors.inkSecondary),
          ),
        ],
        if (_suggestions.isNotEmpty) ...<Widget>[
          const SizedBox(height: VynlSpacing.sm),
          Text('Matches from LRCLIB', style: textTheme.labelMedium),
          const SizedBox(height: VynlSpacing.xxs),
          for (final candidate in _suggestions)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                candidate.trackName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                candidate.albumName.isNotEmpty
                    ? '${candidate.artistName} · ${candidate.albumName}'
                    : candidate.artistName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: TextButton(
                onPressed: () => _selectForReview(candidate),
                child: const Text('Review'),
              ),
            ),
        ],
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
              onPressed: _isSaving ? null : () => unawaited(_saveManualEdits()),
              child: const Text('Save'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildReviewView(VynlColors colors, TextTheme textTheme) {
    final candidate = _reviewCandidate!;
    final fields = <({String key, String label, String current, String next})>[
      (
        key: 'title',
        label: 'Title',
        current: _titleController.text.trim(),
        next: candidate.trackName,
      ),
      (
        key: 'artist',
        label: 'Artist',
        current: _artistController.text.trim(),
        next: candidate.artistName,
      ),
      (
        key: 'album',
        label: 'Album',
        current: _albumController.text.trim(),
        next: candidate.albumName,
      ),
    ].where((f) => f.next.isNotEmpty && f.next != f.current).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('Review LRCLIB match', style: textTheme.titleMedium),
        const SizedBox(height: VynlSpacing.xs),
        Text(
          'Source: ${candidate.sourceName}. '
          'Choose which fields to update — edited fields stay unchecked.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: VynlSpacing.sm),
        if (fields.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: VynlSpacing.md),
            child: Text('All matching fields already match your track.'),
          )
        else
          for (final field in fields)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _approvedFields.contains(field.key),
              onChanged: (checked) {
                setState(() {
                  if (checked == true) {
                    _approvedFields.add(field.key);
                  } else {
                    _approvedFields.remove(field.key);
                  }
                });
              },
              title: Text(
                _editedFields.contains(field.key)
                    ? '${field.label} (edited by you)'
                    : field.label,
              ),
              subtitle: Text('${field.current} → ${field.next}'),
            ),
        const SizedBox(height: VynlSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            TextButton(
              onPressed: () => setState(() => _reviewCandidate = null),
              child: const Text('Back'),
            ),
            const SizedBox(width: VynlSpacing.xs),
            FilledButton(
              onPressed: _isSaving || _approvedFields.isEmpty
                  ? null
                  : () => unawaited(_applyReviewedCandidate()),
              child: const Text('Apply selected'),
            ),
          ],
        ),
      ],
    );
  }
}
