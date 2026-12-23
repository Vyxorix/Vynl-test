import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/features/settings/data/theme_preferences_repository.dart';
import 'package:vynl/features/settings/domain/theme_preferences.dart';

final themePreferencesRepositoryProvider = Provider<ThemePreferencesRepository>(
  (ref) {
    final store = ref.watch(localKeyValueStoreProvider);
    return ThemePreferencesRepository(store);
  },
);

final themeControllerProvider =
    NotifierProvider<ThemeController, ThemePreferences>(ThemeController.new);

/// Manages active appearance preferences and persists changes locally.
class ThemeController extends Notifier<ThemePreferences> {
  @override
  ThemePreferences build() {
    return ref.watch(themePreferencesRepositoryProvider).load();
  }

  Future<void> setPreference(VynlThemePreference preference) async {
    if (state.preference == preference) {
      return;
    }
    final next = state.copyWith(preference: preference);
    state = next;
    await ref.read(themePreferencesRepositoryProvider).save(next);
  }

  Future<void> setUseAmoledForSystemDark(bool enabled) async {
    if (state.useAmoledForSystemDark == enabled) {
      return;
    }
    final next = state.copyWith(useAmoledForSystemDark: enabled);
    state = next;
    await ref.read(themePreferencesRepositoryProvider).save(next);
  }

  void updatePreferenceSync(VynlThemePreference preference) {
    unawaited(setPreference(preference));
  }
}
