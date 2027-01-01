import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_emblem.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/settings/application/theme_controller.dart';
import 'package:vynl/features/settings/presentation/settings_screen.dart';
import 'package:vynl/features/stats/application/stats_controller.dart';
import 'package:vynl/features/stats/presentation/profile_editor_sheet.dart';
import 'package:vynl/features/stats/presentation/stats_screen.dart';

/// Top-bar profile & settings trigger button displaying the user's local photo
/// when set, falling back to a crisp outline icon.
class ProfileSettingsButton extends ConsumerWidget {
  const ProfileSettingsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final avatarPath = ref.watch(
      statsControllerProvider.select((s) => s.profile.avatarPath),
    );
    final hasAvatar = avatarPath != null && avatarPath.isNotEmpty;

    return IconButton(
      tooltip: 'Profile & Settings',
      onPressed: () => showProfileSummarySheet(context),
      icon: Container(
        width: 30,
        height: 30,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.surfaceMuted,
          shape: BoxShape.circle,
          border: Border.all(color: colors.border),
        ),
        child: hasAvatar
            ? Image.file(
                File(avatarPath),
                width: 30,
                height: 30,
                cacheWidth: 96,
                cacheHeight: 96,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Icon(
                  Icons.person_outline_rounded,
                  size: 18,
                  color: colors.inkPrimary,
                ),
              )
            : Icon(
                Icons.person_outline_rounded,
                size: 18,
                color: colors.inkPrimary,
              ),
      ),
    );
  }
}

/// Opens the local listener profile summary sheet with Stats & Settings links.
Future<void> showProfileSummarySheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (sheetContext) => const _ProfileSummarySheet(),
  );
}

class _ProfileSummarySheet extends ConsumerWidget {
  const _ProfileSummarySheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final themePrefs = ref.watch(themeControllerProvider);
    final playback = ref.watch(playbackControllerProvider);
    final library = ref.watch(libraryControllerProvider);
    final stats = ref.watch(statsControllerProvider);
    final profile = stats.profile;
    final avatarPath = profile.avatarPath;
    final hasAvatar = avatarPath != null &&
        avatarPath.isNotEmpty &&
        File(avatarPath).existsSync();
    final librarySubtitle = library.totalTrackCount > 0
        ? '${library.totalTrackCount} '
            '${library.totalTrackCount == 1 ? 'song' : 'songs'} · '
            '${library.albums.length} '
            '${library.albums.length == 1 ? 'album' : 'albums'}'
        : 'Local library';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.md,
        VynlSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (hasAvatar)
                CircleAvatar(
                  radius: 22,
                  backgroundImage: FileImage(File(avatarPath)),
                )
              else
                const VynlEmblem(size: 44, semanticLabel: null),
              const SizedBox(width: VynlSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(profile.displayName, style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      profile.username.isNotEmpty
                          ? '@${profile.username} · $librarySubtitle'
                          : librarySubtitle,
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit local profile',
                onPressed: () {
                  unawaited(showProfileEditorSheet(context));
                },
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
              IconButton(
                tooltip: 'Close profile summary',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: VynlSpacing.md),
          VynlSurfacePanel(
            backgroundColor: colors.canvas,
            child: Column(
              children: <Widget>[
                _SummaryRow(
                  label: 'Appearance',
                  value: themePrefs.displayLabel,
                ),
                const Divider(),
                _SummaryRow(
                  label: 'Now Playing',
                  value: playback.track != null
                      ? '${playback.track!.title} (${playback.statusLabel})'
                      : 'Nothing playing',
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: stats.privateSessionEnabled,
                  onChanged: (enabled) {
                    unawaited(
                      ref
                          .read(statsControllerProvider.notifier)
                          .setPrivateSessionEnabled(enabled),
                    );
                  },
                  title: Text('Private session', style: textTheme.labelMedium),
                ),
              ],
            ),
          ),
          const SizedBox(height: VynlSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    final navigator = Navigator.of(context);
                    navigator.pop();
                    navigator.push(
                      MaterialPageRoute<void>(
                        builder: (_) => const StatsScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.bar_chart_rounded),
                  label: const Text('Stats'),
                ),
              ),
              const SizedBox(width: VynlSpacing.sm),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    final navigator = Navigator.of(context);
                    navigator.pop();
                    navigator.push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.tune_rounded),
                  label: const Text('Open Settings'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: VynlSpacing.xs),
        child: Row(
          children: <Widget>[
            Text(label, style: textTheme.labelMedium),
            const SizedBox(width: VynlSpacing.sm),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
