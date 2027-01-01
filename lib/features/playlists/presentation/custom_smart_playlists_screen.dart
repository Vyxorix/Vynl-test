import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/track_annotations_repository.dart';
import 'package:vynl/features/library/presentation/library_track_tile.dart';
import 'package:vynl/features/library/presentation/track_actions_sheet.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playlists/domain/custom_smart_rules.dart';

/// Builder screen for creating and managing custom local smart playlist rules.
class CustomSmartRuleEditorSheet extends ConsumerStatefulWidget {
  const CustomSmartRuleEditorSheet({super.key});

  @override
  ConsumerState<CustomSmartRuleEditorSheet> createState() =>
      _CustomSmartRuleEditorSheetState();
}

class _CustomSmartRuleEditorSheetState
    extends ConsumerState<CustomSmartRuleEditorSheet> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _genreCtrl = TextEditingController();
  final TextEditingController _tagCtrl = TextEditingController();
  int _minRating = 0;
  String _format = 'any';
  int _minDurationMin = 0;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _genreCtrl.dispose();
    _tagCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      return;
    }
    final rule = CustomSmartRule(
      id: 'rule_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      minRating: _minRating,
      genreContains: _genreCtrl.text.trim(),
      tagContains: _tagCtrl.text.trim(),
      format: _format,
      minDurationMin: _minDurationMin,
    );
    await ref.read(customSmartRulesProvider.notifier).addRule(rule);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('New smart list rule', style: textTheme.titleMedium),
          const SizedBox(height: VynlSpacing.sm),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'List name'),
          ),
          const SizedBox(height: VynlSpacing.sm),
          TextField(
            controller: _genreCtrl,
            decoration: const InputDecoration(labelText: 'Genre contains'),
          ),
          const SizedBox(height: VynlSpacing.sm),
          TextField(
            controller: _tagCtrl,
            decoration: const InputDecoration(
              labelText: 'Tag contains (#mood)',
            ),
          ),
          const SizedBox(height: VynlSpacing.sm),
          Text('Minimum rating', style: textTheme.labelMedium),
          const SizedBox(height: VynlSpacing.xs),
          Wrap(
            spacing: VynlSpacing.xs,
            children: <Widget>[
              for (final stars in const <int>[0, 3, 4, 5])
                ChoiceChip(
                  label: Text(stars == 0 ? 'Any' : '$stars★+'),
                  selected: _minRating == stars,
                  onSelected: (_) => setState(() => _minRating = stars),
                ),
            ],
          ),
          const SizedBox(height: VynlSpacing.sm),
          Text('Format', style: textTheme.labelMedium),
          const SizedBox(height: VynlSpacing.xs),
          Wrap(
            spacing: VynlSpacing.xs,
            children: <Widget>[
              for (final fmt in const <String>[
                'any',
                'lossless',
                'mp3',
                'opus',
                'm4a',
              ])
                ChoiceChip(
                  label: Text(fmt.toUpperCase()),
                  selected: _format == fmt,
                  onSelected: (_) => setState(() => _format = fmt),
                ),
            ],
          ),
          const SizedBox(height: VynlSpacing.sm),
          Text('Minimum length', style: textTheme.labelMedium),
          const SizedBox(height: VynlSpacing.xs),
          Wrap(
            spacing: VynlSpacing.xs,
            children: <Widget>[
              for (final mins in const <int>[0, 3, 6, 10])
                ChoiceChip(
                  label: Text(mins == 0 ? 'Any' : '${mins}m+'),
                  selected: _minDurationMin == mins,
                  onSelected: (_) => setState(() => _minDurationMin = mins),
                ),
            ],
          ),
          const SizedBox(height: VynlSpacing.md),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => unawaited(_save()),
              child: const Text('Save rule'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Playable view evaluating a user-authored [CustomSmartRule] locally.
class CustomSmartRuleDetailScreen extends ConsumerWidget {
  const CustomSmartRuleDetailScreen({
    required this.rule,
    super.key,
  });

  final CustomSmartRule rule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final tracks = ref.watch(libraryControllerProvider.select((s) => s.tracks));
    final activeTrackId = ref.watch(
      playbackControllerProvider.select((s) => s.track?.id),
    );
    final libraryController = ref.read(libraryControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text(rule.name),
        actions: <Widget>[
          IconButton(
            tooltip: 'Delete rule',
            onPressed: () async {
              await ref
                  .read(customSmartRulesProvider.notifier)
                  .deleteRule(rule.id);
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
            icon: Icon(Icons.delete_outline_rounded, color: colors.error),
          ),
        ],
      ),
      body: FutureBuilder<Map<String, TrackAnnotation>>(
        future: ref.read(trackAnnotationsRepositoryProvider).loadAll(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final matched = rule.evaluate(tracks, snapshot.data!);
          if (matched.isEmpty) {
            return const Center(
              child: VynlEmptyState(
                icon: Icons.filter_alt_off_outlined,
                title: 'No matching tracks',
                message: 'Adjust this rule or rate/tag songs to match.',
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 120),
            itemCount: matched.length,
            itemBuilder: (context, i) {
              final track = matched[i];
              return LibraryTrackTile(
                track: track,
                isSelected: track.sourceKey == activeTrackId,
                onTap: () {
                  unawaited(
                    ref.read(playbackControllerProvider.notifier).playQueue(
                          matched
                              .map((t) => t.toTrackSummary())
                              .toList(growable: false),
                          initialIndex: i,
                        ),
                  );
                },
                onMorePressed: () {
                  unawaited(
                    showTrackActionsSheet(
                      context,
                      track: track,
                      onToggleLike: () =>
                          libraryController.toggleTrackLiked(track),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
