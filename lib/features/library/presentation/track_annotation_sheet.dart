import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/features/library/data/track_annotations_repository.dart';
import 'package:vynl/features/library/domain/library_models.dart';

/// Opens the 5-star local rating, `#tag` labels, and personal notes editor.
Future<void> showTrackAnnotationSheet(
  BuildContext context, {
  required LibraryTrack track,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => _TrackAnnotationSheet(track: track),
  );
}

class _TrackAnnotationSheet extends ConsumerStatefulWidget {
  const _TrackAnnotationSheet({required this.track});

  final LibraryTrack track;

  @override
  ConsumerState<_TrackAnnotationSheet> createState() =>
      _TrackAnnotationSheetState();
}

class _TrackAnnotationSheetState extends ConsumerState<_TrackAnnotationSheet> {
  final TextEditingController _tagsCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  int _rating = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _tagsCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final ann = await ref
        .read(trackAnnotationsRepositoryProvider)
        .getForTrack(widget.track.sourceKey);
    if (!mounted) return;
    setState(() {
      _rating = ann.rating;
      _tagsCtrl.text = ann.tags;
      _notesCtrl.text = ann.notes;
      _loading = false;
    });
  }

  Future<void> _save() async {
    await ref.read(trackAnnotationsRepositoryProvider).upsert(
          trackSourceKey: widget.track.sourceKey,
          rating: _rating,
          notes: _notesCtrl.text,
          tags: _tagsCtrl.text,
        );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: _loading
          ? const Padding(
              padding: EdgeInsets.all(VynlSpacing.lg),
              child: Center(child: CircularProgressIndicator()),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Rating & notes', style: textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  widget.track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: VynlSpacing.sm),
                Row(
                  children: <Widget>[
                    for (var s = 1; s <= 5; s++)
                      IconButton(
                        tooltip: '$s stars',
                        onPressed: () {
                          setState(() => _rating = _rating == s ? 0 : s);
                        },
                        icon: Icon(
                          s <= _rating
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: s <= _rating
                              ? colors.accent
                              : colors.inkSecondary,
                          size: 30,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: VynlSpacing.sm),
                TextField(
                  controller: _tagsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tags',
                    hintText: '#late-night #instrumental',
                  ),
                ),
                const SizedBox(height: VynlSpacing.sm),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Personal notes',
                  ),
                ),
                const SizedBox(height: VynlSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => unawaited(_save()),
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
    );
  }
}
