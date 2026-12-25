import 'package:flutter/services.dart';
import 'package:vynl/features/security/domain/app_lock_models.dart';

/// MethodChannel bridge to Android's built-in `BiometricPrompt` (API 28+).
final class AndroidBiometricBridge implements BiometricAuthBridge {
  const AndroidBiometricBridge({
    MethodChannel channel =
        const MethodChannel('com.vyxorix.vynl/app_security'),
  }) : _channel = channel;

  final MethodChannel _channel;

  @override
  Future<bool> canUseBiometric() async {
    try {
      return await _channel.invokeMethod<bool>('canUseBiometric') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> authenticateBiometric({String reason = 'Unlock Vynl'}) async {
    try {
      return await _channel.invokeMethod<bool>(
            'authenticateBiometric',
            <String, Object?>{'reason': reason},
          ) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
