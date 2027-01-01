import 'package:flutter/services.dart';
import 'package:vynl/features/effects/domain/audio_effects_models.dart';

/// [AudioEffectsBridge] backed by native Android audiofx via `AudioEffectsBridge.kt`.
final class AndroidAudioEffectsBridge implements AudioEffectsBridge {
  const AndroidAudioEffectsBridge([
    this._channel = const MethodChannel('com.vyxorix.vynl/audio_effects'),
    this._eventChannel =
        const EventChannel('com.vyxorix.vynl/audio_visualizer'),
  ]);

  final MethodChannel _channel;
  final EventChannel _eventChannel;

  @override
  Stream<List<double>> get visualizerBars {
    return _eventChannel.receiveBroadcastStream().map((event) {
      if (event is List<Object?>) {
        return event
            .whereType<num>()
            .map((v) => v.toDouble().clamp(0.0, 1.0))
            .toList(growable: false);
      }
      return const <double>[];
    }).handleError((Object _) {});
  }

  @override
  Future<AudioEffectsCapabilities> attachSession(int sessionId) async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'attachSession',
        <String, Object?>{'sessionId': sessionId},
      );
      return AudioEffectsCapabilities.fromMap(raw);
    } on MissingPluginException {
      return const AudioEffectsCapabilities();
    } on PlatformException {
      return const AudioEffectsCapabilities();
    }
  }

  @override
  Future<AudioEffectsCapabilities> getCapabilities() async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'getCapabilities',
      );
      return AudioEffectsCapabilities.fromMap(raw);
    } on MissingPluginException {
      return const AudioEffectsCapabilities();
    } on PlatformException {
      return const AudioEffectsCapabilities();
    }
  }

  @override
  Future<AudioOutputDevice> refreshOutputDevice() async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'refreshOutputDevice',
      );
      return AudioOutputDevice.fromMap(raw);
    } on MissingPluginException {
      return AudioOutputDevice.speaker;
    } on PlatformException {
      return AudioOutputDevice.speaker;
    }
  }

  @override
  Future<AudioEffectsCapabilities> applySettings({
    required bool enabled,
    required double preampDb,
    double balance = 0.0,
    required List<double> bandGainsDb,
    required double bassBoost,
    required double virtualizer,
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'applySettings',
        <String, Object?>{
          'enabled': enabled,
          'preampDb': preampDb,
          'balance': balance,
          'bandGainsDb': bandGainsDb,
          'bassBoost': bassBoost,
          'virtualizer': virtualizer,
        },
      );
      return AudioEffectsCapabilities.fromMap(raw);
    } on MissingPluginException {
      return const AudioEffectsCapabilities();
    } on PlatformException {
      return const AudioEffectsCapabilities();
    }
  }

  @override
  Future<bool> checkVisualizerPermission() async {
    try {
      return (await _channel.invokeMethod<bool>('checkVisualizerPermission')) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> requestVisualizerPermission() async {
    try {
      return (await _channel
              .invokeMethod<bool>('requestVisualizerPermission')) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> setVisualizerEnabled(bool enabled) async {
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'setVisualizerEnabled',
        <String, Object?>{'enabled': enabled},
      );
      return (raw?['active'] as bool?) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
