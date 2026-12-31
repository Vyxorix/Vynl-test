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
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/presentation/full_player_screen.dart';
import 'package:vynl/features/playback/presentation/mini_player.dart';

import '../../helpers/fake_audio_engine.dart';

const TrackSummary _testTrack1 = TrackSummary(
  id: 'track-widget-1',
  title: 'Analog Precision',
  artist: 'Vynl Ensemble',
  album: 'Test Pressing',
  duration: Duration(minutes: 3, seconds: 45),
  contentUri: 'content://media/external/audio/media/1',
);

const TrackSummary _testTrack2 = TrackSummary(
  id: 'track-widget-2',
  title: 'Side B',
  artist: 'Vynl Ensemble',
  album: 'Test Pressing',
  duration: Duration(minutes: 2, seconds: 50),
  contentUri: 'content://media/external/audio/media/2',
);

final class _IdleStubScanner implements LocalAudioScanner {
  @override
  Future<MediaPermissionStatus> checkPermission() async {
    return MediaPermissionStatus.denied;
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
    return MediaPermissionStatus.denied;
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

  testWidgets('hides mini-player on initial launch when idle', (tester) async {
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
          localAudioScannerProvider.overrideWithValue(_IdleStubScanner()),
          audioEngineProvider.overrideWithValue(engine),
        ],
        child: const VynlApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MiniPlayerBar), findsOneWidget);
    expect(tester.getSize(find.byType(MiniPlayerBar)), Size.zero);
    expect(find.byTooltip('Clear current track'), findsNothing);
  });

  testWidgets(
    'supports live playback states, skip, speed, and errors in full player',
    (tester) async {
      final store = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final db = await LibraryDatabase.openInMemory();
      final engine = FakeAudioEngine();
      addTearDown(engine.dispose);
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_IdleStubScanner()),
          audioEngineProvider.overrideWithValue(engine),
        ],
      );
      addTearDown(container.dispose);

      await container.read(playbackControllerProvider.notifier).playQueue(
        const <TrackSummary>[_testTrack1, _testTrack2],
        initialIndex: 0,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const VynlApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      final miniPlayer = find.byType(MiniPlayerBar);
      expect(
        find.descendant(
          of: miniPlayer,
          matching: find.text(_testTrack1.title),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: miniPlayer,
          matching: find.byTooltip('Pause playback'),
        ),
        findsOneWidget,
      );

      // Pause via mini-player control.
      await tester.tap(
        find.descendant(
          of: miniPlayer,
          matching: find.byTooltip('Pause playback'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.descendant(
          of: miniPlayer,
          matching: find.byTooltip('Resume playback'),
        ),
        findsOneWidget,
      );

      // Open Full Player and skip to Next track.
      await tester.tap(miniPlayer);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(FullPlayerScreen), findsOneWidget);

      await tester.tap(find.byTooltip('Next track'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text(_testTrack2.title), findsOneWidget);

      // Change playback speed via bottom sheet.
      await tester.tap(find.text('1×'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('1.5×'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('1.5×'), findsOneWidget);

      // Open Queue sheet and verify both queued items appear.
      await tester.tap(find.text('Queue'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('2 songs'), findsOneWidget);
      await tester.tap(find.byTooltip('Close queue'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Surface playback error cleanly without crashing.
      engine.emitError('File missing on disk.');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('File missing on disk.'), findsOneWidget);

      // Clear button inside Full Player hides mini-player back to idle.
      await tester.tap(find.byTooltip('Clear current track'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(FullPlayerScreen), findsNothing);
      expect(tester.getSize(find.byType(MiniPlayerBar)), Size.zero);
    },
  );
}
