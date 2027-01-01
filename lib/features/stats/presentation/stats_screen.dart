import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/core/widgets/vynl_wordmark.dart';
import 'package:vynl/features/stats/application/stats_controller.dart';
import 'package:vynl/features/stats/domain/stats_models.dart';
import 'package:vynl/features/stats/presentation/profile_editor_sheet.dart';

/// Private, on-device listening statistics and monthly recap screen.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(statsControllerProvider.notifier).refresh());
      }
    });
  }

  Future<void> _confirmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset listening stats?'),
        content: const Text(
          'Deletes all locally recorded listening events and history. '
          'Your songs, likes, and playlists stay untouched.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref.read(statsControllerProvider.notifier).resetStatistics();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(statsControllerProvider);
    final controller = ref.read(statsControllerProvider.notifier);
    final snapshot = state.snapshot;
    final profile = state.profile;
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );
    final goalMinutes = profile.monthlyGoalMinutes;
    final monthMinutes = snapshot.thisMonthListenedMs ~/ 60000;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Listening stats'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Edit local profile',
            onPressed: () => unawaited(showProfileEditorSheet(context)),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Reset statistics',
            onPressed:
                snapshot.isEmpty ? null : () => unawaited(_confirmReset()),
            icon: const Icon(Icons.delete_outline_rounded),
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
                VynlSurfacePanel(
                  padding: EdgeInsets.zero,
                  child: SwitchListTile(
                    value: state.privateSessionEnabled,
                    onChanged: (enabled) {
                      unawaited(controller.setPrivateSessionEnabled(enabled));
                    },
                    title: Text(
                      'Private listening session',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      state.privateSessionEnabled
                          ? 'Plays are paused from stats and history'
                          : 'Stats stay strictly on this device',
                      style: textTheme.bodySmall,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: VynlSpacing.md,
                      vertical: VynlSpacing.xxs,
                    ),
                  ),
                ),
                const SizedBox(height: VynlSpacing.md),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (final range in StatsTimeRange.values) ...<Widget>[
                        ChoiceChip(
                          label: Text(range.label),
                          selected: state.selectedRange == range,
                          onSelected: (_) => controller.setRange(range),
                        ),
                        const SizedBox(width: VynlSpacing.xs),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.md),
                if (state.isLoading)
                  const Padding(
                    padding: EdgeInsets.all(VynlSpacing.xl),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.isEmpty)
                  const VynlEmptyState(
                    icon: Icons.bar_chart_rounded,
                    title: 'No listening data yet',
                    message: 'Listen to music with private mode off to build '
                        'on-device stats and monthly recaps.',
                  )
                else ...<Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _MetricTile(
                          label: 'Listening time',
                          value: formatListeningDuration(
                            snapshot.totalListenedMs,
                          ),
                        ),
                      ),
                      const SizedBox(width: VynlSpacing.sm),
                      Expanded(
                        child: _MetricTile(
                          label: 'Plays',
                          value: '${snapshot.totalPlays}',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: VynlSpacing.sm),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _MetricTile(
                          label: 'Sessions',
                          value: '${snapshot.sessions.length}',
                        ),
                      ),
                      const SizedBox(width: VynlSpacing.sm),
                      Expanded(
                        child: _MetricTile(
                          label: 'Skip rate',
                          value: '${(snapshot.skipRate * 100).round()}%',
                        ),
                      ),
                    ],
                  ),
                  if (goalMinutes != null && goalMinutes > 0) ...<Widget>[
                    const SizedBox(height: VynlSpacing.md),
                    VynlSurfacePanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  'Monthly goal',
                                  style: textTheme.labelMedium,
                                ),
                              ),
                              Text(
                                '$monthMinutes / $goalMinutes min',
                                style: VynlTypography.tabular(
                                  textTheme.labelSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: VynlSpacing.xs),
                          LinearProgressIndicator(
                            value: (monthMinutes / goalMinutes).clamp(0.0, 1.0),
                            minHeight: 6,
                            backgroundColor: colors.surfaceMuted,
                            color: colors.accent,
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (snapshot.personalityTitle != null) ...<Widget>[
                    const SizedBox(height: VynlSpacing.md),
                    VynlSurfacePanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            snapshot.personalityTitle!,
                            style: textTheme.titleMedium?.copyWith(
                              color: colors.accent,
                            ),
                          ),
                          if (snapshot.personalitySummary != null) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              snapshot.personalitySummary!,
                              style: textTheme.bodySmall,
                            ),
                          ],
                          if (snapshot.currentMonthRecap != null &&
                              !snapshot.currentMonthRecap!.isEmpty) ...<Widget>[
                            const SizedBox(height: VynlSpacing.sm),
                            OutlinedButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => MonthlyRecapScreen(
                                      recap: snapshot.currentMonthRecap!,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.auto_stories_outlined),
                              label: Text(
                                'Open ${snapshot.currentMonthRecap!.monthLabel} recap',
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: VynlSpacing.lg),
                  const VynlSectionHeader(title: 'Activity (last 12 weeks)'),
                  const SizedBox(height: VynlSpacing.sm),
                  VynlSurfacePanel(
                    child: _HeatmapGrid(days: snapshot.heatmapDays),
                  ),
                  if (snapshot.topSongs.isNotEmpty) ...<Widget>[
                    const SizedBox(height: VynlSpacing.lg),
                    const VynlSectionHeader(title: 'Top songs'),
                    const SizedBox(height: VynlSpacing.sm),
                    _RankedListPanel(items: snapshot.topSongs.take(5).toList()),
                  ],
                  if (snapshot.topArtists.isNotEmpty) ...<Widget>[
                    const SizedBox(height: VynlSpacing.lg),
                    const VynlSectionHeader(title: 'Top artists'),
                    const SizedBox(height: VynlSpacing.sm),
                    _RankedListPanel(
                      items: snapshot.topArtists.take(5).toList(),
                    ),
                  ],
                  if (snapshot.topAlbums.isNotEmpty) ...<Widget>[
                    const SizedBox(height: VynlSpacing.lg),
                    const VynlSectionHeader(title: 'Top albums'),
                    const SizedBox(height: VynlSpacing.sm),
                    _RankedListPanel(
                      items: snapshot.topAlbums.take(5).toList(),
                    ),
                  ],
                  if (snapshot.topGenres.isNotEmpty) ...<Widget>[
                    const SizedBox(height: VynlSpacing.lg),
                    const VynlSectionHeader(title: 'Top genres'),
                    const SizedBox(height: VynlSpacing.sm),
                    _RankedListPanel(
                      items: snapshot.topGenres.take(5).toList(),
                    ),
                  ],
                  if (snapshot.bySource.isNotEmpty) ...<Widget>[
                    const SizedBox(height: VynlSpacing.lg),
                    const VynlSectionHeader(title: 'By source'),
                    const SizedBox(height: VynlSpacing.sm),
                    VynlSurfacePanel(
                      child: Column(
                        children: <Widget>[
                          for (final item in snapshot.bySource) ...<Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    item.sourceLabel,
                                    style: textTheme.bodyMedium,
                                  ),
                                ),
                                Text(
                                  '${(item.fraction * 100).round()}% · '
                                  '${formatListeningDuration(item.listenedMs)}',
                                  style: VynlTypography.tabular(
                                    textTheme.labelSmall,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: VynlSpacing.xxs),
                            LinearProgressIndicator(
                              value: item.fraction.clamp(0.0, 1.0),
                              minHeight: 4,
                              backgroundColor: colors.surfaceMuted,
                              color: colors.accent,
                            ),
                            const SizedBox(height: VynlSpacing.xs),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (snapshot.firstTimeBuckets.isNotEmpty) ...<Widget>[
                    const SizedBox(height: VynlSpacing.lg),
                    const VynlSectionHeader(title: 'First-time listens'),
                    const SizedBox(height: VynlSpacing.sm),
                    VynlSurfacePanel(
                      child: Column(
                        children: <Widget>[
                          for (final bucket
                              in snapshot.firstTimeBuckets.reversed.take(4))
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: VynlSpacing.xxs,
                              ),
                              child: Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      bucket.yearMonth,
                                      style: VynlTypography.tabular(
                                        textTheme.bodySmall,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${bucket.newTracks} songs · '
                                    '${bucket.newArtists} artists',
                                    style: VynlTypography.tabular(
                                      textTheme.labelSmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: VynlSpacing.lg),
                  const VynlSectionHeader(title: 'Sessions & skip patterns'),
                  const SizedBox(height: VynlSpacing.sm),
                  VynlSurfacePanel(
                    child: Column(
                      children: <Widget>[
                        _SimpleStatRow(
                          label: 'Average session',
                          value: formatListeningDuration(
                            snapshot.averageSessionMs,
                          ),
                        ),
                        const Divider(),
                        _SimpleStatRow(
                          label: 'Longest session',
                          value: formatListeningDuration(
                            snapshot.longestSessionMs,
                          ),
                        ),
                        const Divider(),
                        _SimpleStatRow(
                          label: 'Tracks skipped',
                          value:
                              '${snapshot.totalSkips} / ${snapshot.totalPlays}',
                        ),
                      ],
                    ),
                  ),
                  if (snapshot.recentHistory.isNotEmpty) ...<Widget>[
                    const SizedBox(height: VynlSpacing.lg),
                    const VynlSectionHeader(title: 'Recent history'),
                    const SizedBox(height: VynlSpacing.sm),
                    VynlSurfacePanel(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: <Widget>[
                          for (var i = 0;
                              i < snapshot.recentHistory.take(10).length;
                              i++) ...<Widget>[
                            if (i > 0) const Divider(),
                            ListTile(
                              title: Text(
                                snapshot.recentHistory[i].title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                snapshot.recentHistory[i].artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Text(
                                snapshot.recentHistory[i].wasSkipped
                                    ? 'Skipped'
                                    : formatListeningDuration(
                                        snapshot.recentHistory[i].listenedMs,
                                      ),
                                style: VynlTypography.tabular(
                                  textTheme.labelSmall,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: VynlSpacing.xl),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// On-device monthly Vynl Recap summary screen with offline PNG card export.
class MonthlyRecapScreen extends StatefulWidget {
  const MonthlyRecapScreen({
    required this.recap,
    super.key,
  });

  final MonthlyRecap recap;

  @override
  State<MonthlyRecapScreen> createState() => _MonthlyRecapScreenState();
}

class _MonthlyRecapScreenState extends State<MonthlyRecapScreen> {
  final GlobalKey _cardKey = GlobalKey();
  bool _exporting = false;

  Future<void> _exportPngCard() async {
    if (_exporting) {
      return;
    }
    setState(() => _exporting = true);
    try {
      final renderObj = _cardKey.currentContext?.findRenderObject();
      if (renderObj is! RenderRepaintBoundary) {
        return;
      }
      final image = await renderObj.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) {
        return;
      }
      final bytes = byteData.buffer.asUint8List();
      final slug = widget.recap.monthLabel
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-');
      const channel = MethodChannel('com.vyxorix.vynl/local_audio');
      await channel.invokeMethod<String>(
        'saveBinaryFile',
        <String, Object?>{
          'fileName': 'vynl-recap-$slug.png',
          'mimeType': 'image/png',
          'bytes': bytes,
        },
      );
    } on Object {
      // Strictly best-effort local file export.
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final recap = widget.recap;
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text('${recap.monthLabel} recap'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Save recap image',
            onPressed: _exporting ? null : () => unawaited(_exportPngCard()),
            icon: _exporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(VynlSpacing.lg),
          children: <Widget>[
            RepaintBoundary(
              key: _cardKey,
              child: Container(
                padding: const EdgeInsets.all(VynlSpacing.lg),
                decoration: BoxDecoration(
                  color: colors.canvas,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: colors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const VynlWordmark(height: 18),
                        const Spacer(),
                        Text(
                          recap.monthLabel,
                          style: textTheme.labelMedium?.copyWith(
                            color: colors.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: VynlSpacing.md),
                    Text(
                      formatListeningDuration(recap.totalListenedMs),
                      style: textTheme.displaySmall?.copyWith(
                        color: colors.accent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${recap.totalPlays} plays · '
                      '${recap.uniqueTracks} songs · '
                      '${recap.uniqueArtists} artists',
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: VynlSpacing.md),
                    if (recap.topSong != null) ...<Widget>[
                      _RecapTile(
                        label: 'Top song',
                        title: recap.topSong!.title,
                        subtitle: recap.topSong!.subtitle,
                      ),
                      const SizedBox(height: VynlSpacing.sm),
                    ],
                    if (recap.topArtist != null) ...<Widget>[
                      _RecapTile(
                        label: 'Top artist',
                        title: recap.topArtist!.title,
                        subtitle: formatListeningDuration(
                          recap.topArtist!.listenedMs,
                        ),
                      ),
                      const SizedBox(height: VynlSpacing.sm),
                    ],
                    if (recap.topAlbum != null) ...<Widget>[
                      _RecapTile(
                        label: 'Top album',
                        title: recap.topAlbum!.title,
                        subtitle: recap.topAlbum!.subtitle,
                      ),
                      const SizedBox(height: VynlSpacing.sm),
                    ],
                    if (recap.topGenre != null) ...<Widget>[
                      _RecapTile(
                        label: 'Top genre',
                        title: recap.topGenre!.title,
                        subtitle: '${recap.topGenre!.playCount} plays',
                      ),
                      const SizedBox(height: VynlSpacing.sm),
                    ],
                    if (recap.personalityTitle != null)
                      VynlSurfacePanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              recap.personalityTitle!,
                              style: textTheme.titleMedium,
                            ),
                            if (recap.personalitySummary != null)
                              Text(
                                recap.personalitySummary!,
                                style: textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return VynlSurfacePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: textTheme.labelSmall),
          const SizedBox(height: 4),
          Text(
            value,
            style: VynlTypography.tabular(textTheme.headlineSmall),
          ),
        ],
      ),
    );
  }
}

class _RankedListPanel extends StatelessWidget {
  const _RankedListPanel({required this.items});

  final List<RankedStatItem> items;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return VynlSurfacePanel(
      padding: EdgeInsets.zero,
      child: Column(
        children: <Widget>[
          for (var i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0) const Divider(),
            ListTile(
              leading: SizedBox(
                width: 24,
                child: Text(
                  '${i + 1}',
                  textAlign: TextAlign.center,
                  style: VynlTypography.tabular(textTheme.labelMedium),
                ),
              ),
              title: Text(
                items[i].title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                items[i].subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Text(
                formatListeningDuration(items[i].listenedMs),
                style: VynlTypography.tabular(textTheme.labelSmall),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HeatmapGrid extends StatelessWidget {
  const _HeatmapGrid({required this.days});

  final List<HeatmapDay> days;

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    const columns = 12;
    const rows = 7;

    Color colorForIntensity(int level) {
      return switch (level) {
        0 => colors.surfaceMuted,
        1 => colors.accent.withValues(alpha: 0.28),
        2 => colors.accent.withValues(alpha: 0.52),
        3 => colors.accent.withValues(alpha: 0.76),
        _ => colors.accent,
      };
    }

    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: <Widget>[
        for (var i = 0; i < days.length && i < columns * rows; i++)
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: colorForIntensity(days[i].intensity),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

class _SimpleStatRow extends StatelessWidget {
  const _SimpleStatRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: VynlSpacing.xs),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: textTheme.bodySmall)),
          Text(value, style: VynlTypography.tabular(textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _RecapTile extends StatelessWidget {
  const _RecapTile({
    required this.label,
    required this.title,
    required this.subtitle,
  });

  final String label;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return VynlSurfacePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: textTheme.labelSmall),
          const SizedBox(height: 2),
          Text(title, style: textTheme.titleMedium),
          Text(subtitle, style: textTheme.bodySmall),
        ],
      ),
    );
  }
}
