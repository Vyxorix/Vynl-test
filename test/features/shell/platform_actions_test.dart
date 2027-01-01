import 'dart:async';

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
import 'package:vynl/features/settings/presentation/settings_screen.dart';
import 'package:vynl/features/shell/data/android_platform_actions_bridge.dart';
import 'package:vynl/features/shell/domain/platform_action.dart';

import '../../helpers/fake_audio_engine.dart';

final class _FakePlatformActionsBridge implements PlatformActionsBridge {
  _FakePlatformActionsBridge({this.initialUri});

  String? initialUri;
  final StreamController<String> controller =
      StreamController<String>.broadcast();

  @override
  Future<String?> consumeInitialUri() async {
    final uri = initialUri;
    initialUri = null;
    return uri;
  }

  @override
  Stream<String> get uriStream => controller.stream;

  @override
  Future<void> updateNowPlayingWidget({
    String? title,
    String? artist,
    String? artworkPath,
    required bool isPlaying,
  }) async {}

  Future<void> dispose() => controller.close();
}

final class _EmptyScanner implements LocalAudioScanner {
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

  test('VynlPlatformRoute.parse handles valid vynl:// URIs and rejects others',
      () {
    expect(VynlPlatformRoute.parse('vynl://home'), VynlPlatformRoute.home);
    expect(VynlPlatformRoute.parse('vynl://search'), VynlPlatformRoute.search);
    expect(
      VynlPlatformRoute.parse('vynl://library'),
      VynlPlatformRoute.library,
    );
    expect(
      VynlPlatformRoute.parse('vynl://player'),
      VynlPlatformRoute.player,
    );
    expect(
      VynlPlatformRoute.parse('vynl://now-playing'),
      VynlPlatformRoute.player,
    );
    expect(
      VynlPlatformRoute.parse('vynl://settings'),
      VynlPlatformRoute.settings,
    );
    expect(VynlPlatformRoute.parse('vynl://stats'), VynlPlatformRoute.stats);
    expect(VynlPlatformRoute.parse('vynl://eq'), VynlPlatformRoute.equalizer);
    expect(VynlPlatformRoute.parse('vynl://backup'), VynlPlatformRoute.backup);
    expect(
      VynlPlatformRoute.parse('vynl://offline'),
      VynlPlatformRoute.downloads,
    );
    expect(
      VynlPlatformRoute.parse('vynl://sources'),
      VynlPlatformRoute.sources,
    );
    expect(VynlPlatformRoute.parse('https://example.com/search'), isNull);
    expect(VynlPlatformRoute.parse('vynl://unknown'), isNull);
    expect(VynlPlatformRoute.parse(''), isNull);
    expect(VynlPlatformRoute.parse(null), isNull);
  });

  testWidgets('VynlShell handles cold-start and warm deep links on tablet size',
      (tester) async {
    tester.view.physicalSize = const Size(960, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db = await LibraryDatabase.openInMemory();
    final engine = FakeAudioEngine();
    final bridge = _FakePlatformActionsBridge(initialUri: 'vynl://search');
    addTearDown(engine.dispose);
    addTearDown(db.close);
    addTearDown(bridge.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_EmptyScanner()),
          audioEngineProvider.overrideWithValue(engine),
          platformActionsBridgeProvider.overrideWithValue(bridge),
        ],
        child: const VynlApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Search your music'), findsOneWidget);

    bridge.controller.add('vynl://library');
    await tester.pumpAndSettle();
    expect(find.text('No music files indexed'), findsOneWidget);

    bridge.controller.add('vynl://settings');
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
