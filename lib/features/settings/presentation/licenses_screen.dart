import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';

/// Accurate application license, LRCLIB attribution, and package license viewer.
class LicensesScreen extends StatelessWidget {
  const LicensesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Licenses & acknowledgements')),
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
                const VynlSectionHeader(title: 'Application'),
                const SizedBox(height: VynlSpacing.sm),
                VynlSurfacePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${AppInfo.appName} ${AppInfo.version}',
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Licensed under GNU GPL v3.0 (${AppInfo.licenseId}).',
                        style: textTheme.bodySmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Created by ${AppInfo.developer}.',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                const VynlSectionHeader(title: 'Services & data sources'),
                const SizedBox(height: VynlSpacing.sm),
                VynlSurfacePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('NewPipeExtractor', style: textTheme.bodyMedium),
                      const SizedBox(height: 2),
                      Text(
                        'Direct on-device stream extraction library '
                        '(GPL-3.0-only, TeamNewPipe).',
                        style: textTheme.bodySmall,
                      ),
                      const Divider(),
                      Text('OkHttp', style: textTheme.bodyMedium),
                      const SizedBox(height: 2),
                      Text(
                        'HTTP/2 networking client (Apache-2.0, Square).',
                        style: textTheme.bodySmall,
                      ),
                      const Divider(),
                      Text('LRCLIB', style: textTheme.bodyMedium),
                      const SizedBox(height: 2),
                      Text(
                        'Optional lyrics lookup powered by https://lrclib.net '
                        'when explicitly enabled by the user.',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                const VynlSectionHeader(title: 'Open-source packages'),
                const SizedBox(height: VynlSpacing.sm),
                VynlSurfacePanel(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: Icon(
                      Icons.description_outlined,
                      color: colors.inkPrimary,
                    ),
                    title: const Text('View compiled package licenses'),
                    subtitle: const Text(
                      'Generated directly from Flutter and Dart package metadata',
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: colors.inkSecondary,
                    ),
                    onTap: () {
                      showLicensePage(
                        context: context,
                        applicationName: AppInfo.appName,
                        applicationVersion: AppInfo.version,
                        applicationLegalese:
                            '${AppInfo.licenseId} · ${AppInfo.developer}',
                      );
                    },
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
