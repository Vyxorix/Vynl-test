import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/backup/presentation/backup_screen.dart';
import 'package:vynl/features/security/presentation/app_lock_screen.dart';
import 'package:vynl/features/stats/presentation/stats_screen.dart';

/// Factual permissions, external endpoints, and privacy controls screen.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & permissions')),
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
                const VynlSectionHeader(title: 'External services'),
                const SizedBox(height: VynlSpacing.sm),
                const VynlSurfacePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _LedgerRow(
                        title: 'LRCLIB (lrclib.net)',
                        detail: 'Off by default. Queried only when enabled in '
                            'Settings and you tap Search for lyrics.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Analytics & crash SDKs',
                        detail: 'None included in this build.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Recommendation or discovery feeds',
                        detail: 'None. Home and Search use your library and '
                            'explicitly enabled sources only.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                const VynlSectionHeader(title: 'Android permissions'),
                const SizedBox(height: VynlSpacing.sm),
                const VynlSurfacePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _LedgerRow(
                        title: 'Audio files (READ_MEDIA_AUDIO / storage)',
                        detail: 'Scan and play local audio on your device.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Network state (ACCESS_NETWORK_STATE)',
                        detail: 'Check Wi-Fi, mobile data, or offline status.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Internet (INTERNET)',
                        detail: 'Used only for opt-in LRCLIB lyrics searches.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Audio settings (MODIFY_AUDIO_SETTINGS)',
                        detail: 'Route equalizer, bass boost, and virtualizer.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Audio visualizer (RECORD_AUDIO)',
                        detail: 'Requested only if you enable the live '
                            'visualizer inside Equalizer & effects.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Biometrics (USE_BIOMETRIC)',
                        detail: 'Used only if you enable biometric app lock.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Playback service & notifications',
                        detail: 'Keep audio running in background with media '
                            'controls.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                const VynlSectionHeader(title: 'Your data controls'),
                const SizedBox(height: VynlSpacing.sm),
                VynlSurfacePanel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: <Widget>[
                      ListTile(
                        leading: Icon(
                          Icons.visibility_off_outlined,
                          color: colors.inkPrimary,
                        ),
                        title: const Text('Private session & stats reset'),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const StatsScreen(),
                            ),
                          );
                        },
                      ),
                      const Divider(),
                      ListTile(
                        leading: Icon(
                          Icons.lock_outline_rounded,
                          color: colors.inkPrimary,
                        ),
                        title: const Text('App lock'),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const AppLockScreen(),
                            ),
                          );
                        },
                      ),
                      const Divider(),
                      ListTile(
                        leading: Icon(
                          Icons.backup_outlined,
                          color: colors.inkPrimary,
                        ),
                        title: const Text('Backup & restore'),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const BackupScreen(),
                            ),
                          );
                        },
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

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({
    required this.title,
    required this.detail,
  });

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: VynlSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 2),
          Text(detail, style: textTheme.bodySmall),
        ],
      ),
    );
  }
}
