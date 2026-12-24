import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/presentation/excluded_folders_screen.dart';
import 'package:vynl/features/settings/application/theme_controller.dart';
import 'package:vynl/features/settings/domain/theme_preferences.dart';

/// Application settings screen for theme persistence, library storage, and privacy.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final prefs = ref.watch(themeControllerProvider);
    final controller = ref.read(themeControllerProvider.notifier);
    final library = ref.watch(libraryControllerProvider);
    final libraryController = ref.read(libraryControllerProvider.notifier);
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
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
                const VynlSectionHeader(title: 'Appearance'),
                const SizedBox(height: VynlSpacing.sm),
                VynlSurfacePanel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: <Widget>[
                      _ThemeOptionTile(
                        title: 'System',
                        subtitle: 'Follow device light or dark appearance',
                        value: VynlThemePreference.system,
                        groupValue: prefs.preference,
                        onSelected: (value) {
                          unawaited(controller.setPreference(value));
                        },
                      ),
                      const Divider(),
                      _ThemeOptionTile(
                        title: 'Light',
                        subtitle: 'Warm Paper daylight canvas',
                        value: VynlThemePreference.light,
                        groupValue: prefs.preference,
                        onSelected: (value) {
                          unawaited(controller.setPreference(value));
                        },
                      ),
                      const Divider(),
                      _ThemeOptionTile(
                        title: 'Dark',
                        subtitle: 'Slate Charcoal low-glare canvas',
                        value: VynlThemePreference.dark,
                        groupValue: prefs.preference,
                        onSelected: (value) {
                          unawaited(controller.setPreference(value));
                        },
                      ),
                      const Divider(),
                      _ThemeOptionTile(
                        title: 'AMOLED',
                        subtitle: 'True #000000 black canvas',
                        value: VynlThemePreference.amoled,
                        groupValue: prefs.preference,
                        onSelected: (value) {
                          unawaited(controller.setPreference(value));
                        },
                      ),
                      const Divider(),
                      SwitchListTile(
                        value: prefs.useAmoledForSystemDark,
                        onChanged: (enabled) {
                          unawaited(
                            controller.setUseAmoledForSystemDark(enabled),
                          );
                        },
                        title: Text(
                          'Use AMOLED for System dark mode',
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          'Switch System dark appearance to pure #000000',
                          style: textTheme.bodySmall,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: VynlSpacing.md,
                          vertical: VynlSpacing.xxs,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                const VynlSectionHeader(title: 'Library & Storage'),
                const SizedBox(height: VynlSpacing.sm),
                VynlSurfacePanel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: <Widget>[
                      ListTile(
                        leading: Icon(
                          Icons.folder_off_outlined,
                          color: colors.inkPrimary,
                        ),
                        title: Text(
                          'Excluded folders',
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          library.excludedFolders.isEmpty
                              ? 'No folders excluded'
                              : '${library.excludedFolders.length} '
                                    '${library.excludedFolders.length == 1 ? 'folder' : 'folders'} excluded',
                          style: textTheme.bodySmall,
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: colors.inkSecondary,
                        ),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const ExcludedFoldersScreen(),
                            ),
                          );
                        },
                      ),
                      const Divider(),
                      ListTile(
                        leading: Icon(
                          Icons.sync_rounded,
                          color: colors.inkPrimary,
                        ),
                        title: Text(
                          'Refresh local library',
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          library.scanProgress.isScanning
                              ? library.scanProgress.phaseLabel
                              : 'Incremental scan (${library.totalTrackCount} indexed)',
                          style: textTheme.bodySmall,
                        ),
                        onTap: library.scanProgress.isScanning
                            ? null
                            : () {
                                unawaited(
                                  libraryController.refresh(
                                    forceFullRescan: false,
                                  ),
                                );
                              },
                      ),
                      const Divider(),
                      ListTile(
                        leading: Icon(
                          Icons.manage_search_rounded,
                          color: colors.inkPrimary,
                        ),
                        title: Text(
                          'Full metadata rescan',
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          'Re-read tags and embedded artwork from audio files',
                          style: textTheme.bodySmall,
                        ),
                        onTap: library.scanProgress.isScanning
                            ? null
                            : () {
                                unawaited(
                                  libraryController.refresh(
                                    forceFullRescan: true,
                                  ),
                                );
                              },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                const VynlSectionHeader(title: 'Privacy & Scope'),
                const SizedBox(height: VynlSpacing.sm),
                const VynlSurfacePanel(
                  child: Column(
                    children: <Widget>[
                      _InfoRow(
                        label: 'Accounts',
                        value: 'Not required · Local-first',
                      ),
                      Divider(),
                      _InfoRow(
                        label: 'Telemetry',
                        value: 'Zero analytics or crash SDKs',
                      ),
                      Divider(),
                      _InfoRow(
                        label: 'Discovery',
                        value: 'Excluded permanently',
                      ),
                      Divider(),
                      _InfoRow(
                        label: 'Network',
                        value: 'No background endpoints',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                const VynlSectionHeader(title: 'About Vynl'),
                const SizedBox(height: VynlSpacing.sm),
                VynlSurfacePanel(
                  child: Column(
                    children: <Widget>[
                      const _InfoRow(
                        label: 'Package ID',
                        value: AppInfo.applicationId,
                      ),
                      const Divider(),
                      const _InfoRow(
                        label: 'Version',
                        value: AppInfo.version,
                      ),
                      const Divider(),
                      const _InfoRow(
                        label: 'License',
                        value: AppInfo.licenseId,
                      ),
                      const Divider(),
                      _InfoRow(
                        label: 'Stage',
                        value: AppInfo.milestone,
                        valueColor: colors.inkSecondary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  const _ThemeOptionTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.groupValue,
    required this.onSelected,
  });

  final String title;
  final String subtitle;
  final VynlThemePreference value;
  final VynlThemePreference groupValue;
  final ValueChanged<VynlThemePreference> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final isSelected = value == groupValue;

    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: isSelected,
      button: true,
      label: '$title theme, $subtitle',
      child: InkWell(
        onTap: () => onSelected(value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: VynlSpacing.minTouchTarget,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: VynlSpacing.md,
              vertical: VynlSpacing.sm,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(subtitle, style: textTheme.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: VynlSpacing.sm),
                Icon(
                  isSelected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: isSelected ? colors.accent : colors.inkSecondary,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: VynlSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 108,
              child: Text(label, style: textTheme.labelMedium),
            ),
            const SizedBox(width: VynlSpacing.sm),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: textTheme.bodyMedium?.copyWith(color: valueColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
