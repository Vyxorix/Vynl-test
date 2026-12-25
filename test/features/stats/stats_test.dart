import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/core/theme/vynl_theme.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/stats/application/stats_controller.dart';
import 'package:vynl/features/stats/data/stats_repository.dart';
import 'package:vynl/features/stats/domain/stats_models.dart';
import 'package:vynl/features/stats/presentation/stats_screen.dart';

final class _FakeAvatarScanner implements LocalAudioScanner {
  _FakeAvatarScanner({this.avatarResult});

  final String? avatarResult;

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
  Future<String?> pickPlaylistArtwork() async => avatarResult;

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

ListeningEvent _event({
  required String sessionId,
  required String trackKey,
  required String title,
  required String artist,
  required DateTime startedAt,
  String album = 'Night Album',
  String? genre,
  String sourceLabel = 'Local',
  int listenedMs = 180000,
  int durationMs = 200000,
  bool wasSkipped = false,
  bool completed = true,
}) {
  final startMs = startedAt.millisecondsSinceEpoch;
  return ListeningEvent(
    sessionId: sessionId,
    trackSourceKey: trackKey,
    title: title,
    artist: artist,
    album: album,
    genre: genre,
    sourceLabel: sourceLabel,
    listenedMs: listenedMs,
    trackDurationMs: durationMs,
    wasSkipped: wasSkipped,
    completed: completed,
    startedAtMs: startMs,
    endedAtMs: startMs + listenedMs,
  );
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

  test('formatListeningDuration formats values compactly', () {
    expect(formatListeningDuration(0), '0m');
    expect(formatListeningDuration(-10), '0m');
    expect(formatListeningDuration(25000), '<1m');
    expect(formatListeningDuration(60000), '1m');
    expect(formatListeningDuration(42 * 60000), '42m');
    expect(formatListeningDuration(120 * 60000), '2h');
    expect(formatListeningDuration(195 * 60000), '3h 15m');
  });

  test('LocalProfile round-trips JSON and handles malformed data safely', () {
    const profile = LocalProfile(
      displayName: 'Alex',
      username: 'alex_vinyl',
      avatarPath: '/app/avatar.jpg',
      monthlyGoalMinutes: 300,
      favoriteArtists: <String>['Artist A', 'Artist B'],
      favoriteGenres: <String>['Jazz'],
    );
    final decoded = LocalProfile.decode(profile.encode());
    expect(decoded.displayName, 'Alex');
    expect(decoded.username, 'alex_vinyl');
    expect(decoded.avatarPath, '/app/avatar.jpg');
    expect(decoded.monthlyGoalMinutes, 300);
    expect(decoded.favoriteArtists, <String>['Artist A', 'Artist B']);
    expect(decoded.favoriteGenres, <String>['Jazz']);

    final fallback = LocalProfile.decode('{broken json');
    expect(fallback.displayName, 'Local Listener');
    expect(fallback.username, isEmpty);
    expect(fallback.avatarPath, isNull);
    expect(fallback.monthlyGoalMinutes, isNull);

    final empty = LocalProfile.decode(null);
    expect(empty.displayName, 'Local Listener');
  });

  test('StatsAggregator computes real metrics, buckets, heatmap, and recap',
      () {
    final now = DateTime(2026, 6, 15, 14);
    final events = <ListeningEvent>[
      _event(
        sessionId: 's1',
        trackKey: 't1',
        title: 'Track One',
        artist: 'Artist A',
        album: 'Album X',
        genre: 'Ambient',
        startedAt: DateTime(2026, 5, 10, 18),
        listenedMs: 180000,
      ),
      _event(
        sessionId: 's2',
        trackKey: 't1',
        title: 'Track One',
        artist: 'Artist A',
        album: 'Album X',
        genre: 'Ambient',
        startedAt: DateTime(2026, 6, 14, 15),
        listenedMs: 180000,
      ),
      _event(
        sessionId: 's2',
        trackKey: 't2',
        title: 'Track Two',
        artist: 'Artist B',
        album: 'Album Y',
        genre: 'Electronic',
        startedAt: DateTime(2026, 6, 14, 15, 5),
        listenedMs: 60000,
        wasSkipped: true,
        completed: false,
      ),
      _event(
        sessionId: 's3',
        trackKey: 't3',
        title: 'Track Three',
        artist: 'Artist C',
        album: 'Album Z',
        startedAt: DateTime(2026, 6, 15, 12),
        listenedMs: 240000,
      ),
    ];

    final allTime = StatsAggregator.compute(
      allEvents: events,
      range: StatsTimeRange.allTime,
      now: now,
    );
    expect(allTime.totalPlays, 4);
    expect(allTime.totalListenedMs, 660000);
    expect(allTime.thisMonthListenedMs, 480000);
    expect(allTime.yearlyListenedMs, 660000);
    expect(allTime.uniqueTracks, 3);
    expect(allTime.uniqueArtists, 3);
    expect(allTime.totalSkips, 1);
    expect(allTime.skipRate, closeTo(0.25, 0.001));
    expect(allTime.topSongs.first.title, 'Track One');
    expect(allTime.topSongs.first.listenedMs, 360000);
    expect(allTime.topGenres.map((g) => g.title), contains('Ambient'));
    expect(allTime.topGenres.map((g) => g.title), contains('Electronic'));
    expect(allTime.topGenres.length, 2);
    expect(allTime.mostSkipped.single.title, 'Track Two');
    expect(allTime.bySource.single.sourceLabel, 'Local');
    expect(allTime.bySource.single.fraction, closeTo(1.0, 0.001));
    expect(allTime.sessions.length, 3);
    expect(allTime.longestSessionMs, 240000);
    expect(allTime.personalityTitle, isNotNull);

    // First-time listen buckets track chronological discovery in own history.
    expect(allTime.firstTimeBuckets.length, 2);
    expect(allTime.firstTimeBuckets[0].yearMonth, '2026-05');
    expect(allTime.firstTimeBuckets[0].newTracks, 1);
    expect(allTime.firstTimeBuckets[0].newArtists, 1);
    expect(allTime.firstTimeBuckets[1].yearMonth, '2026-06');
    expect(allTime.firstTimeBuckets[1].newTracks, 2);
    expect(allTime.firstTimeBuckets[1].newArtists, 2);

    // 12-week heatmap has 84 days with intensities bounded 0..4.
    expect(allTime.heatmapDays.length, 84);
    expect(allTime.heatmapDays.last.intensity, 4);
    expect(allTime.heatmapDays.first.intensity, 0);

    // Monthly recap for June counts only newly heard tracks/artists vs May.
    final recap = allTime.currentMonthRecap!;
    expect(recap.monthLabel, 'June 2026');
    expect(recap.totalPlays, 3);
    expect(recap.newTracksCount, 2);
    expect(recap.newArtistsCount, 2);
    expect(recap.topSong?.title, 'Track Three');

    // Personality summary requires at least 3 plays.
    final twoOnly = StatsAggregator.compute(
      allEvents: events.take(2).toList(),
      range: StatsTimeRange.allTime,
      now: now,
    );
    expect(twoOnly.personalityTitle, isNull);

    // Empty month recap is honestly empty.
    final emptyMonth = StatsAggregator.compute(
      allEvents: events.take(1).toList(),
      range: StatsTimeRange.thisMonth,
      now: now,
    );
    expect(emptyMonth.isEmpty, isTrue);
    expect(emptyMonth.currentMonthRecap!.isEmpty, isTrue);
  });

  test(
    'StatsController enforces private session, persists profile, and resets',
    () async {
      final store = await SharedPreferencesKeyValueStore.create(
        allowList: StorageKeys.allowList,
      );
      final db = await LibraryDatabase.openInMemory();
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(
            _FakeAvatarScanner(avatarResult: '/app/local_avatar.png'),
          ),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(statsControllerProvider.notifier);
      await controller.refresh();
      expect(container.read(statsControllerProvider).snapshot.isEmpty, isTrue);

      // Events shorter than 1s are ignored.
      await controller.recordEvent(
        _event(
          sessionId: 's1',
          trackKey: 'short',
          title: 'Too Short',
          artist: 'Artist',
          startedAt: DateTime.now(),
          listenedMs: 500,
        ),
      );
      expect(
        await container.read(statsRepositoryProvider).listAllEvents(),
        isEmpty,
      );

      // Private session blocks recording into listening_events.
      await controller.setPrivateSessionEnabled(true);
      await controller.recordEvent(
        _event(
          sessionId: 's1',
          trackKey: 'secret',
          title: 'Private Song',
          artist: 'Artist',
          startedAt: DateTime.now(),
          listenedMs: 120000,
        ),
      );
      expect(
        await container.read(statsRepositoryProvider).listAllEvents(),
        isEmpty,
      );

      // Disabling private session resumes real event recording.
      await controller.setPrivateSessionEnabled(false);
      await controller.recordEvent(
        _event(
          sessionId: 's1',
          trackKey: 'real-1',
          title: 'Recorded Song',
          artist: 'Artist One',
          startedAt: DateTime.now(),
          listenedMs: 120000,
        ),
      );
      expect(
        await container.read(statsRepositoryProvider).listAllEvents(),
        hasLength(1),
      );

      // Also insert a legacy listening_history row to verify reset clears both.
      final rawDb = await db.database;
      await rawDb.insert('listening_history', <String, Object?>{
        'track_source_key': 'real-1',
        'played_at_ms': 1000,
      });
      expect(await rawDb.query('listening_history'), hasLength(1));

      // Profile updates and avatar picker persist.
      await controller.updateProfile(
        const LocalProfile(
          displayName: '  Morgan  ',
          username: ' morgan ',
          monthlyGoalMinutes: 120,
          favoriteArtists: <String>['Artist One'],
          favoriteGenres: <String>['Ambient'],
        ),
      );
      expect(await controller.pickAvatar(), isTrue);
      final savedProfile = LocalProfile.decode(
        store.getString(StorageKeys.localProfile),
      );
      expect(savedProfile.displayName, 'Morgan');
      expect(savedProfile.username, 'morgan');
      expect(savedProfile.avatarPath, '/app/local_avatar.png');
      expect(savedProfile.monthlyGoalMinutes, 120);

      await controller.removeAvatar();
      expect(
        container.read(statsControllerProvider).profile.avatarPath,
        isNull,
      );

      // Reset wipes both listening_events and listening_history.
      await controller.resetStatistics();
      expect(container.read(statsControllerProvider).snapshot.isEmpty, isTrue);
      expect(
        await container.read(statsRepositoryProvider).listAllEvents(),
        isEmpty,
      );
      expect(await rawDb.query('listening_history'), isEmpty);
    },
  );

  testWidgets('StatsScreen renders empty state, real metrics, and recap', (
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
    addTearDown(db.close);

    final repo = StatsRepository(db);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_FakeAvatarScanner()),
        ],
        child: MaterialApp(
          theme: VynlTheme.light(),
          home: const StatsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No listening data yet'), findsOneWidget);
    expect(find.text('Private listening session'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(store.getBool(StorageKeys.privateSessionEnabled), isTrue);

    // Seed 3 real events this month so metrics, personality, and recap show.
    final now = DateTime.now();
    await repo.insertEvent(
      _event(
        sessionId: 'w1',
        trackKey: 'k1',
        title: 'First Echo',
        artist: 'Echo Ensemble',
        genre: 'Ambient',
        startedAt: now,
        listenedMs: 180000,
      ),
    );
    await repo.insertEvent(
      _event(
        sessionId: 'w1',
        trackKey: 'k2',
        title: 'Second Echo',
        artist: 'Echo Ensemble',
        genre: 'Electronic',
        startedAt: now,
        listenedMs: 120000,
      ),
    );
    await repo.insertEvent(
      _event(
        sessionId: 'w1',
        trackKey: 'k3',
        title: 'Third Echo',
        artist: 'North Trio',
        genre: 'Jazz',
        startedAt: now,
        listenedMs: 240000,
      ),
    );

    final element = tester.element(find.byType(StatsScreen));
    await ProviderScope.containerOf(element)
        .read(statsControllerProvider.notifier)
        .refresh();
    await tester.pumpAndSettle();

    expect(find.text('No listening data yet'), findsNothing);
    expect(find.text('Listening time'), findsOneWidget);
    expect(find.text('Activity (last 12 weeks)'), findsOneWidget);
    expect(find.text('Top songs'), findsOneWidget);
    expect(find.text('Third Echo'), findsWidgets);

    await tester.tap(find.textContaining('recap'));
    await tester.pumpAndSettle();
    expect(find.byType(MonthlyRecapScreen), findsOneWidget);
    expect(find.text('Top song'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
