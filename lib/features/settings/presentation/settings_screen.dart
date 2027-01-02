import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/config/app_info.dart';
import 'package:vynl/core/localization/vynl_localizations.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/widgets/vynl_empty_state.dart';
import 'package:vynl/core/widgets/vynl_filter_chip.dart';
import 'package:vynl/core/widgets/vynl_motion.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/backup/presentation/backup_screen.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/downloads/presentation/downloads_screen.dart';
import 'package:vynl/features/effects/application/audio_effects_controller.dart';
import 'package:vynl/features/effects/presentation/equalizer_screen.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/presentation/excluded_folders_screen.dart';
import 'package:vynl/features/lyrics/application/lyrics_controller.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/application/playback_enhancements.dart';
import 'package:vynl/features/playback/data/replay_gain_reader.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/security/application/app_lock_controller.dart';
import 'package:vynl/features/security/presentation/app_lock_screen.dart';
import 'package:vynl/features/settings/application/theme_controller.dart';
import 'package:vynl/features/settings/application/visual_preferences.dart';
import 'package:vynl/features/settings/domain/theme_preferences.dart';
import 'package:vynl/features/settings/presentation/diagnostics_screen.dart';
import 'package:vynl/features/settings/presentation/licenses_screen.dart';
import 'package:vynl/features/settings/presentation/privacy_screen.dart';
import 'package:vynl/features/sources/application/sources_providers.dart';
import 'package:vynl/features/sources/presentation/sources_screen.dart';
import 'package:vynl/features/stats/presentation/stats_screen.dart';
import 'package:vynl/features/updates/application/update_controller.dart';
import 'package:vynl/features/updates/domain/update_models.dart';
import 'package:vynl/features/updates/presentation/update_sheets.dart';

/// Searchable application settings screen for appearance, playback, network,
/// storage, backup, security, privacy, and licensing.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  bool _sessionCleared = false;
  Timer? _sessionClearedTimer;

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

  @override
  void dispose() {
    _sessionClearedTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  bool _matches(List<String> keywords) {
    final trimmed = _query.trim().toLowerCase();
    if (trimmed.isEmpty) {
      return true;
    }
    return keywords.any((word) => word.toLowerCase().contains(trimmed));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final l10n = VynlLocalizations.of(context);
    final prefs = ref.watch(themeControllerProvider);
    final themeController = ref.read(themeControllerProvider.notifier);
    final visualPrefs = ref.watch(visualAndScanPrefsProvider);
    final visualController = ref.read(visualAndScanPrefsProvider.notifier);
    final hiddenHomeSections = ref.watch(homeHiddenSectionsProvider);
    final hiddenHomeController = ref.read(homeHiddenSectionsProvider.notifier);
    final localePref = ref.watch(localeControllerProvider);
    final localeController = ref.read(localeControllerProvider.notifier);
    final playback = ref.watch(playbackControllerProvider);
    final playbackController = ref.read(playbackControllerProvider.notifier);
    final showContinueListening = ref.watch(showContinueListeningProvider);
    final enhancements = ref.watch(playbackEnhancementsProvider);
    final enhancementsController =
        ref.read(playbackEnhancementsProvider.notifier);
    final library = ref.watch(libraryControllerProvider);
    final libraryController = ref.read(libraryControllerProvider.notifier);
    final downloads = ref.watch(downloadsControllerProvider);
    final downloadsController = ref.read(downloadsControllerProvider.notifier);
    final sourceCount = ref.watch(
      sourceRegistryProvider.select((s) => s.providers.length),
    );
    final onlineLyricsEnabled = ref.watch(
      lyricsControllerProvider.select((s) => s.onlineLyricsEnabled),
    );
    final effectsEnabled = ref.watch(
      audioEffectsControllerProvider.select((s) => s.activeProfile.enabled),
    );
    final appLockEnabled = ref.watch(
      appLockControllerProvider.select((s) => s.enabled),
    );
    final updateState = ref.watch(updateControllerProvider);
    final updateController = ref.read(updateControllerProvider.notifier);

    final networkStatusLabel = downloads.offlineMode
        ? 'Offline mode enabled'
        : switch (downloads.networkType) {
            NetworkConnectionType.wifi => 'Connected · Wi-Fi',
            NetworkConnectionType.cellular => 'Connected · Mobile data',
            NetworkConnectionType.other => 'Connected',
            NetworkConnectionType.none => 'Offline · No network',
          };
    final downloadsSubtitle = downloads.offlineMode
        ? 'Offline mode on'
        : downloads.storageUsage.totalAppManagedBytes > 0
            ? '${downloads.wifiOnlyDownloads ? 'Wi-Fi only' : 'Any network'} · '
                '${formatStorageBytes(
                downloads.storageUsage.totalAppManagedBytes,
              )}'
            : downloads.wifiOnlyDownloads
                ? 'Wi-Fi only downloads'
                : 'Manage storage and offline mode';

    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );

    final sections = <Widget>[];

    // Live network & offline status chip.
    if (_matches(const <String>['network', 'offline', 'wifi', 'status'])) {
      sections.addAll(<Widget>[
        VynlSurfacePanel(
          child: Row(
            children: <Widget>[
              Icon(
                downloads.offlineMode ||
                        downloads.networkType == NetworkConnectionType.none
                    ? Icons.cloud_off_rounded
                    : Icons.wifi_rounded,
                color: colors.accent,
                size: 20,
              ),
              const SizedBox(width: VynlSpacing.sm),
              Expanded(
                child: Text(
                  networkStatusLabel,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: VynlSpacing.lg),
      ]);
    }

    // Appearance.
    if (_matches(const <String>[
      'appearance',
      'theme',
      'system',
      'light',
      'dark',
      'amoled',
      'black',
    ])) {
      sections.addAll(<Widget>[
        VynlSectionHeader(title: l10n.text('appearance')),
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
                onSelected: (value) =>
                    unawaited(themeController.setPreference(value)),
              ),
              const Divider(),
              _ThemeOptionTile(
                title: 'Light',
                subtitle: 'Warm Paper daylight canvas',
                value: VynlThemePreference.light,
                groupValue: prefs.preference,
                onSelected: (value) =>
                    unawaited(themeController.setPreference(value)),
              ),
              const Divider(),
              _ThemeOptionTile(
                title: 'Dark',
                subtitle: 'Slate Charcoal low-glare canvas',
                value: VynlThemePreference.dark,
                groupValue: prefs.preference,
                onSelected: (value) =>
                    unawaited(themeController.setPreference(value)),
              ),
              const Divider(),
              _ThemeOptionTile(
                title: 'AMOLED',
                subtitle: 'True #000000 black canvas',
                value: VynlThemePreference.amoled,
                groupValue: prefs.preference,
                onSelected: (value) =>
                    unawaited(themeController.setPreference(value)),
              ),
              const Divider(),
              VynlSwitchListTile(
                value: prefs.useAmoledForSystemDark,
                onChanged: (enabled) => unawaited(
                  themeController.setUseAmoledForSystemDark(enabled),
                ),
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
                contentPadding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.xxs,
                ),
              ),
              const Divider(),
              VynlSwitchListTile(
                value: visualPrefs.disableBlur,
                onChanged: (enabled) =>
                    unawaited(visualController.setDisableBlur(enabled)),
                title: Text(
                  'Reduce blur & glow',
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  'Disable frosted glass and ambient glow '
                  'for smoother scrolling',
                  style: textTheme.bodySmall,
                ),
                contentPadding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.xxs,
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Accent color',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: VynlSpacing.xs),
                    Wrap(
                      spacing: VynlSpacing.xs,
                      runSpacing: VynlSpacing.xs,
                      children: <Widget>[
                        for (final preset in VynlAccentPreset.values)
                          ChoiceChip(
                            label: Text(preset.label),
                            selected: visualPrefs.accentPreset == preset,
                            onSelected: (_) => unawaited(
                              visualController.setAccentPreset(preset),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Home sections',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: VynlSpacing.xs),
                    Wrap(
                      spacing: VynlSpacing.xs,
                      runSpacing: VynlSpacing.xs,
                      children: <Widget>[
                        for (final section in VynlHomeSection.values)
                          if (section != VynlHomeSection.recentlyAdded ||
                              downloads.offlineMode)
                            VynlFilterChip(
                              label: Text(section.label),
                              selected:
                                  !hiddenHomeSections.contains(section.id),
                              onSelected: (visible) => unawaited(
                                hiddenHomeController.setVisible(
                                  section,
                                  visible,
                                ),
                              ),
                            ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: VynlSpacing.lg),
      ]);
    }

    // Language & RTL layout.
    if (_matches(const <String>[
      'language',
      'locale',
      'rtl',
      'arabic',
      'english',
      'layout',
    ])) {
      sections.addAll(<Widget>[
        VynlSectionHeader(title: l10n.text('language')),
        const SizedBox(height: VynlSpacing.sm),
        VynlSurfacePanel(
          padding: const EdgeInsetsDirectional.all(VynlSpacing.sm),
          child: Wrap(
            spacing: VynlSpacing.xs,
            runSpacing: VynlSpacing.xs,
            children: <Widget>[
              for (final option in VynlLocalePreference.values)
                ChoiceChip(
                  label: Text(option.label),
                  selected: localePref == option,
                  onSelected: (_) =>
                      unawaited(localeController.setPreference(option)),
                ),
            ],
          ),
        ),
        const SizedBox(height: VynlSpacing.lg),
      ]);
    }

    // Playback.
    if (_matches(const <String>[
      'playback',
      'continue',
      'home',
      'speed',
      'shuffle',
      'repeat',
      'silence',
      'gapless',
      'crossfade',
      'fade',
      'replaygain',
      'loudness',
      'normalize',
      'equalizer',
      'effects',
      'audio',
    ])) {
      sections.addAll(<Widget>[
        VynlSectionHeader(title: l10n.text('playback')),
        const SizedBox(height: VynlSpacing.sm),
        VynlSurfacePanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              VynlSwitchListTile(
                value: showContinueListening,
                onChanged: (enabled) => unawaited(
                  ref
                      .read(showContinueListeningProvider.notifier)
                      .setEnabled(enabled),
                ),
                title: const Text('Show Continue listening on Home'),
                subtitle: const Text(
                  'Surface your last paused session until playback starts',
                ),
                contentPadding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.xxs,
                ),
              ),
              const Divider(),
              VynlSwitchListTile(
                value: playback.isShuffleEnabled,
                onChanged: (_) => unawaited(playbackController.toggleShuffle()),
                title: const Text('Shuffle queue'),
                contentPadding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.xxs,
                ),
              ),
              const Divider(),
              ListTile(
                leading: Icon(Icons.repeat_rounded, color: colors.inkPrimary),
                title: const Text('Repeat mode'),
                subtitle: Text(
                  switch (playback.repeatMode) {
                    PlaybackRepeatMode.off => 'Off',
                    PlaybackRepeatMode.all => 'Repeat queue',
                    PlaybackRepeatMode.one => 'Repeat track',
                  },
                ),
                onTap: () => unawaited(playbackController.cycleRepeatMode()),
              ),
              const Divider(),
              ListTile(
                leading: Icon(Icons.speed_rounded, color: colors.inkPrimary),
                title: const Text('Playback speed'),
                subtitle: Text(formatPlaybackSpeed(playback.speed)),
                onTap: () {
                  final next = switch (playback.speed) {
                    < 1.0 => 1.0,
                    < 1.25 => 1.25,
                    < 1.5 => 1.5,
                    < 2.0 => 2.0,
                    _ => 0.75,
                  };
                  unawaited(playbackController.setSpeed(next));
                },
              ),
              const Divider(),
              VynlSwitchListTile(
                value: enhancements.skipSilence,
                onChanged: (enabled) =>
                    unawaited(enhancementsController.setSkipSilence(enabled)),
                title: const Text('Skip silence'),
                subtitle: const Text('Trim quiet gaps inside audio files'),
                contentPadding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.xxs,
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Crossfade',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: VynlSpacing.xs),
                    Wrap(
                      spacing: VynlSpacing.xs,
                      children: <Widget>[
                        for (final sec
                            in PlaybackEnhancementsPrefs.crossfadePresets)
                          ChoiceChip(
                            label: Text(sec == 0 ? 'Off' : '${sec}s'),
                            selected: enhancements.crossfadeSeconds == sec,
                            onSelected: (_) => unawaited(
                              enhancementsController.setCrossfadeSeconds(sec),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'ReplayGain normalization',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Uses embedded ReplayGain tags from local files',
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: VynlSpacing.xs),
                    Wrap(
                      spacing: VynlSpacing.xs,
                      children: <Widget>[
                        for (final mode in ReplayGainMode.values)
                          ChoiceChip(
                            label: Text(mode.label),
                            selected: enhancements.replayGainMode == mode,
                            onSelected: (_) => unawaited(
                              enhancementsController.setReplayGainMode(mode),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(),
              ListTile(
                leading: Icon(Icons.tune_rounded, color: colors.inkPrimary),
                title: const Text('Equalizer & effects'),
                subtitle: Text(
                  effectsEnabled
                      ? 'Audio processing active'
                      : 'Equalizer, bass boost, and visualizer',
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: colors.inkSecondary,
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const EqualizerScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: VynlSpacing.lg),
      ]);
    }

    // Library.
    if (_matches(const <String>[
      'library',
      'folders',
      'excluded',
      'rescan',
      'refresh',
      'metadata',
    ])) {
      sections.addAll(<Widget>[
        VynlSectionHeader(title: l10n.text('library')),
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
                title: const Text('Excluded folders'),
                subtitle: Text(
                  library.excludedFolders.isEmpty
                      ? 'No folders excluded'
                      : '${library.excludedFolders.length} '
                          '${library.excludedFolders.length == 1 ? 'folder' : 'folders'} excluded',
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
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Minimum track duration',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Hide shorter clips such as ringtones and alerts',
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: VynlSpacing.xs),
                    Wrap(
                      spacing: VynlSpacing.xs,
                      children: <Widget>[
                        for (final ms in VisualAndScanPrefs.durationPresetsMs)
                          ChoiceChip(
                            label: Text(ms == 0 ? 'All' : '${ms ~/ 1000}s'),
                            selected: visualPrefs.minTrackDurationMs == ms,
                            onSelected: (_) => unawaited(
                              visualController.setMinTrackDurationMs(ms),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(),
              ListTile(
                leading: Icon(Icons.sync_rounded, color: colors.inkPrimary),
                title: const Text('Refresh local library'),
                subtitle: Text(
                  library.scanProgress.isScanning
                      ? library.scanProgress.phaseLabel
                      : '${library.totalTrackCount} '
                          '${library.totalTrackCount == 1 ? 'song' : 'songs'} indexed',
                ),
                onTap: library.scanProgress.isScanning
                    ? null
                    : () => unawaited(
                          libraryController.refresh(forceFullRescan: false),
                        ),
              ),
              const Divider(),
              ListTile(
                leading: Icon(
                  Icons.manage_search_rounded,
                  color: colors.inkPrimary,
                ),
                title: const Text('Rescan all songs'),
                subtitle: const Text('Re-read song details and covers'),
                onTap: library.scanProgress.isScanning
                    ? null
                    : () => unawaited(
                          libraryController.refresh(forceFullRescan: true),
                        ),
              ),
            ],
          ),
        ),
        const SizedBox(height: VynlSpacing.lg),
      ]);
    }

    // Sources & network controls.
    if (_matches(const <String>[
      'sources',
      'network',
      'offline',
      'wifi',
      'lyrics',
      'lrclib',
      'downloads',
      'storage',
      'cache',
    ])) {
      sections.addAll(<Widget>[
        VynlSectionHeader(title: l10n.text('network_sources')),
        const SizedBox(height: VynlSpacing.sm),
        VynlSurfacePanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              VynlSwitchListTile(
                value: downloads.offlineMode,
                onChanged: (enabled) =>
                    unawaited(downloadsController.setOfflineMode(enabled)),
                title: const Text('Offline mode'),
                subtitle: const Text('Only use songs saved on this device'),
                contentPadding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.xxs,
                ),
              ),
              const Divider(),
              VynlSwitchListTile(
                value: downloads.wifiOnlyDownloads,
                onChanged: (enabled) => unawaited(
                  downloadsController.setWifiOnlyDownloads(enabled),
                ),
                title: const Text('Save offline on Wi-Fi only'),
                contentPadding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.xxs,
                ),
              ),
              const Divider(),
              VynlSwitchListTile(
                value: ref.watch(dataSaverEnabledProvider),
                onChanged: (enabled) => unawaited(
                  ref
                      .read(dataSaverEnabledProvider.notifier)
                      .setEnabled(enabled),
                ),
                title: const Text('Data saver'),
                subtitle: const Text(
                  'Only prepare 1 song ahead to save mobile data',
                ),
                contentPadding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.xxs,
                ),
              ),
              const Divider(),
              VynlSwitchListTile(
                value: onlineLyricsEnabled,
                onChanged: (enabled) => unawaited(
                  ref
                      .read(lyricsControllerProvider.notifier)
                      .setOnlineLyricsEnabled(enabled),
                ),
                title: const Text('Online lyrics'),
                subtitle: const Text(
                  'Look up lyrics for local songs when you ask',
                ),
                contentPadding: const EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.xxs,
                ),
              ),
              const Divider(),
              ListTile(
                leading: Icon(
                  Icons.library_music_outlined,
                  color: colors.inkPrimary,
                ),
                title: const Text('Music sources'),
                subtitle: Text(
                  sourceCount == 1
                      ? 'Local library active'
                      : '$sourceCount sources registered',
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: colors.inkSecondary,
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SourcesScreen(),
                    ),
                  );
                },
              ),
              const Divider(),
              ListTile(
                leading: Icon(
                  Icons.download_for_offline_outlined,
                  color: colors.inkPrimary,
                ),
                title: const Text('Offline storage'),
                subtitle: Text(downloadsSubtitle),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: colors.inkSecondary,
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const DownloadsScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: VynlSpacing.lg),
      ]);
    }

    // Data, backup & stats.
    if (_matches(const <String>[
      'backup',
      'export',
      'import',
      'restore',
      'encrypted',
      'stats',
      'profile',
      'history',
    ])) {
      sections.addAll(<Widget>[
        VynlSectionHeader(title: l10n.text('backup')),
        const SizedBox(height: VynlSpacing.sm),
        VynlSurfacePanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              ListTile(
                leading: Icon(Icons.backup_outlined, color: colors.inkPrimary),
                title: const Text('Backup & restore'),
                subtitle: const Text(
                  'Export JSON or encrypted backup and restore',
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: colors.inkSecondary,
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BackupScreen(),
                    ),
                  );
                },
              ),
              const Divider(),
              ListTile(
                leading: Icon(
                  Icons.bar_chart_rounded,
                  color: colors.inkPrimary,
                ),
                title: const Text('Listening stats & profile'),
                subtitle: const Text(
                  'Private on-device history, recaps, and profile',
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: colors.inkSecondary,
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const StatsScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: VynlSpacing.lg),
      ]);
    }

    // Security & privacy.
    if (_matches(const <String>[
      'security',
      'lock',
      'pin',
      'biometric',
      'privacy',
      'permissions',
    ])) {
      sections.addAll(<Widget>[
        VynlSectionHeader(title: l10n.text('security')),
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
                title: const Text('App lock'),
                subtitle: Text(
                  appLockEnabled
                      ? 'PIN lock enabled'
                      : 'Optional PIN and biometric lock',
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: colors.inkSecondary,
                ),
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
                  _sessionCleared
                      ? Icons.check_circle_outline_rounded
                      : Icons.cookie_outlined,
                  color: _sessionCleared ? colors.accent : colors.inkPrimary,
                ),
                title: const Text('Clear online session'),
                subtitle: Text(
                  _sessionCleared
                      ? 'Session cleared'
                      : 'Reset online browsing session stored on this device',
                ),
                onTap: () async {
                  await ref
                      .read(onlineControllerProvider.notifier)
                      .clearCookies();
                  if (!mounted) {
                    return;
                  }
                  setState(() => _sessionCleared = true);
                  _sessionClearedTimer?.cancel();
                  _sessionClearedTimer = Timer(
                    const Duration(seconds: 2),
                    () {
                      if (mounted) {
                        setState(() => _sessionCleared = false);
                      }
                    },
                  );
                },
              ),
              const Divider(),
              ListTile(
                leading: Icon(
                  Icons.privacy_tip_outlined,
                  color: colors.inkPrimary,
                ),
                title: const Text('Privacy & permissions'),
                subtitle: const Text(
                  'Active permissions and external services',
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: colors.inkSecondary,
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const PrivacyScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: VynlSpacing.lg),
      ]);
    }

    // About, updates & licenses.
    if (_matches(const <String>[
      'about',
      'update',
      'updates',
      'release',
      'notice',
      'announcement',
      'version',
      'license',
      'licenses',
      'acknowledgements',
      'open source',
    ])) {
      final updateSubtitle = switch (updateState.status) {
        AppUpdateStatus.checking => 'Checking for updates…',
        AppUpdateStatus.updateAvailable =>
          'Update ${updateState.latestUpdate?.version ?? ''} available — '
              'tap to view',
        AppUpdateStatus.downloading =>
          'Downloading ${(updateState.downloadProgress * 100).round()}%…',
        AppUpdateStatus.readyToInstall => 'Ready to install — tap to continue',
        AppUpdateStatus.upToDate => 'Up to date (v${AppInfo.version})',
        AppUpdateStatus.error =>
          updateState.errorMessage ?? 'Could not check right now',
        AppUpdateStatus.idle => 'Check GitHub Releases for new versions',
      };
      sections.addAll(<Widget>[
        VynlSectionHeader(title: l10n.text('about')),
        const SizedBox(height: VynlSpacing.sm),
        VynlSurfacePanel(
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              const Padding(
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: VynlSpacing.md,
                  vertical: VynlSpacing.sm,
                ),
                child: Column(
                  children: <Widget>[
                    _InfoRow(label: 'Version', value: AppInfo.version),
                    Divider(),
                    _InfoRow(label: 'License', value: AppInfo.licenseId),
                  ],
                ),
              ),
              const Divider(),
              VynlSwitchListTile(
                value: updateState.autoCheckEnabled,
                onChanged: (enabled) => unawaited(
                  updateController.setAutoCheckEnabled(enabled),
                ),
                title: const Text('Auto-check for updates & notices'),
                subtitle: const Text(
                  'Silently check GitHub Releases when online',
                ),
              ),
              const Divider(),
              ListTile(
                leading: VynlAnimatedIcon(
                  icon: updateState.status == AppUpdateStatus.updateAvailable ||
                          updateState.status == AppUpdateStatus.readyToInstall
                      ? Icons.system_update_rounded
                      : Icons.update_rounded,
                  color: updateState.status == AppUpdateStatus.updateAvailable
                      ? colors.accent
                      : colors.inkPrimary,
                ),
                title: const Text('Check for updates'),
                subtitle: Text(updateSubtitle),
                trailing: updateState.status == AppUpdateStatus.checking
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        Icons.chevron_right_rounded,
                        color: colors.inkSecondary,
                      ),
                onTap: () {
                  if (updateState.status == AppUpdateStatus.updateAvailable ||
                      updateState.status == AppUpdateStatus.downloading ||
                      updateState.status == AppUpdateStatus.readyToInstall) {
                    unawaited(showUpdateSheet(context));
                  } else {
                    unawaited(updateController.checkNow(manual: true));
                  }
                },
              ),
              const Divider(),
              ListTile(
                leading: Icon(
                  Icons.bug_report_outlined,
                  color: colors.inkPrimary,
                ),
                title: const Text('Diagnostics'),
                subtitle: const Text('Local error log (never uploaded)'),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: colors.inkSecondary,
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const DiagnosticsScreen(),
                    ),
                  );
                },
              ),
              const Divider(),
              ListTile(
                leading: Icon(
                  Icons.description_outlined,
                  color: colors.inkPrimary,
                ),
                title: const Text('Licenses & acknowledgements'),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: colors.inkSecondary,
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LicensesScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ]);
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.text('settings'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: VynlSpacing.maxContentWidth,
            ),
            child: ListView(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: horizontalPadding,
                vertical: VynlSpacing.md,
              ),
              children: <Widget>[
                TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    hintText: l10n.text('search_settings'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: VynlSpacing.md),
                if (sections.isEmpty)
                  VynlEmptyState(
                    icon: Icons.search_off_rounded,
                    title: l10n.text('no_matching_settings'),
                    message: 'Try another keyword.',
                  )
                else
                  ...sections,
                const SizedBox(height: VynlSpacing.xl),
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
            padding: const EdgeInsetsDirectional.symmetric(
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
                VynlAnimatedIcon(
                  icon: isSelected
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
                style: textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
