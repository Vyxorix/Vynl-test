import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

/// Grace period after leaving the app before re-locking.
enum AppLockTimeout {
  immediate(0, 'Immediately'),
  thirtySeconds(30, 'After 30 seconds'),
  fiveMinutes(300, 'After 5 minutes');

  const AppLockTimeout(this.seconds, this.label);

  final int seconds;
  final String label;

  static AppLockTimeout fromSeconds(int? raw) {
    return AppLockTimeout.values.firstWhere(
      (value) => value.seconds == raw,
      orElse: () => AppLockTimeout.immediate,
    );
  }
}

/// Platform contract for optional hardware biometric unlock.
abstract interface class BiometricAuthBridge {
  Future<bool> canUseBiometric();

  Future<bool> authenticateBiometric({String reason = 'Unlock Vynl'});
}

/// Immutable state for optional PIN & biometric app lock.
@immutable
class AppLockState {
  const AppLockState({
    this.enabled = false,
    this.isLocked = false,
    this.biometricAvailable = false,
    this.useBiometric = false,
    this.timeout = AppLockTimeout.immediate,
    this.failedAttempts = 0,
    this.cooldownUntilMs,
    this.errorMessage,
  });

  final bool enabled;
  final bool isLocked;
  final bool biometricAvailable;
  final bool useBiometric;
  final AppLockTimeout timeout;
  final int failedAttempts;
  final int? cooldownUntilMs;
  final String? errorMessage;

  static const Object _unset = Object();

  bool get isInCooldown {
    final until = cooldownUntilMs;
    return until != null && DateTime.now().millisecondsSinceEpoch < until;
  }

  AppLockState copyWith({
    bool? enabled,
    bool? isLocked,
    bool? biometricAvailable,
    bool? useBiometric,
    AppLockTimeout? timeout,
    int? failedAttempts,
    Object? cooldownUntilMs = _unset,
    Object? errorMessage = _unset,
  }) {
    return AppLockState(
      enabled: enabled ?? this.enabled,
      isLocked: isLocked ?? this.isLocked,
      biometricAvailable: biometricAvailable ?? this.biometricAvailable,
      useBiometric: useBiometric ?? this.useBiometric,
      timeout: timeout ?? this.timeout,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      cooldownUntilMs: identical(cooldownUntilMs, _unset)
          ? this.cooldownUntilMs
          : cooldownUntilMs as int?,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

/// Salted PBKDF2-HMAC-SHA256 hasher for optional local app lock PINs.
final class PinHasher {
  PinHasher({
    this.iterations = defaultIterations,
    Random? random,
  }) : _random = random ?? Random.secure();

  static const int defaultIterations = 60000;
  static const int _saltBytes = 16;

  final int iterations;
  final Random _random;

  Future<({String hashB64, String saltB64})> hashPin(String pin) async {
    final salt = List<int>.generate(_saltBytes, (_) => _random.nextInt(256));
    final hash = await _derive(pin, salt);
    return (hashB64: base64Encode(hash), saltB64: base64Encode(salt));
  }

  Future<bool> verifyPin({
    required String pin,
    required String storedHashB64,
    required String storedSaltB64,
  }) async {
    final List<int> expected;
    final List<int> salt;
    try {
      expected = base64Decode(storedHashB64);
      salt = base64Decode(storedSaltB64);
    } on FormatException {
      return false;
    }
    final actual = await _derive(pin, salt);
    if (actual.length != expected.length) {
      return false;
    }
    var diff = 0;
    for (var i = 0; i < actual.length; i++) {
      diff |= actual[i] ^ expected[i];
    }
    return diff == 0;
  }

  Future<List<int>> _derive(String pin, List<int> salt) async {
    final kdf = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    final key = await kdf.deriveKeyFromPassword(password: pin, nonce: salt);
    return key.extractBytes();
  }
}
