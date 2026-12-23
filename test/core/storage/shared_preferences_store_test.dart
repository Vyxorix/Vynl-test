import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('SharedPreferencesKeyValueStore persists and removes typed values',
      () async {
    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );

    expect(store.getString(StorageKeys.themePreference), isNull);
    expect(store.getBool(StorageKeys.amoledForSystemDark), isNull);

    await store.setString(StorageKeys.themePreference, 'amoled');
    await store.setBool(StorageKeys.amoledForSystemDark, true);

    expect(store.getString(StorageKeys.themePreference), 'amoled');
    expect(store.getBool(StorageKeys.amoledForSystemDark), isTrue);

    await store.remove(StorageKeys.themePreference);
    expect(store.getString(StorageKeys.themePreference), isNull);
  });
}
