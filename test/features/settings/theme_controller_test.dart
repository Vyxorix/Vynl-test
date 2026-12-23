import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/features/settings/application/theme_controller.dart';
import 'package:vynl/features/settings/domain/theme_preferences.dart';

void main() {
  group('ThemePreferences', () {
    test('resolves variants for system, light, dark, and amoled modes', () {
      const systemSlate = ThemePreferences(
        preference: VynlThemePreference.system,
        useAmoledForSystemDark: false,
      );
      expect(
        systemSlate.resolveVariant(Brightness.light),
        VynlThemeVariant.light,
      );
      expect(
        systemSlate.resolveVariant(Brightness.dark),
        VynlThemeVariant.dark,
      );

      const systemAmoled = ThemePreferences(
        preference: VynlThemePreference.system,
        useAmoledForSystemDark: true,
      );
      expect(
        systemAmoled.resolveVariant(Brightness.light),
        VynlThemeVariant.light,
      );
      expect(
        systemAmoled.resolveVariant(Brightness.dark),
        VynlThemeVariant.amoled,
      );

      expect(
        const ThemePreferences(
          preference: VynlThemePreference.light,
        ).resolveVariant(Brightness.dark),
        VynlThemeVariant.light,
      );
      expect(
        const ThemePreferences(
          preference: VynlThemePreference.dark,
        ).resolveVariant(Brightness.light),
        VynlThemeVariant.dark,
      );
      expect(
        const ThemePreferences(
          preference: VynlThemePreference.amoled,
        ).resolveVariant(Brightness.light),
        VynlThemeVariant.amoled,
      );
    });
  });

  group('ThemeController persistence', () {
    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
    });

    test('persists theme selection and AMOLED system-dark toggle', () async {
      final store1 = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final container1 = ProviderContainer(
        overrides: [localKeyValueStoreProvider.overrideWithValue(store1)],
      );
      addTearDown(container1.dispose);

      expect(
        container1.read(themeControllerProvider),
        const ThemePreferences(),
      );

      await container1
          .read(themeControllerProvider.notifier)
          .setPreference(VynlThemePreference.amoled);
      await container1
          .read(themeControllerProvider.notifier)
          .setUseAmoledForSystemDark(true);

      // Simulate cold app restart reading from persistent storage.
      final store2 = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final container2 = ProviderContainer(
        overrides: [localKeyValueStoreProvider.overrideWithValue(store2)],
      );
      addTearDown(container2.dispose);

      expect(
        container2.read(themeControllerProvider),
        const ThemePreferences(
          preference: VynlThemePreference.amoled,
          useAmoledForSystemDark: true,
        ),
      );
    });
  });
}
