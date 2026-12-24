import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/app/vynl_app.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/settings/presentation/settings_screen.dart';

import '../../helpers/fake_audio_engine.dart';

final class _EmptyStubScanner implements LocalAudioScanner {
  @override
  Future<MediaPermissionStatus> checkPermission() async {
    return MediaPermissionStatus.granted;
  }

  @override
  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<RawAudioInventoryItem> items,
  ) async {
    return const <ExtractedAudioMetadata>[];
  }

  @override
  Future<bool> openAppSettings() async => false;

  @override
  Future<String?> pickPlaylistArtwork() async => null;

  @override
  Future<void> requestNotificationPermission() async {}

  @override
  Future<MediaPermissionStatus> requestPermission() async {
    return MediaPermissionStatus.granted;
  }

  @override
  Future<List<RawAudioInventoryItem>> scanInventory({
    int minDurationMs = 5000,
  }) async {
    return const <RawAudioInventoryItem>[];
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets(
    'renders exactly 3 tabs (Home, Search, Library) with no Discover UI',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final db = await LibraryDatabase.openInMemory();
      final engine = FakeAudioEngine();
      addTearDown(engine.dispose);
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localKeyValueStoreProvider.overrideWithValue(store),
            libraryDatabaseProvider.overrideWithValue(db),
            localAudioScannerProvider.overrideWithValue(_EmptyStubScanner()),
            audioEngineProvider.overrideWithValue(engine),
          ],
          child: const VynlApp(),
        ),
      );
      await tester.pumpAndSettle();

      final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.destinations.length, 3);
      expect(navBar.height, 56);
      expect(find.text('Home'), findsWidgets);
      expect(find.text('Search'), findsOneWidget);
      expect(find.text('Library'), findsOneWidget);
      expect(find.textContaining('Discover'), findsNothing);
      expect(find.text('Your library is empty'), findsOneWidget);
    },
  );

  testWidgets('supports Search empty/query states and Library sections', (
    tester,
  ) async {
    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db = await LibraryDatabase.openInMemory();
    final engine = FakeAudioEngine();
    addTearDown(engine.dispose);
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_EmptyStubScanner()),
          audioEngineProvider.overrideWithValue(engine),
        ],
        child: const VynlApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Navigate to Search tab.
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Search your music'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Vinyl Press');
    await tester.pumpAndSettle();
    expect(find.text('No matches for "Vinyl Press"'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search query'));
    await tester.pumpAndSettle();
    expect(find.text('Search your music'), findsOneWidget);

    // Navigate to Library tab and switch category pills.
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.text('No music files indexed'), findsOneWidget);

    await tester.tap(find.text('Albums'));
    await tester.pumpAndSettle();
    expect(find.text('No albums indexed'), findsOneWidget);
  });

  testWidgets('Android back navigates tab history back to Home before exit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db = await LibraryDatabase.openInMemory();
    final engine = FakeAudioEngine();
    addTearDown(engine.dispose);
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_EmptyStubScanner()),
          audioEngineProvider.overrideWithValue(engine),
        ],
        child: const VynlApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    final appObserver =
        tester.state(find.byType(WidgetsApp)) as WidgetsBindingObserver;

    // Back from Search -> Library.
    await appObserver.didPopRoute();
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );

    // Back from Library -> Home.
    await appObserver.didPopRoute();
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
  });

  testWidgets('Profile summary opens Settings and persists AMOLED theme', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db = await LibraryDatabase.openInMemory();
    final engine = FakeAudioEngine();
    addTearDown(engine.dispose);
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_EmptyStubScanner()),
          audioEngineProvider.overrideWithValue(engine),
        ],
        child: const VynlApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Profile & Settings').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Local Listener'), findsOneWidget);

    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    await tester.tap(find.text('AMOLED'));
    await tester.pumpAndSettle();

    final scaffoldContext = tester.element(find.byType(SettingsScreen));
    expect(
      Theme.of(scaffoldContext).scaffoldBackgroundColor,
      VynlColors.amoled.canvas,
    );
    expect(store.getString(StorageKeys.themePreference), 'amoled');
  });

  testWidgets(
    'uses NavigationRail on wide screens and avoids overflow at 1.5x scale',
    (tester) async {
      final store = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final db = await LibraryDatabase.openInMemory();
      final engine = FakeAudioEngine();
      addTearDown(engine.dispose);
      addTearDown(db.close);

      tester.view.physicalSize = const Size(900, 700);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localKeyValueStoreProvider.overrideWithValue(store),
            libraryDatabaseProvider.overrideWithValue(db),
            localAudioScannerProvider.overrideWithValue(_EmptyStubScanner()),
            audioEngineProvider.overrideWithValue(engine),
          ],
          child: const VynlApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
