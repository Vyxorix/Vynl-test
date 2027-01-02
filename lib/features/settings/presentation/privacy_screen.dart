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
                const VynlSectionHeader(title: 'Online features'),
                const SizedBox(height: VynlSpacing.sm),
                const VynlSurfacePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _LedgerRow(
                        title: 'Online music & saving offline',
                        detail: 'Connects directly from your device when '
                            'Offline mode is off. No account or sign-in '
                            'needed. Saved songs stay inside Vynl and are '
                            'removed automatically if you uninstall the app.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Lyrics lookup',
                        detail: 'Fetches lyrics for online songs automatically '
                            'and saves them on your device so they work '
                            'offline next time. Local songs only search when '
                            'enabled in Settings.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'App updates & notices',
                        detail: 'Checks GitHub Releases and announcements at '
                            'most twice a day when enabled and Offline mode '
                            'is off. You can turn this off anytime in '
                            'Settings.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Tracking & ads',
                        detail: 'None. No ads, analytics, or crash tracking.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                const VynlSectionHeader(title: 'Permissions used'),
                const SizedBox(height: VynlSpacing.sm),
                const VynlSurfacePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _LedgerRow(
                        title: 'Music and audio',
                        detail: 'Find and play songs stored on your phone.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Network & internet',
                        detail: 'Stream songs, load covers, check Wi-Fi, and '
                            'save songs offline when Offline mode is off.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Audio effects',
                        detail: 'Power the equalizer, bass boost, and balance.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Sound visualizer',
                        detail: 'Only asked if you turn on the live waveform '
                            'inside Equalizer & effects.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Fingerprint or face unlock',
                        detail: 'Only used if you turn on App lock.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Notifications',
                        detail: 'Show playback controls on your lock screen '
                            'and notification shade.',
                      ),
                      Divider(),
                      _LedgerRow(
                        title: 'Install app updates',
                        detail: 'Only used if you choose to install a new '
                            'verified release downloaded from GitHub.',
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
