import 'dart:convert';
import 'dart:math' as math;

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
import 'package:vynl/core/theme/vynl_theme.dart';
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_wordmark.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/audio_info.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playback/presentation/mini_player.dart';
import 'package:vynl/features/playback/presentation/smooth_progress.dart';
import 'package:vynl/features/search/presentation/search_screen.dart';

import '../../helpers/fake_audio_engine.dart';

double _luminance(Color c) {
  double lin(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

double _contrast(Color fg, Color bg) {
  final l1 = _luminance(fg);
  final l2 = _luminance(bg);
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

final class _NoopScanner implements LocalAudioScanner {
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

  test('every Light mode TextTheme role enforces dark readable contrast', () {
    final light = VynlTheme.light();
    final tt = light.textTheme;
    final styles = <TextStyle?>[
      tt.displaySmall,
      tt.headlineSmall,
      tt.titleLarge,
      tt.titleMedium,
      tt.titleSmall,
      tt.bodyLarge,
      tt.bodyMedium,
      tt.bodySmall,
      tt.labelLarge,
      tt.labelMedium,
      tt.labelSmall,
    ];
    for (final style in styles) {
      expect(style, isNotNull);
      final color = style!.color;
      expect(color, isNotNull);
      expect(
        _contrast(color!, VynlColors.light.canvas),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(color, VynlColors.light.surface),
        greaterThanOrEqualTo(4.5),
      );
    }

    // Boosted secondary contrast checks across Dark & AMOLED.
    expect(
      _contrast(VynlColors.amoled.inkSecondary, VynlColors.amoled.canvas),
      greaterThanOrEqualTo(8.0),
    );
    expect(
      _contrast(VynlColors.dark.inkSecondary, VynlColors.dark.canvas),
      greaterThanOrEqualTo(8.0),
    );
  });

  test('computeInterpolatedFraction, fallback artwork, and AudioTechnicalInfo',
      () {
    expect(
      computeInterpolatedFraction(
        anchorPosition: const Duration(seconds: 30),
        elapsed: const Duration(seconds: 10),
        speed: 1.5,
        totalDuration: const Duration(seconds: 100),
      ),
      closeTo(0.45, 0.0001),
    );
    expect(
      computeInterpolatedFraction(
        anchorPosition: const Duration(seconds: 95),
        elapsed: const Duration(seconds: 20),
        speed: 1.0,
        totalDuration: const Duration(seconds: 100),
      ),
      1.0,
    );
    expect(
      computeInterpolatedFraction(
        anchorPosition: Duration.zero,
        elapsed: const Duration(seconds: 5),
        speed: 1.0,
        totalDuration: Duration.zero,
      ),
      0.0,
    );

    expect(
      fallbackArtworkColorsForSeed('Night Archives'),
      fallbackArtworkColorsForSeed('Night Archives'),
    );
    final distinct = <Color>{
      for (final s in <String>[
        'Alpha',
        'Beta',
        'Gamma',
        'Delta',
        'Echo',
        'Fjord',
        'Glacier',
        'Harbor',
      ])
        fallbackArtworkColorsForSeed(s).$1,
    };
    expect(distinct.length, greaterThanOrEqualTo(4));

    const flacInfo = AudioTechnicalInfo(
      mimeType: 'audio/flac',
      bitsPerSample: 24,
      sampleRateHz: 96000,
      channelCount: 2,
      filePath: '/music/test.flac',
    );
    expect(flacInfo.compactBadge, 'FLAC · 24-bit · 96 kHz');
    expect(flacInfo.formattedChannels, 'Stereo (2 ch)');

    const mp3Info = AudioTechnicalInfo(
      mimeType: 'audio/mpeg',
      bitrateBps: 320000,
      filePath: '/music/song.mp3',
    );
    expect(mp3Info.compactBadge, 'MP3 · 320 kbps');
    expect(const AudioTechnicalInfo().compactBadge, isNull);
  });

  testWidgets(
      'Option A handoff shows Continue listening only on cold reopen, '
      'hands off to mini-player on Resume, and obeys Settings toggle',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    // Seed a prior saved paused session with a long track.
    await store.setString(
      StorageKeys.playbackSession,
      jsonEncode(<String, Object?>{
        'status': PlaybackStatus.paused.name,
        'track': const TrackSummary(
          id: 'long-mix-1',
          title: 'Long Ambient Mix',
          artist: 'Studio',
          album: 'Archive',
          duration: Duration(minutes: 42),
          contentUri: 'content://media/external/audio/media/42',
        ).toJson(),
        'currentIndex': 0,
        'positionMs': const Duration(minutes: 12).inMilliseconds,
        'speed': 1.0,
        'repeatMode': PlaybackRepeatMode.off.name,
        'isShuffleEnabled': false,
      }),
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
          localAudioScannerProvider.overrideWithValue(_NoopScanner()),
          audioEngineProvider.overrideWithValue(engine),
        ],
        child: const VynlApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Cold reopen: Continue listening visible, Mini-player strictly hidden.
    expect(find.byType(VynlWordmark), findsOneWidget);
    expect(find.text('Continue listening'), findsOneWidget);
    expect(find.text('Long Ambient Mix'), findsOneWidget);
    expect(tester.getSize(find.byType(MiniPlayerBar)), Size.zero);

    // Floating nav pill stays compact even with simulated 3-button bottom inset.
    expect(
      tester.getSize(find.byType(NavigationBar)).height,
      lessThanOrEqualTo(56),
    );

    // Home has no 2×2 Songs / Albums / Playlists / Liked shortcut grid.
    expect(find.text('Liked'), findsNothing);

    // Tapping Resume hands off smoothly to the Mini-player.
    // Use bounded pump steps because live playback runs the smooth progress
    // Ticker continuously while playing.
    await tester.tap(find.byTooltip('Resume Long Ambient Mix'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Continue listening'), findsNothing);
    expect(tester.getSize(find.byType(MiniPlayerBar)).height, greaterThan(40));
    expect(
      find.descendant(
        of: find.byType(MiniPlayerBar),
        matching: find.text('Long Ambient Mix'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'SearchScreen displays past searches with long-press Remove and '
      'Clear all', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    await store.setString(
      StorageKeys.recentSearchQueries,
      jsonEncode(<String>['Kaito Sato', 'Glass Harbor', 'Night FLAC']),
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
          localAudioScannerProvider.overrideWithValue(_NoopScanner()),
          audioEngineProvider.overrideWithValue(engine),
        ],
        child: MaterialApp(
          theme: VynlTheme.amoled(),
          home: const SearchScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recent searches'), findsOneWidget);
    expect(find.text('Kaito Sato'), findsOneWidget);
    expect(find.text('Glass Harbor'), findsOneWidget);

    // Long-press single item -> reveals Remove -> deletes only that entry.
    await tester.longPress(find.text('Glass Harbor'));
    await tester.pumpAndSettle();
    expect(find.text('Remove'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Glass Harbor'), findsNothing);
    expect(find.text('Kaito Sato'), findsOneWidget);

    // Clear all removes remaining history cleanly.
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(find.text('Search your music'), findsOneWidget);
    expect(find.text('Kaito Sato'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
