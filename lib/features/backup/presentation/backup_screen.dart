import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/backup/application/backup_controller.dart';
import 'package:vynl/features/backup/domain/backup_models.dart';

/// Local export, AES-256-GCM encrypted backup, and restore screen.
class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key});

  Future<String?> _promptNewPassphrase(BuildContext context) async {
    final first = TextEditingController();
    final confirm = TextEditingController();
    String? errorText;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Encrypt backup'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: first,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Passphrase'),
              ),
              const SizedBox(height: VynlSpacing.sm),
              TextField(
                controller: confirm,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'Confirm passphrase',
                  errorText: errorText,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (first.text.length < 6) {
                  setDialogState(() {
                    errorText = 'Use at least 6 characters.';
                  });
                  return;
                }
                if (first.text != confirm.text) {
                  setDialogState(() {
                    errorText = 'Passphrases do not match.';
                  });
                  return;
                }
                Navigator.of(dialogContext).pop(first.text);
              },
              child: const Text('Export'),
            ),
          ],
        ),
      ),
    );
    first.dispose();
    confirm.dispose();
    return result;
  }

  Future<String?> _promptUnlockPassphrase(BuildContext context) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Unlock encrypted backup'),
        content: TextField(
          controller: controller,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Passphrase'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(backupControllerProvider.notifier);
    final file = await controller.pickBackupFile();
    if (file == null || !context.mounted) {
      return;
    }
    String? passphrase;
    if (BackupCryptoService.isEncryptedEnvelope(file.content)) {
      passphrase = await _promptUnlockPassphrase(context);
      if (passphrase == null || !context.mounted) {
        return;
      }
    }
    await controller.restoreFromContent(file: file, passphrase: passphrase);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(backupControllerProvider);
    final controller = ref.read(backupControllerProvider.notifier);
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & restore')),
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
                const VynlSectionHeader(title: 'Export local data'),
                const SizedBox(height: VynlSpacing.sm),
                VynlSurfacePanel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: <Widget>[
                      ListTile(
                        leading: Icon(
                          Icons.lock_outline_rounded,
                          color: colors.inkPrimary,
                        ),
                        title: const Text('Export encrypted backup'),
                        subtitle: const Text(
                          'AES-256-GCM with PBKDF2-HMAC-SHA256 passphrase key',
                        ),
                        onTap: state.isBusy
                            ? null
                            : () async {
                                final pass =
                                    await _promptNewPassphrase(context);
                                if (pass != null) {
                                  unawaited(
                                    controller.exportBackup(passphrase: pass),
                                  );
                                }
                              },
                      ),
                      const Divider(),
                      ListTile(
                        leading: Icon(
                          Icons.file_upload_outlined,
                          color: colors.inkPrimary,
                        ),
                        title: const Text('Export JSON backup'),
                        subtitle: const Text(
                          'Playlists, lyrics, stats, folders, and settings',
                        ),
                        onTap: state.isBusy
                            ? null
                            : () => unawaited(controller.exportBackup()),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                const VynlSectionHeader(title: 'Import & restore'),
                const SizedBox(height: VynlSpacing.sm),
                VynlSurfacePanel(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: Icon(
                      Icons.file_download_outlined,
                      color: colors.inkPrimary,
                    ),
                    title: const Text('Restore from backup file'),
                    subtitle: const Text(
                      'Supports JSON and encrypted .vynlbackup files',
                    ),
                    onTap: state.isBusy
                        ? null
                        : () => unawaited(_restore(context, ref)),
                  ),
                ),
                if (state.isBusy) ...<Widget>[
                  const SizedBox(height: VynlSpacing.md),
                  const LinearProgressIndicator(),
                ],
                if (state.lastError != null) ...<Widget>[
                  const SizedBox(height: VynlSpacing.md),
                  VynlSurfacePanel(
                    child: Text(
                      state.lastError!,
                      style: textTheme.bodySmall?.copyWith(color: colors.error),
                    ),
                  ),
                ] else if (state.lastMessage != null) ...<Widget>[
                  const SizedBox(height: VynlSpacing.md),
                  VynlSurfacePanel(
                    child: Text(
                      state.lastMessage!,
                      style: textTheme.bodySmall,
                    ),
                  ),
                ],
                const SizedBox(height: VynlSpacing.md),
                Text(
                  'Audio files stay on your device. App lock PIN hashes are '
                  'never included in backups.',
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.inkSecondary,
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
