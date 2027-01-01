import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/app/vynl_app.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/library_screen.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/presentation/mini_player.dart';
import 'package:vynl/features/settings/presentation/settings_screen.dart';

import '../../helpers/fake_audio_engine.dart';

final class _InteractiveStubScanner implements LocalAudioScanner {
  _InteractiveStubScanner({
    this.permission = MediaPermissionStatus.denied,
    this.grantOnRequest = MediaPermissionStatus.granted,
  });

  MediaPermissionStatus permission;
  MediaPermissionStatus grantOnRequest;
  bool openedAppSettings = false;
  List<RawAudioInventoryItem> inventory = <RawAudioInventoryItem>[];

  @override
  Future<MediaPermissionStatus> checkPermission() async => permission;

  @override
  Future<MediaPermissionStatus> requestPermission() async {
    permission = grantOnRequest;
    return permission;
  }

  @override
  Future<void> requestNotificationPermission() async {}

  @override
  Future<bool> openAppSettings() async {
    openedAppSettings = true;
    return true;
  }

  @override
  Future<String?> pickPlaylistArtwork() async => null;

  @override
  Future<List<RawAudioInventoryItem>> scanInventory({
    int minDurationMs = 5000,
  }) async {
    return inventory;
  }

  @override
  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<RawAudioInventoryItem> items,
  ) async {
    return items
        .map(
          (item) => ExtractedAudioMetadata(
            filePath: item.filePath,
            title: item.title,
            artist: item.artist,
            album: item.album,
            durationMs: item.durationMs,
            trackNumber: item.trackNumber,
            genre: item.genre,
          ),
        )
        .toList(growable: false);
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
    'handles permission request, library browsing, player loading, and search',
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

      final scanner = _InteractiveStubScanner(
        permission: MediaPermissionStatus.denied,
        grantOnRequest: MediaPermissionStatus.granted,
      )..inventory = const <RawAudioInventoryItem>[
          RawAudioInventoryItem(
            mediaStoreId: 1,
            contentUri: 'content://media/external/audio/media/1',
            filePath: '/storage/Music/SideA/horizon.flac',
            folderPath: '/storage/Music/SideA',
            title: 'Horizon Drift',
            artist: 'Analog Trio',
            album: 'Paper Pressing',
            durationMs: 205000,
            trackNumber: 1,
            genre: 'Ambient',
            dateAddedMs: 5000,
            dateModifiedMs: 5000,
            fileSizeBytes: 9000,
          ),
          RawAudioInventoryItem(
            mediaStoreId: 2,
            contentUri: 'content://media/external/audio/media/2',
            filePath: '/storage/Recordings/memo.m4a',
            folderPath: '/storage/Recordings',
            title: 'Studio Memo',
            artist: 'Voice',
            album: 'Notes',
            durationMs: 65000,
            trackNumber: 1,
            genre: 'Speech',
            dateAddedMs: 4000,
            dateModifiedMs: 4000,
            fileSizeBytes: 2000,
          ),
        ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localKeyValueStoreProvider.overrideWithValue(store),
            libraryDatabaseProvider.overrideWithValue(db),
            localAudioScannerProvider.overrideWithValue(scanner),
            audioEngineProvider.overrideWithValue(engine),
          ],
          child: const VynlApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Open Library when permission is denied.
      await tester.tap(find.text('Library'));
      await tester.pumpAndSettle();
      expect(find.text('Allow local audio access'), findsOneWidget);

      // Grant permission -> scans and displays tracks.
      await tester.tap(find.text('Grant Audio Access'));
      await tester.pumpAndSettle();
      expect(find.text('Horizon Drift'), findsOneWidget);
      expect(find.text('Studio Memo'), findsOneWidget);

      Future<void> pumpPlayingFrames() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
      }

      // Tap track to load and start real playback in mini-player.
      await tester.tap(find.text('Horizon Drift'));
      await pumpPlayingFrames();
      expect(
        find.descendant(
          of: find.byType(MiniPlayerBar),
          matching: find.text('Horizon Drift'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(MiniPlayerBar),
          matching: find.byTooltip('Pause playback'),
        ),
        findsOneWidget,
      );

      // Browse Albums -> open AlbumDetailScreen.
      await tester.tap(find.text('Albums'));
      await pumpPlayingFrames();
      expect(find.text('Paper Pressing'), findsOneWidget);

      // Browse Artists.
      await tester.tap(find.text('Artists'));
      await pumpPlayingFrames();
      expect(
        find.descendant(
          of: find.byType(LibraryScreen),
          matching: find.text('Analog Trio'),
        ),
        findsOneWidget,
      );
      expect(find.text('1 album · 1 track'), findsNWidgets(2));

      // Exclude /storage/Recordings via ExcludedFoldersScreen from Settings.
      await tester.tap(find.byTooltip('Profile & Settings').hitTestable());
      await pumpPlayingFrames();
      await tester.tap(find.text('Open Settings'));
      await pumpPlayingFrames();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Privacy & Scope'), findsNothing);
      expect(find.text('Package ID'), findsNothing);
      expect(find.text('Stage'), findsNothing);
      expect(find.textContaining('Phase '), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Excluded folders'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Excluded folders'));
      await pumpPlayingFrames();
      await tester.tap(find.text('Excluded folders'));
      await pumpPlayingFrames();
      expect(find.text('Recordings'), findsOneWidget);
      await tester.tap(find.text('Select all'));
      await pumpPlayingFrames();
      expect(find.text('Deselect all'), findsOneWidget);
      await tester.tap(find.text('Deselect all'));
      await pumpPlayingFrames();
      await tester.tap(find.widgetWithText(SwitchListTile, 'Recordings'));
      await pumpPlayingFrames();

      // Return to Search and verify Studio Memo is excluded while Horizon Drift matches.
      await tester.pageBack();
      await pumpPlayingFrames();
      await tester.pageBack();
      await pumpPlayingFrames();

      await tester.tap(find.text('Search'));
      await pumpPlayingFrames();
      await tester.enterText(find.byType(TextField), 'Horizon');
      await pumpPlayingFrames();
      expect(find.text('Horizon Drift'), findsWidgets);

      await tester.enterText(find.byType(TextField), 'Studio Memo');
      await pumpPlayingFrames();
      expect(find.text('No matches for "Studio Memo"'), findsOneWidget);
    },
  );

  testWidgets('offers Open App Settings when permission is permanently denied',
      (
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

    final scanner = _InteractiveStubScanner(
      permission: MediaPermissionStatus.permanentlyDenied,
      grantOnRequest: MediaPermissionStatus.permanentlyDenied,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(scanner),
          audioEngineProvider.overrideWithValue(engine),
        ],
        child: const VynlApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.text('Audio permission disabled in settings'), findsOneWidget);

    await tester.tap(find.text('Open App Settings'));
    await tester.pumpAndSettle();
    expect(scanner.openedAppSettings, isTrue);
  });
}
