import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/effects/data/android_audio_effects_bridge.dart';
import 'package:vynl/features/effects/domain/audio_effects_models.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';

final audioEffectsBridgeProvider = Provider<AudioEffectsBridge>((ref) {
  return const AndroidAudioEffectsBridge();
});

final audioEffectsControllerProvider =
    NotifierProvider<AudioEffectsController, AudioEffectsState>(
  AudioEffectsController.new,
);

/// Immutable view state for equalizer bands, presets, effects, and device info.
@immutable
class AudioEffectsState {
  const AudioEffectsState({
    this.config = const AudioEffectsConfig(),
    this.capabilities = const AudioEffectsCapabilities(),
    this.visualizerActive = false,
    this.visualizerStatusMessage,
  });

  final AudioEffectsConfig config;
  final AudioEffectsCapabilities capabilities;
  final bool visualizerActive;
  final String? visualizerStatusMessage;

  AudioEffectsProfile get activeProfile =>
      config.profileForDevice(capabilities.activeDevice.id);

  static const Object _unset = Object();

  AudioEffectsState copyWith({
    AudioEffectsConfig? config,
    AudioEffectsCapabilities? capabilities,
    bool? visualizerActive,
    Object? visualizerStatusMessage = _unset,
  }) {
    return AudioEffectsState(
      config: config ?? this.config,
      capabilities: capabilities ?? this.capabilities,
      visualizerActive: visualizerActive ?? this.visualizerActive,
      visualizerStatusMessage: identical(visualizerStatusMessage, _unset)
          ? this.visualizerStatusMessage
          : visualizerStatusMessage as String?,
    );
  }
}

/// Coordinates real Android DSP attachment, presets, per-device persistence,
/// and foreground-only live FFT visualization.
class AudioEffectsController extends Notifier<AudioEffectsState> {
  StreamSubscription<int?>? _sessionSub;

  @override
  AudioEffectsState build() {
    final store = ref.watch(localKeyValueStoreProvider);
    final engine = ref.watch(audioEngineProvider);
    final config = AudioEffectsConfig.decode(
      store.getString(StorageKeys.audioEffectsConfig),
    );

    _sessionSub = engine.audioSessionIdStream.listen((sessionId) {
      if (sessionId != null && sessionId > 0) {
        unawaited(_attachAndApply(sessionId));
      }
    });
    ref.onDispose(() {
      unawaited(_sessionSub?.cancel());
      _sessionSub = null;
    });

    return AudioEffectsState(config: config);
  }

  Future<void> refreshEnvironment() async {
    final bridge = ref.read(audioEffectsBridgeProvider);
    final caps = await bridge.getCapabilities();
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(capabilities: caps);
    await _pushActiveProfileToNative();
  }

  Future<void> _attachAndApply(int sessionId) async {
    final bridge = ref.read(audioEffectsBridgeProvider);
    final caps = await bridge.attachSession(sessionId);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(capabilities: caps);
    await _pushActiveProfileToNative();
  }

  Future<void> setEnabled(bool enabled) async {
    await _updateActiveProfile(
      (profile) => profile.copyWith(enabled: enabled),
    );
  }

  Future<void> setPreampDb(double db) async {
    final clamped = db.clamp(-12.0, 12.0);
    await _updateActiveProfile(
      (profile) => profile.copyWith(preampDb: clamped, activePresetId: null),
    );
  }

  Future<void> setBandGainDb(int index, double gainDb) async {
    final clamped = gainDb.clamp(-12.0, 12.0);
    final caps = state.capabilities;
    final bandCount = caps.eqSupported && caps.bandCount > 0
        ? caps.bandCount
        : kIso10BandFrequenciesHz.length;
    if (index < 0 || index >= bandCount) {
      return;
    }
    await _updateActiveProfile((profile) {
      final updated = List<double>.of(profile.bandGainsDb);
      if (bandCount == kIso10BandFrequenciesHz.length) {
        updated[index] = clamped;
      } else {
        // Map legacy hardware slider index proportionally onto 10-band storage.
        final mappedStart = ((index / bandCount) * updated.length).floor();
        final mappedEnd =
            (((index + 1) / bandCount) * updated.length).ceil().clamp(
                  mappedStart + 1,
                  updated.length,
                );
        for (var i = mappedStart; i < mappedEnd; i++) {
          updated[i] = clamped;
        }
      }
      return profile.copyWith(
        bandGainsDb: List<double>.unmodifiable(updated),
        activePresetId: null,
      );
    });
  }

  Future<void> selectPreset(EqualizerPreset preset) async {
    await _updateActiveProfile(
      (profile) => profile.copyWith(
        activePresetId: preset.id,
        bandGainsDb: List<double>.unmodifiable(preset.bandGainsDb),
        preampDb: preset.preampDb,
      ),
    );
  }

  Future<bool> saveCustomPreset(String rawName) async {
    final name = rawName.trim();
    if (name.isEmpty) {
      return false;
    }
    final active = state.activeProfile;
    final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
    final preset = EqualizerPreset(
      id: id,
      name: name,
      bandGainsDb: List<double>.unmodifiable(active.bandGainsDb),
      preampDb: active.preampDb,
      isBuiltIn: false,
    );
    final updatedPresets = <EqualizerPreset>[
      ...state.config.customPresets,
      preset,
    ];
    final nextConfig = state.config.copyWith(customPresets: updatedPresets);
    state = state.copyWith(config: nextConfig);
    await _saveConfig(nextConfig);
    await _updateActiveProfile(
      (profile) => profile.copyWith(activePresetId: id),
    );
    return true;
  }

  Future<void> deleteCustomPreset(String presetId) async {
    final updated = state.config.customPresets
        .where((p) => p.id != presetId)
        .toList(growable: false);
    final current = state.activeProfile;
    final nextConfig = state.config.copyWith(
      customPresets: updated,
      globalProfile: state.config.globalProfile.activePresetId == presetId
          ? state.config.globalProfile.copyWith(activePresetId: null)
          : state.config.globalProfile,
    );
    state = state.copyWith(config: nextConfig);
    await _saveConfig(nextConfig);
    if (current.activePresetId == presetId) {
      await _updateActiveProfile(
        (profile) => profile.copyWith(activePresetId: null),
      );
    }
  }

  Future<void> setBassBoost(double strength) async {
    await _updateActiveProfile(
      (profile) => profile.copyWith(bassBoost: strength.clamp(0.0, 1.0)),
    );
  }

  Future<void> setVirtualizer(double strength) async {
    await _updateActiveProfile(
      (profile) => profile.copyWith(virtualizer: strength.clamp(0.0, 1.0)),
    );
  }

  Future<void> setBalance(double balance) async {
    final safe = balance.clamp(-1.0, 1.0);
    await _updateActiveProfile(
      (profile) => profile.copyWith(balance: safe),
    );
  }

  Future<void> setPerDeviceEnabled(bool enabled) async {
    final deviceId = state.capabilities.activeDevice.id;
    final nextProfiles = Map<String, AudioEffectsProfile>.from(
      state.config.profilesByDevice,
    );
    if (enabled && !nextProfiles.containsKey(deviceId)) {
      nextProfiles[deviceId] = state.config.globalProfile;
    }
    final nextConfig = state.config.copyWith(
      perDeviceEnabled: enabled,
      profilesByDevice: Map<String, AudioEffectsProfile>.unmodifiable(
        nextProfiles,
      ),
    );
    state = state.copyWith(config: nextConfig);
    await _saveConfig(nextConfig);
    await _pushActiveProfileToNative();
  }

  Future<void> resetActiveProfile() async {
    await _updateActiveProfile(
      (profile) => AudioEffectsProfile(enabled: profile.enabled),
    );
  }

  Future<void> setVisualizerEnabled(bool enabled) async {
    final bridge = ref.read(audioEffectsBridgeProvider);
    final nextConfig = state.config.copyWith(visualizerEnabled: enabled);
    state = state.copyWith(
      config: nextConfig,
      visualizerStatusMessage: null,
    );
    await _saveConfig(nextConfig);

    if (!enabled) {
      await bridge.setVisualizerEnabled(false);
      if (ref.mounted) {
        state = state.copyWith(visualizerActive: false);
      }
      return;
    }

    var granted = await bridge.checkVisualizerPermission();
    if (!granted) {
      granted = await bridge.requestVisualizerPermission();
    }
    if (!granted) {
      final disabledConfig = state.config.copyWith(visualizerEnabled: false);
      await _saveConfig(disabledConfig);
      if (ref.mounted) {
        state = state.copyWith(
          config: disabledConfig,
          visualizerActive: false,
          visualizerStatusMessage:
              'Android requires audio permission to read live playback levels.',
        );
      }
      return;
    }

    final active = await bridge.setVisualizerEnabled(true);
    final caps = await bridge.getCapabilities();
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      capabilities: caps,
      visualizerActive: active,
      visualizerStatusMessage:
          active ? null : 'Start playback to enable live audio levels.',
    );
  }

  Future<void> syncVisualizerForScreen({required bool visible}) async {
    if (!ref.mounted) {
      return;
    }
    final bridge = ref.read(audioEffectsBridgeProvider);
    if (!visible || !state.config.visualizerEnabled) {
      await bridge.setVisualizerEnabled(false);
      if (ref.mounted) {
        state = state.copyWith(visualizerActive: false);
      }
      return;
    }
    final granted = await bridge.checkVisualizerPermission();
    if (!granted) {
      if (ref.mounted) {
        state = state.copyWith(visualizerActive: false);
      }
      return;
    }
    final active = await bridge.setVisualizerEnabled(true);
    if (ref.mounted) {
      state = state.copyWith(visualizerActive: active);
    }
  }

  Future<void> _updateActiveProfile(
    AudioEffectsProfile Function(AudioEffectsProfile current) updater,
  ) async {
    final deviceId = state.capabilities.activeDevice.id;
    final current = state.activeProfile;
    final updated = updater(current);
    final nextConfig = state.config.perDeviceEnabled
        ? state.config.copyWith(
            profilesByDevice: Map<String, AudioEffectsProfile>.unmodifiable(
              <String, AudioEffectsProfile>{
                ...state.config.profilesByDevice,
                deviceId: updated,
              },
            ),
          )
        : state.config.copyWith(globalProfile: updated);

    state = state.copyWith(config: nextConfig);
    await _saveConfig(nextConfig);
    await _pushActiveProfileToNative();
  }

  Future<void> _pushActiveProfileToNative() async {
    final bridge = ref.read(audioEffectsBridgeProvider);
    final caps = state.capabilities;
    final profile = state.activeProfile;
    final targetBands = caps.eqSupported && caps.bandCount > 0
        ? profile.resampleForBandCount(caps.bandCount)
        : profile.bandGainsDb;
    final updatedCaps = await bridge.applySettings(
      enabled: profile.enabled,
      preampDb: profile.preampDb,
      balance: profile.balance,
      bandGainsDb: targetBands,
      bassBoost: profile.bassBoost,
      virtualizer: profile.virtualizer,
    );
    if (ref.mounted) {
      state = state.copyWith(capabilities: updatedCaps);
    }
  }

  Future<void> _saveConfig(AudioEffectsConfig config) async {
    await ref
        .read(localKeyValueStoreProvider)
        .setString(StorageKeys.audioEffectsConfig, config.encode());
  }
}
