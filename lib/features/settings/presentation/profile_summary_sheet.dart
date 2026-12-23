import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_emblem.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/settings/application/theme_controller.dart';
import 'package:vynl/features/settings/presentation/settings_screen.dart';

/// Top-bar profile & settings trigger button.
class ProfileSettingsButton extends StatelessWidget {
  const ProfileSettingsButton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;

    return IconButton(
      tooltip: 'Profile & Settings',
      onPressed: () => showProfileSummarySheet(context),
      icon: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: colors.surfaceMuted,
          shape: BoxShape.circle,
          border: Border.all(color: colors.border),
        ),
        child: Icon(
          Icons.person_outline_rounded,
          size: 18,
          color: colors.inkPrimary,
        ),
      ),
    );
  }
}

/// Opens a lightweight local listener summary sheet with Settings navigation.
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
              const VynlEmblem(size: 44, semanticLabel: null),
              const SizedBox(width: VynlSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Local Listener', style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      'Offline-first · No account required',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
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
                  label: 'Session',
                  value: playback.track != null
                      ? '${playback.track!.title} (${playback.statusLabel})'
                      : 'No track loaded',
                ),
                const Divider(),
                const _SummaryRow(
                  label: 'Privacy',
                  value: 'Zero telemetry · No discovery',
                ),
                const Divider(),
                const _SummaryRow(
                  label: 'Version',
                  value: '${AppInfo.version} · ${AppInfo.licenseId}',
                ),
              ],
            ),
          ),
          const SizedBox(height: VynlSpacing.md),
          SizedBox(
            width: double.infinity,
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
