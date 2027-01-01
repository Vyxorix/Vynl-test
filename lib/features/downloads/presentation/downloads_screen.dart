import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';

/// Consumer screen for offline mode, download policy, storage, and queue.
class DownloadsScreen extends ConsumerStatefulWidget {
  const DownloadsScreen({super.key});

  @override
  ConsumerState<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends ConsumerState<DownloadsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
          ref.read(downloadsControllerProvider.notifier).refreshEnvironment(),
        );
      }
    });
  }

  Future<void> _confirmClearArtworkCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear artwork cache?'),
        content: const Text(
          'Removes cached cover images only. Your audio files stay untouched.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref.read(downloadsControllerProvider.notifier).clearArtworkCache();
    }
  }

  Future<void> _confirmClearPartialDownloads() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear incomplete saved files?'),
        content: const Text(
          'Removes unfinished temporary files inside app storage. '
          'Saved songs and your device music stay untouched.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref
          .read(downloadsControllerProvider.notifier)
          .clearPartialDownloads();
    }
  }

  Future<void> _confirmRemoveDownload(DownloadRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove offline copy?'),
        content: Text(
          'Removes "${record.title}" from Vynl\'s private storage.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref
          .read(downloadsControllerProvider.notifier)
          .removeDownload(record.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(downloadsControllerProvider);
    final controller = ref.read(downloadsControllerProvider.notifier);
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );
    final storage = state.storageUsage;
    final locations = storage.locations;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline storage'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Refresh storage and connection',
            onPressed: () {
              unawaited(controller.refreshEnvironment());
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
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
                if (state.offlineMode)
                  const Padding(
                    padding: EdgeInsets.only(bottom: VynlSpacing.md),
                    child: _ConnectivityBanner(
                      icon: Icons.cloud_off_rounded,
                      title: 'Offline mode is on',
                      subtitle:
                          'Only device music and saved offline songs are used.',
                    ),
                  )
                else if (state.networkType == NetworkConnectionType.none)
                  const Padding(
                    padding: EdgeInsets.only(bottom: VynlSpacing.md),
                    child: _ConnectivityBanner(
                      icon: Icons.wifi_off_rounded,
                      title: 'No network connection',
                      subtitle: 'Waiting items resume when you reconnect.',
                    ),
                  ),
                const VynlSectionHeader(title: 'Offline'),
                const SizedBox(height: VynlSpacing.sm),
                VynlSurfacePanel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: <Widget>[
                      SwitchListTile(
                        value: state.offlineMode,
                        onChanged: (enabled) {
                          unawaited(controller.setOfflineMode(enabled));
                        },
                        title: Text(
                          'Offline mode',
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          'Keep playback and browsing on local and saved music',
                          style: textTheme.bodySmall,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: VynlSpacing.md,
                          vertical: VynlSpacing.xxs,
                        ),
                      ),
                      const Divider(),
                      SwitchListTile(
                        value: state.wifiOnlyDownloads,
                        onChanged: (enabled) {
                          unawaited(controller.setWifiOnlyDownloads(enabled));
                        },
                        title: Text(
                          'Save offline over Wi-Fi only',
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          'Pause saving offline on mobile data',
                          style: textTheme.bodySmall,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: VynlSpacing.md,
                          vertical: VynlSpacing.xxs,
                        ),
                      ),
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: VynlSpacing.md,
                          vertical: VynlSpacing.sm,
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              switch (state.networkType) {
                                NetworkConnectionType.wifi =>
                                  Icons.wifi_rounded,
                                NetworkConnectionType.cellular =>
                                  Icons.signal_cellular_alt_rounded,
                                NetworkConnectionType.other =>
                                  Icons.lan_rounded,
                                NetworkConnectionType.none =>
                                  Icons.wifi_off_rounded,
                              },
                              size: 20,
                              color: colors.inkSecondary,
                            ),
                            const SizedBox(width: VynlSpacing.sm),
                            Expanded(
                              child: Text(
                                'Connection',
                                style: textTheme.bodyMedium,
                              ),
                            ),
                            Text(
                              state.networkType.displayLabel,
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.inkPrimary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (locations.isNotEmpty) ...<Widget>[
                  const SizedBox(height: VynlSpacing.lg),
                  const VynlSectionHeader(title: 'Storage location'),
                  const SizedBox(height: VynlSpacing.sm),
                  VynlSurfacePanel(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: <Widget>[
                        for (var i = 0; i < locations.length; i++) ...<Widget>[
                          if (i > 0) const Divider(),
                          _LocationOptionTile(
                            option: locations[i],
                            isSelected:
                                state.activeLocation?.path == locations[i].path,
                            onTap: () {
                              unawaited(
                                controller
                                    .setDownloadLocation(locations[i].path),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: VynlSpacing.lg),
                VynlSectionHeader(
                  title: 'Storage',
                  trailing: Text(
                    '${formatStorageBytes(storage.totalAppManagedBytes)} used',
                    style: VynlTypography.tabular(textTheme.labelSmall),
                  ),
                ),
                const SizedBox(height: VynlSpacing.sm),
                VynlSurfacePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _StorageUsageBar(storage: storage),
                      const SizedBox(height: VynlSpacing.md),
                      _StorageMetricRow(
                        label: 'Saved offline',
                        bytes: storage.downloadsBytes,
                        swatchColor: colors.accent,
                      ),
                      const SizedBox(height: VynlSpacing.xs),
                      _StorageMetricRow(
                        label: 'Artwork cache',
                        bytes: storage.artworkCacheBytes,
                        swatchColor: colors.inkPrimary,
                      ),
                      const SizedBox(height: VynlSpacing.xs),
                      _StorageMetricRow(
                        label: 'Playlist covers',
                        bytes: storage.playlistArtBytes,
                        swatchColor: colors.inkSecondary,
                      ),
                      const SizedBox(height: VynlSpacing.xs),
                      _StorageMetricRow(
                        label: 'Incomplete files',
                        bytes: storage.partialDownloadBytes,
                        swatchColor: colors.error,
                      ),
                      const SizedBox(height: VynlSpacing.xs),
                      _StorageMetricRow(
                        label: 'Library database',
                        bytes: storage.databaseBytes,
                        swatchColor: colors.border,
                      ),
                      if (storage.freeBytes > 0) ...<Widget>[
                        const Padding(
                          padding:
                              EdgeInsets.symmetric(vertical: VynlSpacing.xs),
                          child: Divider(),
                        ),
                        _StorageMetricRow(
                          label: 'Available device space',
                          bytes: storage.freeBytes,
                        ),
                      ],
                      if (state.statusMessage != null) ...<Widget>[
                        const SizedBox(height: VynlSpacing.sm),
                        Text(
                          state.statusMessage!,
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.accent,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      const SizedBox(height: VynlSpacing.md),
                      Wrap(
                        spacing: VynlSpacing.sm,
                        runSpacing: VynlSpacing.xs,
                        children: <Widget>[
                          OutlinedButton.icon(
                            onPressed: state.isBusy
                                ? null
                                : () {
                                    unawaited(_confirmClearArtworkCache());
                                  },
                            icon: const Icon(Icons.cleaning_services_outlined),
                            label: const Text('Clear artwork cache'),
                          ),
                          OutlinedButton.icon(
                            onPressed: state.isBusy
                                ? null
                                : () {
                                    unawaited(_confirmClearPartialDownloads());
                                  },
                            icon: const Icon(Icons.delete_sweep_outlined),
                            label: const Text('Clear incomplete'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                VynlSectionHeader(
                  title: 'Queue',
                  trailing: state.downloads.isEmpty
                      ? null
                      : Text(
                          '${state.downloads.length} '
                          '${state.downloads.length == 1 ? 'item' : 'items'}',
                          style: VynlTypography.tabular(textTheme.labelSmall),
                        ),
                ),
                const SizedBox(height: VynlSpacing.sm),
                if (state.downloads.isEmpty)
                  const VynlEmptyState(
                    icon: Icons.offline_pin_outlined,
                    title: 'Nothing saved offline',
                    message:
                        'Songs you make available offline appear here and are removed if you uninstall Vynl.',
                  )
                else
                  VynlSurfacePanel(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: <Widget>[
                        for (var i = 0;
                            i < state.downloads.length;
                            i++) ...<Widget>[
                          if (i > 0) const Divider(),
                          _DownloadQueueTile(
                            record: state.downloads[i],
                            onPause: () {
                              unawaited(
                                controller.pauseDownload(state.downloads[i].id),
                              );
                            },
                            onResume: () {
                              unawaited(
                                controller
                                    .resumeDownload(state.downloads[i].id),
                              );
                            },
                            onRetry: () {
                              unawaited(
                                controller.retryDownload(state.downloads[i].id),
                              );
                            },
                            onCancel: () {
                              unawaited(
                                controller
                                    .cancelDownload(state.downloads[i].id),
                              );
                            },
                            onRemove: () {
                              unawaited(
                                _confirmRemoveDownload(state.downloads[i]),
                              );
                            },
                          ),
                        ],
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

class _ConnectivityBanner extends StatelessWidget {
  const _ConnectivityBanner({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: VynlSpacing.md,
        vertical: VynlSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceMuted,
        borderRadius: BorderRadius.circular(VynlSpacing.panelRadius),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, color: colors.accent, size: 20),
          const SizedBox(width: VynlSpacing.sm),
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
                Text(subtitle, style: textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LocationOptionTile extends StatelessWidget {
  const _LocationOptionTile({
    required this.option,
    required this.isSelected,
    required this.onTap,
  });

  final DownloadLocationOption option;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: isSelected,
      button: true,
      child: InkWell(
        onTap: onTap,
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
                Icon(
                  option.isRemovable
                      ? Icons.sd_storage_outlined
                      : Icons.folder_outlined,
                  color: isSelected ? colors.accent : colors.inkSecondary,
                  size: 20,
                ),
                const SizedBox(width: VynlSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        option.label,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                      Text(
                        '${formatStorageBytes(option.freeBytes)} available',
                        style: VynlTypography.tabular(textTheme.bodySmall),
                      ),
                    ],
                  ),
                ),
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

class _StorageUsageBar extends StatelessWidget {
  const _StorageUsageBar({required this.storage});

  final StorageUsageSnapshot storage;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final total = storage.totalAppManagedBytes;

    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 8,
        child: total <= 0
            ? ColoredBox(color: colors.surfaceMuted)
            : Row(
                children: <Widget>[
                  if (storage.downloadsBytes > 0)
                    Expanded(
                      flex: storage.downloadsBytes,
                      child: ColoredBox(color: colors.accent),
                    ),
                  if (storage.artworkCacheBytes > 0)
                    Expanded(
                      flex: storage.artworkCacheBytes,
                      child: ColoredBox(color: colors.inkPrimary),
                    ),
                  if (storage.playlistArtBytes > 0)
                    Expanded(
                      flex: storage.playlistArtBytes,
                      child: ColoredBox(color: colors.inkSecondary),
                    ),
                  if (storage.partialDownloadBytes > 0)
                    Expanded(
                      flex: storage.partialDownloadBytes,
                      child: ColoredBox(color: colors.error),
                    ),
                  if (storage.databaseBytes > 0)
                    Expanded(
                      flex: storage.databaseBytes,
                      child: ColoredBox(color: colors.border),
                    ),
                ],
              ),
      ),
    );
  }
}

class _StorageMetricRow extends StatelessWidget {
  const _StorageMetricRow({
    required this.label,
    required this.bytes,
    this.swatchColor,
  });

  final String label;
  final int bytes;
  final Color? swatchColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: <Widget>[
        if (swatchColor != null) ...<Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: swatchColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: VynlSpacing.xs),
        ],
        Expanded(
          child: Text(label, style: textTheme.bodySmall),
        ),
        Text(
          formatStorageBytes(bytes),
          style: VynlTypography.tabular(textTheme.bodySmall),
        ),
      ],
    );
  }
}

class _DownloadQueueTile extends StatelessWidget {
  const _DownloadQueueTile({
    required this.record,
    required this.onPause,
    required this.onResume,
    required this.onRetry,
    required this.onCancel,
    required this.onRemove,
  });

  final DownloadRecord record;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onRetry;
  final VoidCallback onCancel;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final isFailed = record.status == DownloadStatus.failed;
    final isCompleted = record.status == DownloadStatus.completed;
    final canPause = record.supportsPauseResume &&
        (record.status == DownloadStatus.downloading ||
            record.status == DownloadStatus.queued ||
            record.status == DownloadStatus.waitingForNetwork ||
            record.status == DownloadStatus.waitingForWifi);
    final canResume = record.status == DownloadStatus.paused;
    final canRetry = record.status == DownloadStatus.failed ||
        record.status == DownloadStatus.cancelled;
    final bytesText = record.totalBytes != null && record.totalBytes! > 0
        ? '${formatStorageBytes(record.bytesDownloaded)} / '
            '${formatStorageBytes(record.totalBytes!)}'
        : formatStorageBytes(record.bytesDownloaded);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: VynlSpacing.md,
        vertical: VynlSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                isCompleted
                    ? Icons.offline_pin_rounded
                    : isFailed
                        ? Icons.error_outline_rounded
                        : Icons.downloading_rounded,
                color: isCompleted
                    ? colors.accent
                    : isFailed
                        ? colors.error
                        : colors.inkSecondary,
                size: 20,
              ),
              const SizedBox(width: VynlSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      record.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      record.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (canPause)
                IconButton(
                  tooltip: 'Pause ${record.title}',
                  onPressed: onPause,
                  icon: const Icon(Icons.pause_rounded, size: 20),
                ),
              if (canResume)
                IconButton(
                  tooltip: 'Resume ${record.title}',
                  onPressed: onResume,
                  icon: const Icon(Icons.play_arrow_rounded, size: 20),
                ),
              if (canRetry)
                IconButton(
                  tooltip: 'Retry ${record.title}',
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                ),
              if (!record.status.isTerminal)
                IconButton(
                  tooltip: 'Cancel ${record.title}',
                  onPressed: onCancel,
                  icon: const Icon(Icons.close_rounded, size: 20),
                )
              else
                IconButton(
                  tooltip: 'Remove ${record.title}',
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                ),
            ],
          ),
          const SizedBox(height: VynlSpacing.xs),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  record.errorMessage ?? record.status.displayLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: isFailed ? colors.error : colors.inkSecondary,
                  ),
                ),
              ),
              const SizedBox(width: VynlSpacing.xs),
              Text(
                bytesText,
                style: VynlTypography.tabular(textTheme.labelSmall),
              ),
            ],
          ),
          if (!record.status.isTerminal) ...<Widget>[
            const SizedBox(height: VynlSpacing.xxs),
            LinearProgressIndicator(
              value: record.progressFraction,
              minHeight: 3,
              backgroundColor: colors.surfaceMuted,
              color: colors.accent,
            ),
          ],
        ],
      ),
    );
  }
}
