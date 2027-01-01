import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Standard ISO 10-band center frequencies (Hz).
const List<int> kIso10BandFrequenciesHz = <int>[
  31,
  62,
  125,
  250,
  500,
  1000,
  2000,
  4000,
  8000,
  16000,
];

/// Formats a frequency in Hz (e.g. `31 Hz`, `1 kHz`, `16 kHz`).
String formatFrequencyHz(int hz) {
  if (hz >= 1000) {
    final khz = hz / 1000.0;
    return khz == khz.roundToDouble()
        ? '${khz.round()} kHz'
        : '${khz.toStringAsFixed(1)} kHz';
  }
  return '$hz Hz';
}

/// Active Android audio output route used for optional per-device EQ profiles.
@immutable
class AudioOutputDevice {
  const AudioOutputDevice({
    required this.id,
    required this.label,
    this.productName,
    this.sampleRateHint,
    this.encodingHint,
  });

  final String id;
  final String label;
  final String? productName;
  final String? sampleRateHint;
  final String? encodingHint;

  static const AudioOutputDevice speaker = AudioOutputDevice(
    id: 'speaker',
    label: 'Phone speaker',
  );

  static AudioOutputDevice fromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return speaker;
    }
    final id = (raw['id'] as String?)?.trim();
    final label = (raw['label'] as String?)?.trim();
    if (id == null || id.isEmpty || label == null || label.isEmpty) {
      return speaker;
    }
    final productName = (raw['productName'] as String?)?.trim();
    final sampleRateHint = (raw['sampleRateHint'] as String?)?.trim();
    final encodingHint = (raw['encodingHint'] as String?)?.trim();
    return AudioOutputDevice(
      id: id,
      label: label,
      productName:
          productName != null && productName.isNotEmpty ? productName : null,
      sampleRateHint: sampleRateHint != null && sampleRateHint.isNotEmpty
          ? sampleRateHint
          : null,
      encodingHint:
          encodingHint != null && encodingHint.isNotEmpty ? encodingHint : null,
    );
  }
}

/// Built-in or user-created 10-band equalizer preset.
@immutable
class EqualizerPreset {
  const EqualizerPreset({
    required this.id,
    required this.name,
    required this.bandGainsDb,
    this.preampDb = 0.0,
    this.isBuiltIn = false,
  });

  final String id;
  final String name;
  final List<double> bandGainsDb;
  final double preampDb;
  final bool isBuiltIn;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'bandGainsDb': bandGainsDb,
        'preampDb': preampDb,
      };

  static EqualizerPreset? fromJson(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }
    final id = raw['id'] as String?;
    final name = raw['name'] as String?;
    final rawBands = raw['bandGainsDb'];
    if (id == null || id.isEmpty || name == null || name.isEmpty) {
      return null;
    }
    final gains = <double>[];
    if (rawBands is List<Object?>) {
      for (final item in rawBands) {
        if (item is num) {
          gains.add(item.toDouble().clamp(-12.0, 12.0));
        }
      }
    }
    if (gains.length != kIso10BandFrequenciesHz.length) {
      return null;
    }
    final preamp =
        (raw['preampDb'] as num?)?.toDouble().clamp(-12.0, 12.0) ?? 0.0;
    return EqualizerPreset(
      id: id,
      name: name,
      bandGainsDb: List<double>.unmodifiable(gains),
      preampDb: preamp,
      isBuiltIn: false,
    );
  }
}

/// Curated built-in 10-band EQ presets.
const List<EqualizerPreset> kBuiltInEqPresets = <EqualizerPreset>[
  EqualizerPreset(
    id: 'flat',
    name: 'Flat',
    isBuiltIn: true,
    bandGainsDb: <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  ),
  EqualizerPreset(
    id: 'warm_analog',
    name: 'Warm',
    isBuiltIn: true,
    preampDb: -1.0,
    bandGainsDb: <double>[2, 2.5, 2, 1, 0, -0.5, -1, -0.5, 0.5, 1],
  ),
  EqualizerPreset(
    id: 'bass_boost',
    name: 'Bass',
    isBuiltIn: true,
    preampDb: -2.0,
    bandGainsDb: <double>[6, 5, 4, 2, 0.5, 0, 0, 0, 0, 0],
  ),
  EqualizerPreset(
    id: 'vocal',
    name: 'Vocal',
    isBuiltIn: true,
    bandGainsDb: <double>[-2, -1, 0, 1, 3, 4, 3, 1.5, 0, -1],
  ),
  EqualizerPreset(
    id: 'acoustic',
    name: 'Acoustic',
    isBuiltIn: true,
    bandGainsDb: <double>[2, 2, 1, 0, 1, 1.5, 2, 2.5, 2, 1.5],
  ),
  EqualizerPreset(
    id: 'rock',
    name: 'Rock',
    isBuiltIn: true,
    preampDb: -1.5,
    bandGainsDb: <double>[4, 3, 1.5, -0.5, -1.5, -0.5, 1.5, 3, 3.5, 4],
  ),
  EqualizerPreset(
    id: 'electronic',
    name: 'Electronic',
    isBuiltIn: true,
    preampDb: -2.0,
    bandGainsDb: <double>[5, 4.5, 2, 0, -1, 0, 1.5, 3, 4.5, 5],
  ),
  EqualizerPreset(
    id: 'treble',
    name: 'Bright',
    isBuiltIn: true,
    preampDb: -1.0,
    bandGainsDb: <double>[-1, -1, -0.5, 0, 0, 1, 2.5, 4, 5, 5.5],
  ),
];

/// Hardware and Android API capabilities reported by the native DSP bridge.
@immutable
class AudioEffectsCapabilities {
  const AudioEffectsCapabilities({
    this.sessionAttached = false,
    this.eqSupported = false,
    this.eqBackend = 'none',
    this.preampSupported = false,
    this.balanceSupported = false,
    this.bassBoostSupported = false,
    this.virtualizerSupported = false,
    this.bandCount = 0,
    this.centerFrequenciesHz = const <int>[],
    this.minGainDb = -12.0,
    this.maxGainDb = 12.0,
    this.visualizerPermissionGranted = false,
    this.visualizerSupported = false,
    this.activeDevice = AudioOutputDevice.speaker,
  });

  final bool sessionAttached;
  final bool eqSupported;
  final String eqBackend;
  final bool preampSupported;
  final bool balanceSupported;
  final bool bassBoostSupported;
  final bool virtualizerSupported;
  final int bandCount;
  final List<int> centerFrequenciesHz;
  final double minGainDb;
  final double maxGainDb;
  final bool visualizerPermissionGranted;
  final bool visualizerSupported;
  final AudioOutputDevice activeDevice;

  bool get isTenBand => eqSupported && bandCount >= 10;

  static AudioEffectsCapabilities fromMap(Map<Object?, Object?>? raw) {
    if (raw == null) {
      return const AudioEffectsCapabilities();
    }
    final rawFreqs = raw['centerFrequenciesHz'];
    final freqs = <int>[];
    if (rawFreqs is List<Object?>) {
      for (final f in rawFreqs) {
        if (f is num) {
          freqs.add(f.toInt());
        }
      }
    }
    return AudioEffectsCapabilities(
      sessionAttached: (raw['sessionAttached'] as bool?) ?? false,
      eqSupported: (raw['eqSupported'] as bool?) ?? false,
      eqBackend: (raw['eqBackend'] as String?) ?? 'none',
      preampSupported: (raw['preampSupported'] as bool?) ?? false,
      balanceSupported: (raw['balanceSupported'] as bool?) ?? false,
      bassBoostSupported: (raw['bassBoostSupported'] as bool?) ?? false,
      virtualizerSupported: (raw['virtualizerSupported'] as bool?) ?? false,
      bandCount: (raw['bandCount'] as num?)?.toInt() ?? 0,
      centerFrequenciesHz: List<int>.unmodifiable(freqs),
      minGainDb: (raw['minGainDb'] as num?)?.toDouble() ?? -12.0,
      maxGainDb: (raw['maxGainDb'] as num?)?.toDouble() ?? 12.0,
      visualizerPermissionGranted:
          (raw['visualizerPermissionGranted'] as bool?) ?? false,
      visualizerSupported: (raw['visualizerSupported'] as bool?) ?? false,
      activeDevice: AudioOutputDevice.fromMap(raw['activeDevice']),
    );
  }
}

/// Persisted EQ and audio effects settings for one profile (global or device).
@immutable
class AudioEffectsProfile {
  const AudioEffectsProfile({
    this.enabled = false,
    this.activePresetId = 'flat',
    this.bandGainsDb = const <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    this.preampDb = 0.0,
    this.balance = 0.0,
    this.bassBoost = 0.0,
    this.virtualizer = 0.0,
  });

  final bool enabled;
  final String? activePresetId;
  final List<double> bandGainsDb;
  final double preampDb;
  final double balance;
  final double bassBoost;
  final double virtualizer;

  /// Linearly resamples the 10-band gains to fit legacy hardware (e.g. 5-band).
  List<double> resampleForBandCount(int targetCount) {
    if (targetCount <= 0) {
      return const <double>[];
    }
    if (bandGainsDb.length == targetCount) {
      return bandGainsDb;
    }
    if (targetCount == 1) {
      final sum = bandGainsDb.fold<double>(0, (a, b) => a + b);
      return <double>[sum / bandGainsDb.length];
    }
    final result = <double>[];
    final maxSrc = bandGainsDb.length - 1;
    for (var i = 0; i < targetCount; i++) {
      final pos = (i / (targetCount - 1)) * maxSrc;
      final lower = pos.floor();
      final upper = pos.ceil();
      final frac = pos - lower;
      final val = bandGainsDb[lower] * (1.0 - frac) + bandGainsDb[upper] * frac;
      result.add(double.parse(val.toStringAsFixed(2)));
    }
    return result;
  }

  static const Object _unset = Object();

  AudioEffectsProfile copyWith({
    bool? enabled,
    Object? activePresetId = _unset,
    List<double>? bandGainsDb,
    double? preampDb,
    double? balance,
    double? bassBoost,
    double? virtualizer,
  }) {
    return AudioEffectsProfile(
      enabled: enabled ?? this.enabled,
      activePresetId: identical(activePresetId, _unset)
          ? this.activePresetId
          : activePresetId as String?,
      bandGainsDb: bandGainsDb ?? this.bandGainsDb,
      preampDb: preampDb ?? this.preampDb,
      balance: balance ?? this.balance,
      bassBoost: bassBoost ?? this.bassBoost,
      virtualizer: virtualizer ?? this.virtualizer,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'enabled': enabled,
        'activePresetId': activePresetId,
        'bandGainsDb': bandGainsDb,
        'preampDb': preampDb,
        'balance': balance,
        'bassBoost': bassBoost,
        'virtualizer': virtualizer,
      };

  static AudioEffectsProfile fromJson(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return const AudioEffectsProfile();
    }
    final rawBands = raw['bandGainsDb'];
    final gains = <double>[];
    if (rawBands is List<Object?>) {
      for (final item in rawBands) {
        if (item is num) {
          gains.add(item.toDouble().clamp(-12.0, 12.0));
        }
      }
    }
    final normalizedBands = gains.length == kIso10BandFrequenciesHz.length
        ? List<double>.unmodifiable(gains)
        : const <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

    return AudioEffectsProfile(
      enabled: (raw['enabled'] as bool?) ?? false,
      activePresetId: raw['activePresetId'] as String?,
      bandGainsDb: normalizedBands,
      preampDb: (raw['preampDb'] as num?)?.toDouble().clamp(-12.0, 12.0) ?? 0.0,
      balance: (raw['balance'] as num?)?.toDouble().clamp(-1.0, 1.0) ?? 0.0,
      bassBoost: (raw['bassBoost'] as num?)?.toDouble().clamp(0.0, 1.0) ?? 0.0,
      virtualizer:
          (raw['virtualizer'] as num?)?.toDouble().clamp(0.0, 1.0) ?? 0.0,
    );
  }
}

/// Complete persisted audio-effects configuration.
@immutable
class AudioEffectsConfig {
  const AudioEffectsConfig({
    this.globalProfile = const AudioEffectsProfile(),
    this.perDeviceEnabled = false,
    this.profilesByDevice = const <String, AudioEffectsProfile>{},
    this.customPresets = const <EqualizerPreset>[],
    this.visualizerEnabled = false,
  });

  final AudioEffectsProfile globalProfile;
  final bool perDeviceEnabled;
  final Map<String, AudioEffectsProfile> profilesByDevice;
  final List<EqualizerPreset> customPresets;
  final bool visualizerEnabled;

  AudioEffectsProfile profileForDevice(String deviceId) {
    if (!perDeviceEnabled) {
      return globalProfile;
    }
    return profilesByDevice[deviceId] ?? globalProfile;
  }

  List<EqualizerPreset> get allPresets =>
      <EqualizerPreset>[...kBuiltInEqPresets, ...customPresets];

  AudioEffectsConfig copyWith({
    AudioEffectsProfile? globalProfile,
    bool? perDeviceEnabled,
    Map<String, AudioEffectsProfile>? profilesByDevice,
    List<EqualizerPreset>? customPresets,
    bool? visualizerEnabled,
  }) {
    return AudioEffectsConfig(
      globalProfile: globalProfile ?? this.globalProfile,
      perDeviceEnabled: perDeviceEnabled ?? this.perDeviceEnabled,
      profilesByDevice: profilesByDevice ?? this.profilesByDevice,
      customPresets: customPresets ?? this.customPresets,
      visualizerEnabled: visualizerEnabled ?? this.visualizerEnabled,
    );
  }

  String encode() => jsonEncode(<String, Object?>{
        'globalProfile': globalProfile.toJson(),
        'perDeviceEnabled': perDeviceEnabled,
        'profilesByDevice': <String, Object?>{
          for (final entry in profilesByDevice.entries)
            entry.key: entry.value.toJson(),
        },
        'customPresets':
            customPresets.map((p) => p.toJson()).toList(growable: false),
        'visualizerEnabled': visualizerEnabled,
      });

  static AudioEffectsConfig decode(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const AudioEffectsConfig();
    }
    try {
      final map = jsonDecode(raw);
      if (map is! Map<Object?, Object?>) {
        return const AudioEffectsConfig();
      }
      final rawProfiles = map['profilesByDevice'];
      final deviceProfiles = <String, AudioEffectsProfile>{};
      if (rawProfiles is Map<Object?, Object?>) {
        for (final entry in rawProfiles.entries) {
          final key = entry.key;
          if (key is String && key.isNotEmpty) {
            deviceProfiles[key] = AudioEffectsProfile.fromJson(entry.value);
          }
        }
      }
      final rawPresets = map['customPresets'];
      final presets = <EqualizerPreset>[];
      if (rawPresets is List<Object?>) {
        for (final item in rawPresets) {
          final parsed = EqualizerPreset.fromJson(item);
          if (parsed != null) {
            presets.add(parsed);
          }
        }
      }
      return AudioEffectsConfig(
        globalProfile: AudioEffectsProfile.fromJson(map['globalProfile']),
        perDeviceEnabled: (map['perDeviceEnabled'] as bool?) ?? false,
        profilesByDevice: Map<String, AudioEffectsProfile>.unmodifiable(
          deviceProfiles,
        ),
        customPresets: List<EqualizerPreset>.unmodifiable(presets),
        visualizerEnabled: (map['visualizerEnabled'] as bool?) ?? false,
      );
    } on FormatException {
      return const AudioEffectsConfig();
    }
  }
}

/// Platform boundary for native Android audio DSP and real FFT visualization.
abstract interface class AudioEffectsBridge {
  Stream<List<double>> get visualizerBars;

  Future<AudioEffectsCapabilities> attachSession(int sessionId);

  Future<AudioEffectsCapabilities> getCapabilities();

  Future<AudioOutputDevice> refreshOutputDevice();

  Future<AudioEffectsCapabilities> applySettings({
    required bool enabled,
    required double preampDb,
    double balance = 0.0,
    required List<double> bandGainsDb,
    required double bassBoost,
    required double virtualizer,
  });

  Future<bool> checkVisualizerPermission();

  Future<bool> requestVisualizerPermission();

  Future<bool> setVisualizerEnabled(bool enabled);
}
