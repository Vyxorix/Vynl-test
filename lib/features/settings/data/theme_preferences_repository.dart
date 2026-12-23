import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/settings/domain/theme_preferences.dart';

/// Persists and restores Vynl appearance preferences locally.
final class ThemePreferencesRepository {
  const ThemePreferencesRepository(this._store);

  final LocalKeyValueStore _store;

  ThemePreferences load() {
    final rawPref = _store.getString(StorageKeys.themePreference);
    final preference = VynlThemePreference.values.firstWhere(
      (value) => value.name == rawPref,
      orElse: () => VynlThemePreference.system,
    );
    final useAmoledForSystemDark =
        _store.getBool(StorageKeys.amoledForSystemDark) ?? false;

    return ThemePreferences(
      preference: preference,
      useAmoledForSystemDark: useAmoledForSystemDark,
    );
  }

  Future<void> save(ThemePreferences preferences) async {
    await _store.setString(
      StorageKeys.themePreference,
      preferences.preference.name,
    );
    await _store.setBool(
      StorageKeys.amoledForSystemDark,
      preferences.useAmoledForSystemDark,
    );
  }
}
