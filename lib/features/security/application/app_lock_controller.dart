import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/security/data/android_biometric_bridge.dart';
import 'package:vynl/features/security/domain/app_lock_models.dart';

final biometricAuthBridgeProvider = Provider<BiometricAuthBridge>((ref) {
  return const AndroidBiometricBridge();
});

final pinHasherProvider = Provider<PinHasher>((ref) {
  return PinHasher();
});

final appLockControllerProvider =
    NotifierProvider<AppLockController, AppLockState>(AppLockController.new);

/// Manages optional local PIN and biometric app lock state.
class AppLockController extends Notifier<AppLockState> {
  static const int maxAttemptsBeforeCooldown = 5;
  static const int cooldownMs = 30000;

  int? _backgroundedAtMs;

  @override
  AppLockState build() {
    final store = ref.watch(localKeyValueStoreProvider);
    final hash = store.getString(StorageKeys.appLockPinHash);
    final salt = store.getString(StorageKeys.appLockPinSalt);
    final configured = hash != null &&
        hash.isNotEmpty &&
        salt != null &&
        salt.isNotEmpty &&
        (store.getBool(StorageKeys.appLockEnabled) ?? false);
    final useBiometric =
        store.getBool(StorageKeys.appLockUseBiometric) ?? false;
    final timeout = AppLockTimeout.fromSeconds(
      store.getInt(StorageKeys.appLockTimeoutSeconds),
    );
    return AppLockState(
      enabled: configured,
      isLocked: configured,
      useBiometric: useBiometric,
      timeout: timeout,
    );
  }

  Future<void> refreshBiometricAvailability() async {
    final available =
        await ref.read(biometricAuthBridgeProvider).canUseBiometric();
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(biometricAvailable: available);
  }

  Future<void> enableWithPin(String pin) async {
    final trimmed = pin.trim();
    if (trimmed.length < 4 || trimmed.length > 8) {
      throw ArgumentError('PIN must be 4 to 8 digits.');
    }
    final hashed = await ref.read(pinHasherProvider).hashPin(trimmed);
    final store = ref.read(localKeyValueStoreProvider);
    await store.setString(StorageKeys.appLockPinHash, hashed.hashB64);
    await store.setString(StorageKeys.appLockPinSalt, hashed.saltB64);
    await store.setBool(StorageKeys.appLockEnabled, true);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      enabled: true,
      isLocked: false,
      failedAttempts: 0,
      cooldownUntilMs: null,
      errorMessage: null,
    );
  }

  Future<void> disable() async {
    final store = ref.read(localKeyValueStoreProvider);
    await store.setBool(StorageKeys.appLockEnabled, false);
    await store.setBool(StorageKeys.appLockUseBiometric, false);
    await store.remove(StorageKeys.appLockPinHash);
    await store.remove(StorageKeys.appLockPinSalt);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      enabled: false,
      isLocked: false,
      useBiometric: false,
      failedAttempts: 0,
      cooldownUntilMs: null,
      errorMessage: null,
    );
  }

  Future<void> setUseBiometric(bool enabled) async {
    if (enabled && !state.biometricAvailable) {
      return;
    }
    await ref
        .read(localKeyValueStoreProvider)
        .setBool(StorageKeys.appLockUseBiometric, enabled);
    if (ref.mounted) {
      state = state.copyWith(useBiometric: enabled);
    }
  }

  Future<void> setTimeout(AppLockTimeout timeout) async {
    await ref
        .read(localKeyValueStoreProvider)
        .setInt(StorageKeys.appLockTimeoutSeconds, timeout.seconds);
    if (ref.mounted) {
      state = state.copyWith(timeout: timeout);
    }
  }

  void lockNow() {
    if (state.enabled) {
      state = state.copyWith(isLocked: true, errorMessage: null);
    }
  }

  void onAppPaused() {
    if (state.enabled) {
      _backgroundedAtMs = DateTime.now().millisecondsSinceEpoch;
    }
  }

  void onAppResumed() {
    final leftAt = _backgroundedAtMs;
    _backgroundedAtMs = null;
    if (!state.enabled || leftAt == null) {
      return;
    }
    final elapsedMs = DateTime.now().millisecondsSinceEpoch - leftAt;
    if (elapsedMs >= state.timeout.seconds * 1000) {
      state = state.copyWith(isLocked: true, errorMessage: null);
    }
  }

  Future<bool> unlockWithPin(String pin) async {
    if (!state.enabled) {
      return true;
    }
    if (state.isInCooldown) {
      state = state.copyWith(
        errorMessage: 'Too many attempts. Wait 30 seconds and try again.',
      );
      return false;
    }
    final store = ref.read(localKeyValueStoreProvider);
    final hash = store.getString(StorageKeys.appLockPinHash) ?? '';
    final salt = store.getString(StorageKeys.appLockPinSalt) ?? '';
    final ok = await ref.read(pinHasherProvider).verifyPin(
          pin: pin.trim(),
          storedHashB64: hash,
          storedSaltB64: salt,
        );
    if (!ref.mounted) {
      return ok;
    }
    if (ok) {
      state = state.copyWith(
        isLocked: false,
        failedAttempts: 0,
        cooldownUntilMs: null,
        errorMessage: null,
      );
      return true;
    }
    final nextAttempts = state.failedAttempts + 1;
    final cooldown = nextAttempts >= maxAttemptsBeforeCooldown
        ? DateTime.now().millisecondsSinceEpoch + cooldownMs
        : null;
    state = state.copyWith(
      failedAttempts:
          nextAttempts >= maxAttemptsBeforeCooldown ? 0 : nextAttempts,
      cooldownUntilMs: cooldown,
      errorMessage: cooldown != null
          ? 'Too many attempts. Wait 30 seconds and try again.'
          : 'Incorrect PIN. Try again.',
    );
    return false;
  }

  Future<bool> unlockWithBiometric() async {
    if (!state.enabled || !state.useBiometric || !state.biometricAvailable) {
      return false;
    }
    final ok =
        await ref.read(biometricAuthBridgeProvider).authenticateBiometric(
              reason: 'Unlock Vynl',
            );
    if (ok && ref.mounted) {
      state = state.copyWith(
        isLocked: false,
        failedAttempts: 0,
        cooldownUntilMs: null,
        errorMessage: null,
      );
    }
    return ok;
  }
}
