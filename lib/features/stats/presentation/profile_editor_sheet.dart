import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/features/stats/application/stats_controller.dart';
import 'package:vynl/features/stats/domain/stats_models.dart';

/// Opens a sheet to customize the strictly on-device listener profile.
Future<void> showProfileEditorSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => const _ProfileEditorSheet(),
  );
}

class _ProfileEditorSheet extends ConsumerStatefulWidget {
  const _ProfileEditorSheet();

  @override
  ConsumerState<_ProfileEditorSheet> createState() =>
      _ProfileEditorSheetState();
}

class _ProfileEditorSheetState extends ConsumerState<_ProfileEditorSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _usernameController;
  late final TextEditingController _goalController;
  late final TextEditingController _artistsController;
  late final TextEditingController _genresController;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(statsControllerProvider).profile;
    _nameController = TextEditingController(text: profile.displayName);
    _usernameController = TextEditingController(text: profile.username);
    _goalController = TextEditingController(
      text: profile.monthlyGoalMinutes?.toString() ?? '',
    );
    _artistsController = TextEditingController(
      text: profile.favoriteArtists.join(', '),
    );
    _genresController = TextEditingController(
      text: profile.favoriteGenres.join(', '),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _goalController.dispose();
    _artistsController.dispose();
    _genresController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final current = ref.read(statsControllerProvider).profile;
    final goal = int.tryParse(_goalController.text.trim());
    final artists = _artistsController.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    final genres = _genresController.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);

    await ref.read(statsControllerProvider.notifier).updateProfile(
          LocalProfile(
            displayName: _nameController.text,
            username: _usernameController.text,
            avatarPath: current.avatarPath,
            monthlyGoalMinutes: goal != null && goal > 0 ? goal : null,
            favoriteArtists: artists,
            favoriteGenres: genres,
          ),
        );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final profile = ref.watch(
      statsControllerProvider.select((s) => s.profile),
    );
    final controller = ref.read(statsControllerProvider.notifier);
    final avatarPath = profile.avatarPath;
    final hasAvatar = avatarPath != null &&
        avatarPath.isNotEmpty &&
        File(avatarPath).existsSync();
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.lg + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('Edit local profile', style: textTheme.titleMedium),
            const SizedBox(height: VynlSpacing.sm),
            Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 28,
                  backgroundColor: colors.surfaceMuted,
                  backgroundImage:
                      hasAvatar ? FileImage(File(avatarPath)) : null,
                  child: hasAvatar
                      ? null
                      : Icon(
                          Icons.person_outline_rounded,
                          color: colors.inkPrimary,
                        ),
                ),
                const SizedBox(width: VynlSpacing.sm),
                Expanded(
                  child: Wrap(
                    spacing: VynlSpacing.xs,
                    runSpacing: VynlSpacing.xxs,
                    children: <Widget>[
                      OutlinedButton(
                        onPressed: () => unawaited(controller.pickAvatar()),
                        child: const Text('Choose photo'),
                      ),
                      if (avatarPath != null && avatarPath.isNotEmpty)
                        TextButton(
                          onPressed: () => unawaited(controller.removeAvatar()),
                          child: const Text('Remove'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: VynlSpacing.md),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Display name'),
            ),
            const SizedBox(height: VynlSpacing.sm),
            TextField(
              controller: _usernameController,
              decoration: const InputDecoration(
                labelText: 'Username (optional)',
              ),
            ),
            const SizedBox(height: VynlSpacing.sm),
            TextField(
              controller: _goalController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Monthly listening goal in minutes (optional)',
              ),
            ),
            const SizedBox(height: VynlSpacing.sm),
            TextField(
              controller: _artistsController,
              decoration: const InputDecoration(
                labelText: 'Favorite artists (comma-separated)',
              ),
            ),
            const SizedBox(height: VynlSpacing.sm),
            TextField(
              controller: _genresController,
              decoration: const InputDecoration(
                labelText: 'Favorite genres (comma-separated)',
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
                  onPressed: () => unawaited(_save()),
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
