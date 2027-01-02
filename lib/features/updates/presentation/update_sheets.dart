import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_motion.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/updates/application/update_controller.dart';
import 'package:vynl/features/updates/domain/update_models.dart';

/// Opens the clean "What's in this update" sheet backed by GitHub Releases.
Future<void> showUpdateSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _UpdateSheetContent(),
  );
}

class _UpdateSheetContent extends ConsumerWidget {
  const _UpdateSheetContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(updateControllerProvider);
    final controller = ref.read(updateControllerProvider.notifier);
    final update = state.latestUpdate;

    if (update == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'You\'re up to date',
              style:
                  textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Vynl ${AppInfo.version} is the latest available release.',
              style: textTheme.bodyMedium?.copyWith(color: colors.inkSecondary),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      );
    }

    final isDownloading = state.status == AppUpdateStatus.downloading;
    final isReady = state.status == AppUpdateStatus.readyToInstall;
    final sizeLabel = update.apkSizeBytes > 0
        ? formatStorageBytes(update.apkSizeBytes)
        : null;
    final notesLines = update.releaseNotes
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList(growable: false);

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: colors.accent.withValues(alpha: 0.14),
                      borderRadius:
                          BorderRadius.circular(VynlSpacing.pillRadius),
                      border: Border.all(
                        color: colors.accent.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      '${AppInfo.version} → ${update.version}',
                      style: VynlTypography.tabular(
                        textTheme.labelSmall?.copyWith(
                          color: colors.accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (sizeLabel != null) ...<Widget>[
                    const SizedBox(width: 8),
                    Text(
                      sizeLabel,
                      style: VynlTypography.tabular(textTheme.labelSmall),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Text(
                update.title,
                style: textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'What\'s in this update',
                style: textTheme.labelLarge?.copyWith(
                  color: colors.inkSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.surfaceMuted,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.border),
                ),
                child: notesLines.isEmpty
                    ? Text(
                        'Includes stability improvements and updates.',
                        style: textTheme.bodySmall,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          for (final line in notesLines)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: _NoteLine(line: line),
                            ),
                        ],
                      ),
              ),
              if (state.status == AppUpdateStatus.error &&
                  state.errorMessage != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  state.errorMessage!,
                  style: textTheme.bodySmall?.copyWith(color: colors.error),
                ),
              ],
              if (isDownloading) ...<Widget>[
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: state.downloadProgress > 0
                        ? state.downloadProgress
                        : null,
                    minHeight: 6,
                    color: colors.accent,
                    backgroundColor: colors.surfaceMuted,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Downloading update · '
                  '${(state.downloadProgress * 100).round()}%',
                  style: VynlTypography.tabular(textTheme.labelSmall),
                ),
              ],
              if (isReady) ...<Widget>[
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Icon(
                      state.verifiedSha256
                          ? Icons.verified_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 18,
                      color: colors.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.needsInstallPermission
                            ? 'Ready to install. Allow installing updates '
                                'when Android asks.'
                            : state.verifiedSha256
                                ? 'Download verified and ready to install.'
                                : 'Download complete and ready to install.',
                        style: textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: VynlPressScale(
                  enabled: !isDownloading,
                  child: FilledButton.icon(
                    onPressed: isDownloading
                        ? null
                        : () {
                            if (isReady) {
                              unawaited(controller.triggerPendingInstall());
                            } else {
                              unawaited(controller.downloadAndInstallUpdate());
                            }
                          },
                    icon: Icon(
                      isReady
                          ? Icons.install_mobile_rounded
                          : Icons.system_update_rounded,
                    ),
                    label: Text(
                      isReady
                          ? (state.needsInstallPermission
                              ? 'Allow & install'
                              : 'Install update')
                          : isDownloading
                              ? 'Downloading…'
                              : 'Download & install',
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => unawaited(controller.openReleasePage()),
                      child: const Text('View on GitHub'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextButton(
                      onPressed: () {
                        unawaited(controller.skipLatestVersion());
                        Navigator.of(context).pop();
                      },
                      child: const Text('Skip version'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoteLine extends StatelessWidget {
  const _NoteLine({required this.line});

  final String line;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colors = context.vynlColors;
    if (line.startsWith('#')) {
      final heading = line.replaceFirst(RegExp(r'^#+\s*'), '');
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          heading,
          style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      );
    }
    if (line.startsWith('- ') || line.startsWith('* ')) {
      final body = line.substring(2).trim();
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 7, right: 8),
            child: Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(
                color: colors.accent,
                shape: BoxShape.circle,
              ),
            ),
          ),
          Expanded(
            child: Text(
              body,
              style: textTheme.bodySmall?.copyWith(color: colors.inkPrimary),
            ),
          ),
        ],
      );
    }
    return Text(
      line,
      style: textTheme.bodySmall?.copyWith(color: colors.inkPrimary),
    );
  }
}

/// Dismissible Home card surfacing an active announcement or available update.
class AnnouncementAndUpdateBanner extends ConsumerWidget {
  const AnnouncementAndUpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final disable = MediaQuery.disableAnimationsOf(context);
    final updateState = ref.watch(updateControllerProvider);
    final controller = ref.read(updateControllerProvider.notifier);

    final notice = updateState.activeAnnouncement;
    final hasUpdate = updateState.status == AppUpdateStatus.updateAvailable &&
        updateState.latestUpdate != null;

    Widget content = const SizedBox.shrink();
    if (hasUpdate) {
      final update = updateState.latestUpdate!;
      content = Padding(
        key: ValueKey<String>('update_${update.version}'),
        padding: const EdgeInsets.only(bottom: VynlSpacing.md),
        child: _BannerCard(
          icon: Icons.system_update_rounded,
          title: 'Update ${update.version} available',
          body: 'Tap to see what\'s new and install.',
          accent: colors.accent,
          primaryLabel: 'View',
          onPrimary: () => unawaited(showUpdateSheet(context)),
          onDismiss: () => unawaited(controller.skipLatestVersion()),
          textTheme: textTheme,
        ),
      );
    } else if (notice != null) {
      final icon = switch (notice.severity) {
        AnnouncementSeverity.important => Icons.campaign_rounded,
        AnnouncementSeverity.notice => Icons.notifications_active_outlined,
        AnnouncementSeverity.info => Icons.info_outline_rounded,
      };
      content = Padding(
        key: ValueKey<String>('notice_${notice.id}'),
        padding: const EdgeInsets.only(bottom: VynlSpacing.md),
        child: _BannerCard(
          icon: icon,
          title: notice.title,
          body: notice.body,
          accent: notice.severity == AnnouncementSeverity.important
              ? colors.accent
              : colors.inkPrimary,
          primaryLabel: notice.actionUrl != null
              ? (notice.actionLabel?.isNotEmpty == true
                  ? notice.actionLabel!
                  : 'Open')
              : null,
          onPrimary: notice.actionUrl != null
              ? () => unawaited(
                    controller.openAnnouncementLink(notice.actionUrl!),
                  )
              : null,
          onDismiss: () => unawaited(controller.dismissAnnouncement(notice.id)),
          textTheme: textTheme,
        ),
      );
    }

    return AnimatedSize(
      duration: disable ? Duration.zero : const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: disable ? Duration.zero : const Duration(milliseconds: 200),
        child: content,
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.accent,
    required this.onDismiss,
    required this.textTheme,
    this.primaryLabel,
    this.onPrimary,
  });

  final IconData icon;
  final String title;
  final String body;
  final Color accent;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final VoidCallback onDismiss;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(body, style: textTheme.bodySmall),
                if (primaryLabel != null && onPrimary != null) ...<Widget>[
                  const SizedBox(height: 6),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: const Size(48, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onPrimary,
                    child: Text(primaryLabel!),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: 'Dismiss notice',
            onPressed: onDismiss,
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: colors.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
