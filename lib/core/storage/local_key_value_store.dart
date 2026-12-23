import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistence contract for lightweight local-only application key-value data.
abstract interface class LocalKeyValueStore {
  String? getString(String key);

  Future<void> setString(String key, String value);

  bool? getBool(String key);

  Future<void> setBool(String key, bool value);

  int? getInt(String key);

  Future<void> setInt(String key, int value);

  Future<void> remove(String key);
}

/// Riverpod provider supplying the active [LocalKeyValueStore].
final localKeyValueStoreProvider = Provider<LocalKeyValueStore>((ref) {
  throw UnimplementedError(
    'localKeyValueStoreProvider must be overridden at app startup.',
  );
});

/// [LocalKeyValueStore] backed by [SharedPreferencesWithCache].
final class SharedPreferencesKeyValueStore implements LocalKeyValueStore {
  SharedPreferencesKeyValueStore(this._preferences);

  final SharedPreferencesWithCache _preferences;

  static Future<SharedPreferencesKeyValueStore> create({
    required Set<String> allowList,
  }) async {
    final prefs = await SharedPreferencesWithCache.create(
      cacheOptions: SharedPreferencesWithCacheOptions(allowList: allowList),
    );
    return SharedPreferencesKeyValueStore(prefs);
  }

  @override
  String? getString(String key) => _preferences.getString(key);

  @override
  Future<void> setString(String key, String value) {
    return _preferences.setString(key, value);
  }

  @override
  bool? getBool(String key) => _preferences.getBool(key);

  @override
  Future<void> setBool(String key, bool value) {
    return _preferences.setBool(key, value);
  }

  @override
  int? getInt(String key) => _preferences.getInt(key);

  @override
  Future<void> setInt(String key, int value) {
    return _preferences.setInt(key, value);
  }

  @override
  Future<void> remove(String key) => _preferences.remove(key);
}
