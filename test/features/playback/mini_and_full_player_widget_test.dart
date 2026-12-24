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

const TrackSummary _testTrack = TrackSummary(
  id: 'track-widget-1',
  title: 'Analog Precision',
  artist: 'Vynl Ensemble',
  album: 'Test Pressing',
  duration: Duration(minutes: 3, seconds: 45),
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
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_IdleStubScanner()),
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
    'distinguishes playing, paused, and completed states in mini & full player',
    (tester) async {
      final store = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final db = await LibraryDatabase.openInMemory();
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_IdleStubScanner()),
        ],
      );
      addTearDown(container.dispose);

      container
          .read(playbackControllerProvider.notifier)
          .loadTrack(_testTrack, autoPlay: false);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const VynlApp(),
        ),
      );
      await tester.pumpAndSettle();

      final miniPlayer = find.byType(MiniPlayerBar);

      // Paused state on mini-player.
      expect(
        find.descendant(of: miniPlayer, matching: find.text(_testTrack.title)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: miniPlayer,
          matching: find.textContaining('Paused'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: miniPlayer,
          matching: find.byTooltip('Resume playback'),
        ),
        findsOneWidget,
      );

      // Transition to playing.
      container.read(playbackControllerProvider.notifier).togglePlayPause();
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: miniPlayer,
          matching: find.textContaining('Playing'),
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

      // Transition to completed.
      container.read(playbackControllerProvider.notifier).markCompleted();
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: miniPlayer,
          matching: find.textContaining('Completed'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: miniPlayer,
          matching: find.byTooltip('Replay track'),
        ),
        findsOneWidget,
      );

      // Open Full Player from mini-player.
      await tester.tap(miniPlayer);
      await tester.pumpAndSettle();

      expect(find.byType(FullPlayerScreen), findsOneWidget);
      expect(find.text('Completed'), findsWidgets);
      expect(find.text('3:45'), findsWidgets);

      // Android back collapses Full Player back to shell.
      final appObserver =
          tester.state(find.byType(WidgetsApp)) as WidgetsBindingObserver;
      await appObserver.didPopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(FullPlayerScreen), findsNothing);

      // Clear button hides mini-player back to idle.
      await tester.tap(find.byTooltip('Clear current track'));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(MiniPlayerBar)), Size.zero);
    },
  );
}
