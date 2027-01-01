import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_spacing.dart';
import 'package:vynl/core/theme/vynl_typography.dart';
import 'package:vynl/core/widgets/vynl_section_header.dart';
import 'package:vynl/core/widgets/vynl_surface_panel.dart';
import 'package:vynl/features/backup/application/backup_controller.dart';
import 'package:vynl/features/effects/application/audio_effects_controller.dart';
import 'package:vynl/features/effects/data/autoeq_parser.dart';
import 'package:vynl/features/effects/domain/audio_effects_models.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';

/// Consumer equalizer and audio-effects screen backed by real Android audiofx.
///
/// Clearly communicates hardware/Android limitations and never pretends an
/// effect or visualizer is active when unsupported or unpermitted.
class EqualizerScreen extends ConsumerStatefulWidget {
  const EqualizerScreen({super.key});

  @override
  ConsumerState<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends ConsumerState<EqualizerScreen>
    with WidgetsBindingObserver {
  AudioEffectsController? _effectsController;
  StreamSubscription<List<double>>? _visualizerSub;
  List<double> _bars = const <double>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _effectsController = ref.read(audioEffectsControllerProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final controller = _effectsController;
      if (controller != null) {
        unawaited(controller.refreshEnvironment());
        unawaited(controller.syncVisualizerForScreen(visible: true));
      }
      _visualizerSub =
          ref.read(audioEffectsBridgeProvider).visualizerBars.listen((bars) {
        if (mounted) {
          setState(() => _bars = bars);
        }
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed;
    final controller = _effectsController;
    if (controller != null) {
      unawaited(controller.syncVisualizerForScreen(visible: visible));
    }
    if (!visible && mounted) {
      setState(() => _bars = const <double>[]);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_visualizerSub?.cancel());
    _visualizerSub = null;
    final controller = _effectsController;
    _effectsController = null;
    if (controller != null) {
      unawaited(controller.syncVisualizerForScreen(visible: false));
    }
    super.dispose();
  }

  Future<void> _promptSavePreset() async {
    final savedName = await showDialog<String>(
      context: context,
      builder: (_) => const _SavePresetDialog(),
    );
    if (savedName != null && savedName.trim().isNotEmpty && mounted) {
      await ref
          .read(audioEffectsControllerProvider.notifier)
          .saveCustomPreset(savedName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(audioEffectsControllerProvider);
    final controller = ref.read(audioEffectsControllerProvider.notifier);
    final isPlaying = ref.watch(
      playbackControllerProvider.select((s) => s.isPlaying),
    );
    final colors = context.vynlColors;
    final textTheme = Theme.of(context).textTheme;
    final horizontalPadding = VynlSpacing.pageHorizontalPadding(
      MediaQuery.sizeOf(context).width,
    );

    final caps = state.capabilities;
    final profile = state.activeProfile;
    final displayBandCount =
        caps.eqSupported && caps.bandCount > 0 ? caps.bandCount : 10;
    final displayFreqs =
        caps.eqSupported && caps.centerFrequenciesHz.length == displayBandCount
            ? caps.centerFrequenciesHz
            : kIso10BandFrequenciesHz;
    final displayGains = profile.resampleForBandCount(displayBandCount);
    final minGain = caps.eqSupported ? caps.minGainDb : -12.0;
    final maxGain = caps.eqSupported ? caps.maxGainDb : 12.0;
    final eqControlsEnabled = profile.enabled && caps.eqSupported;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Equalizer & effects'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Import AutoEq .txt',
            onPressed: () async {
              final picked =
                  await ref.read(backupFileBridgeProvider).pickBackupFile();
              if (picked == null || picked.content.trim().isEmpty) {
                return;
              }
              final parsed = parseAutoEqText(
                picked.content,
                fallbackName: picked.name.replaceAll('.txt', ''),
              );
              if (parsed == null) {
                return;
              }
              await controller.setEnabled(true);
              await controller.setPreampDb(parsed.preampDb);
              for (var i = 0; i < parsed.bandGainsDb.length; i++) {
                await controller.setBandGainDb(i, parsed.bandGainsDb[i]);
              }
            },
            icon: const Icon(Icons.file_open_outlined),
          ),
          IconButton(
            tooltip: 'Reset equalizer',
            onPressed: () {
              unawaited(controller.resetActiveProfile());
            },
            icon: const Icon(Icons.restart_alt_rounded),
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
                  child: Column(
                    children: <Widget>[
                      SwitchListTile(
                        value: profile.enabled,
                        onChanged: (enabled) {
                          unawaited(controller.setEnabled(enabled));
                        },
                        title: Text(
                          'Audio effects',
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          caps.sessionAttached
                              ? '${caps.activeDevice.label}'
                                  '${caps.eqSupported ? ' · ${caps.bandCount}-band EQ' : ' · EQ unavailable'}'
                              : '${caps.activeDevice.label} · Start playback to attach',
                          style: textTheme.bodySmall,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: VynlSpacing.md,
                          vertical: VynlSpacing.xxs,
                        ),
                      ),
                      const Divider(),
                      SwitchListTile(
                        value: state.config.perDeviceEnabled,
                        onChanged: (enabled) {
                          unawaited(controller.setPerDeviceEnabled(enabled));
                        },
                        title: Text(
                          'Per-device profiles',
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          state.config.perDeviceEnabled
                              ? 'Active profile: ${caps.activeDevice.label}'
                              : 'Use one shared profile across outputs',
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
                VynlSectionHeader(
                  title: 'Visualizer',
                  trailing: Switch(
                    value: state.config.visualizerEnabled,
                    onChanged: (enabled) {
                      unawaited(controller.setVisualizerEnabled(enabled));
                    },
                  ),
                ),
                const SizedBox(height: VynlSpacing.xs),
                VynlSurfacePanel(
                  child: SizedBox(
                    height: 64,
                    child: state.config.visualizerEnabled &&
                            state.visualizerActive &&
                            isPlaying &&
                            _bars.isNotEmpty
                        ? RepaintBoundary(
                            child: CustomPaint(
                              painter: _VisualizerPainter(
                                bars: _bars,
                                color: colors.accent,
                                mutedColor: colors.surfaceMuted,
                              ),
                              size: Size.infinite,
                            ),
                          )
                        : Center(
                            child: Text(
                              state.visualizerStatusMessage ??
                                  (!state.config.visualizerEnabled
                                      ? 'Off · saves battery when disabled'
                                      : !isPlaying
                                          ? 'Play audio to see live levels'
                                          : 'Waiting for audio data'),
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                VynlSectionHeader(
                  title: 'Presets',
                  trailing: TextButton.icon(
                    onPressed: () {
                      unawaited(_promptSavePreset());
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Save'),
                  ),
                ),
                const SizedBox(height: VynlSpacing.xs),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (final preset in state.config.allPresets) ...<Widget>[
                        InputChip(
                          label: Text(preset.name),
                          selected: profile.activePresetId == preset.id,
                          onSelected: (_) {
                            unawaited(controller.selectPreset(preset));
                          },
                          onDeleted: preset.isBuiltIn
                              ? null
                              : () {
                                  unawaited(
                                    controller.deleteCustomPreset(preset.id),
                                  );
                                },
                        ),
                        const SizedBox(width: VynlSpacing.xs),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                VynlSectionHeader(
                  title: 'Preamp',
                  trailing: Text(
                    caps.preampSupported
                        ? '${profile.preampDb >= 0 ? '+' : ''}'
                            '${profile.preampDb.toStringAsFixed(1)} dB'
                        : 'Unsupported',
                    style: VynlTypography.tabular(textTheme.labelSmall),
                  ),
                ),
                const SizedBox(height: VynlSpacing.xs),
                VynlSurfacePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Slider(
                        value: profile.preampDb.clamp(-12.0, 12.0),
                        min: -12.0,
                        max: 12.0,
                        onChanged: profile.enabled && caps.preampSupported
                            ? (v) => unawaited(controller.setPreampDb(v))
                            : null,
                      ),
                      if (!caps.preampSupported)
                        Text(
                          caps.sessionAttached
                              ? 'Preamp requires Android 9+ DynamicsProcessing.'
                              : 'Start playback to check preamp support.',
                          style: textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                VynlSectionHeader(
                  title: caps.eqSupported
                      ? '${caps.bandCount}-band equalizer'
                      : 'Equalizer',
                  trailing: caps.eqSupported && !caps.isTenBand
                      ? Text(
                          'Hardware limit: ${caps.bandCount} bands',
                          style: textTheme.labelSmall,
                        )
                      : null,
                ),
                const SizedBox(height: VynlSpacing.xs),
                VynlSurfacePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (!caps.eqSupported)
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: VynlSpacing.sm,
                          ),
                          child: Text(
                            caps.sessionAttached
                                ? 'This device does not expose equalizer '
                                    'support for this audio session.'
                                : 'Start playback to detect supported '
                                    'equalizer bands on this device.',
                            style: textTheme.bodySmall,
                          ),
                        ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: <Widget>[
                            for (var i = 0; i < displayBandCount; i++)
                              SizedBox(
                                width: 48,
                                child: Column(
                                  children: <Widget>[
                                    Text(
                                      '${displayGains[i] >= 0 ? '+' : ''}'
                                      '${displayGains[i].round()}',
                                      style: VynlTypography.tabular(
                                        textTheme.labelSmall,
                                      ),
                                    ),
                                    SizedBox(
                                      height: 164,
                                      child: RotatedBox(
                                        quarterTurns: 3,
                                        child: Slider(
                                          value: displayGains[i].clamp(
                                            minGain,
                                            maxGain,
                                          ),
                                          min: minGain,
                                          max: maxGain,
                                          onChanged: eqControlsEnabled
                                              ? (v) => unawaited(
                                                    controller.setBandGainDb(
                                                      i,
                                                      v,
                                                    ),
                                                  )
                                              : null,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      formatFrequencyHz(displayFreqs[i]),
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
                  ),
                ),
                const SizedBox(height: VynlSpacing.lg),
                const VynlSectionHeader(title: 'Effects'),
                const SizedBox(height: VynlSpacing.xs),
                VynlSurfacePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _EffectSliderRow(
                        label: 'Bass boost',
                        value: profile.bassBoost,
                        supported: caps.bassBoostSupported,
                        enabled: profile.enabled && caps.bassBoostSupported,
                        sessionAttached: caps.sessionAttached,
                        onChanged: (v) => unawaited(controller.setBassBoost(v)),
                      ),
                      const Divider(),
                      const SizedBox(height: VynlSpacing.xs),
                      _EffectSliderRow(
                        label: 'Virtualizer',
                        value: profile.virtualizer,
                        supported: caps.virtualizerSupported,
                        enabled: profile.enabled && caps.virtualizerSupported,
                        sessionAttached: caps.sessionAttached,
                        onChanged: (v) =>
                            unawaited(controller.setVirtualizer(v)),
                      ),
                      const Divider(),
                      const SizedBox(height: VynlSpacing.xs),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              'Stereo balance',
                              style: textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: profile.enabled &&
                                    caps.balanceSupported &&
                                    profile.balance != 0.0
                                ? () => unawaited(controller.setBalance(0.0))
                                : null,
                            child: Text(
                              !caps.balanceSupported
                                  ? 'Unsupported'
                                  : _formatBalanceLabel(profile.balance),
                              style: VynlTypography.tabular(
                                textTheme.labelSmall,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: profile.balance.clamp(-1.0, 1.0),
                        min: -1.0,
                        max: 1.0,
                        onChanged: profile.enabled && caps.balanceSupported
                            ? (v) => unawaited(controller.setBalance(v))
                            : null,
                      ),
                      if (!caps.balanceSupported)
                        Text(
                          caps.sessionAttached
                              ? 'Balance needs Android 9+ DynamicsProcessing.'
                              : 'Start playback to check balance support.',
                          style: textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: VynlSpacing.md),
                Text(
                  'Audio processing depends on Android version and output '
                  'hardware. Some Bluetooth or USB paths bypass app effects.',
                  style: textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _formatBalanceLabel(double balance) {
  if (balance.abs() < 0.02) {
    return 'Center';
  }
  final pct = (balance.abs() * 100).round();
  return balance < 0 ? 'L $pct%' : 'R $pct%';
}

class _EffectSliderRow extends StatelessWidget {
  const _EffectSliderRow({
    required this.label,
    required this.value,
    required this.supported,
    required this.enabled,
    required this.sessionAttached,
    required this.onChanged,
  });

  final String label;
  final double value;
  final bool supported;
  final bool enabled;
  final bool sessionAttached;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Text(
              supported
                  ? '${(value * 100).round()}%'
                  : sessionAttached
                      ? 'Not supported'
                      : 'Waiting',
              style: VynlTypography.tabular(textTheme.labelSmall),
            ),
          ],
        ),
        Slider(
          value: value.clamp(0.0, 1.0),
          onChanged: enabled ? onChanged : null,
        ),
      ],
    );
  }
}

class _VisualizerPainter extends CustomPainter {
  const _VisualizerPainter({
    required this.bars,
    required this.color,
    required this.mutedColor,
  });

  final List<double> bars;
  final Color color;
  final Color mutedColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) {
      return;
    }
    const gap = 3.0;
    final barWidth =
        ((size.width - gap * (bars.length - 1)) / bars.length).clamp(2.0, 24.0);
    final bgPaint = Paint()..color = mutedColor;
    final fgPaint = Paint()..color = color;

    for (var i = 0; i < bars.length; i++) {
      final left = i * (barWidth + gap);
      final bgRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, 0, barWidth, size.height),
        const Radius.circular(2),
      );
      canvas.drawRRect(bgRect, bgPaint);

      final barHeight = (bars[i].clamp(0.0, 1.0) * size.height).clamp(
        2.0,
        size.height,
      );
      final fgRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, size.height - barHeight, barWidth, barHeight),
        const Radius.circular(2),
      );
      canvas.drawRRect(fgRect, fgPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _VisualizerPainter oldDelegate) {
    return oldDelegate.bars != bars || oldDelegate.color != color;
  }
}

class _SavePresetDialog extends StatefulWidget {
  const _SavePresetDialog();

  @override
  State<_SavePresetDialog> createState() => _SavePresetDialogState();
}

class _SavePresetDialogState extends State<_SavePresetDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Save preset'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'Preset name'),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
