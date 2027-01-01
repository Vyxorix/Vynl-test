import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/core/theme/vynl_colors.dart';
import 'package:vynl/core/theme/vynl_theme.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/online/data/online_audio_bridge.dart';
import 'package:vynl/features/online/data/online_cache_repository.dart';
import 'package:vynl/features/online/domain/online_models.dart';

final class _FakeOnlineBridge implements OnlineAudioBridge {
  int searchCalls = 0;
  int resolveCalls = 0;
  int cookieClears = 0;
  bool throwRateLimit = false;
  OnlineBridgeStatus status = const OnlineBridgeStatus();

  @override
  Future<OnlineBridgeStatus> getStatus() async => status;

  @override
  Future<OnlineBridgeStatus> resetBackoff() async {
    status = const OnlineBridgeStatus();
    return status;
  }

  @override
  Future<bool> clearCookies() async {
    cookieClears++;
    return true;
  }

  @override
  Future<OnlineSearchResult> search(
    String query, {
    String filter = 'music_songs',
  }) async {
    searchCalls++;
    if (throwRateLimit) {
      throw const OnlineExtractorException(
        code: 'RATE_LIMITED',
        message: 'Temporarily blocked by YouTube.',
        backoffRemainingSec: 180,
      );
    }
    if (filter == 'music_playlists') {
      return const OnlineSearchResult(
        playlists: <OnlinePlaylist>[
          OnlinePlaylist(
            id: 'pl1',
            url: 'https://www.youtube.com/playlist?list=pl1',
            title: 'Chill Mix',
            uploader: 'YouTube Music',
            streamCount: 20,
          ),
        ],
      );
    }
    return const OnlineSearchResult(
      tracks: <OnlineTrack>[
        OnlineTrack(
          id: 'vid1',
          url: 'https://www.youtube.com/watch?v=vid1',
          title: 'Night Drive',
          artist: 'Synth Wave',
          durationMs: 210000,
        ),
      ],
    );
  }

  @override
  Future<OnlineStreamResolution> resolveStream(String url) async {
    resolveCalls++;
    if (throwRateLimit) {
      throw const OnlineExtractorException(
        code: 'RATE_LIMITED',
        message: 'Temporarily blocked by YouTube.',
        backoffRemainingSec: 180,
      );
    }
    return OnlineStreamResolution(
      streamUrl: 'https://rr1.googlevideo.com/audio.m4a',
      extension: 'm4a',
      expiresAtMs:
          DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch,
      relatedTracks: const <OnlineTrack>[
        OnlineTrack(
          id: 'rel1',
          url: 'https://www.youtube.com/watch?v=rel1',
          title: 'Related Song',
          artist: 'Echo',
          durationMs: 180000,
        ),
      ],
    );
  }

  @override
  Future<OnlinePlaylist?> getPlaylist(String url) async => null;

  @override
  Future<String?> cacheThumbnail(String url, String cacheKey) async => null;

  @override
  Future<Map<String, Object?>> downloadAudioStream({
    required String streamUrl,
    required String destinationPath,
    required String tempPath,
  }) async =>
      const <String, Object?>{'cancelled': true};

  @override
  Future<void> cancelDownload() async {}
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  testWidgets('FilterChip selected label uses canvas ink across themes',
      (tester) async {
    for (final entry in <(ThemeData, Color)>[
      (VynlTheme.amoled(), VynlColors.amoled.canvas),
      (VynlTheme.dark(), VynlColors.dark.canvas),
      (VynlTheme.light(), VynlColors.light.canvas),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: entry.$1,
          home: Scaffold(
            body: FilterChip(
              label: const Text('Pinned'),
              selected: true,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      final style =
          tester.widget<FilterChip>(find.byType(FilterChip)).labelStyle;
      final themeStyle = entry.$1.chipTheme.labelStyle;
      final resolved = WidgetStateProperty.resolveAs<TextStyle?>(
        style ?? themeStyle,
        const <WidgetState>{WidgetState.selected},
      );
      expect(resolved?.color, entry.$2);
    }
  });

  test('SQLite v9 online cache persists tracks, playlists, and recommendations',
      () async {
    final db = await LibraryDatabase.openInMemory();
    addTearDown(db.close);
    final cache = OnlineCacheRepository(db);

    const track = OnlineTrack(
      id: 'v1',
      url: 'https://www.youtube.com/watch?v=v1',
      title: 'Midnight',
      artist: 'Artist A',
      durationMs: 195000,
    );
    await cache.upsertTracks(const <OnlineTrack>[track]);
    final loadedTrack = await cache.getTrack(track.url);
    expect(loadedTrack?.title, 'Midnight');

    const playlist = OnlinePlaylist(
      id: 'p1',
      url: 'https://www.youtube.com/playlist?list=p1',
      title: 'Focus Mix',
      uploader: 'YouTube Music',
      tracks: <OnlineTrack>[track],
    );
    await cache.savePlaylist(playlist);
    final loadedPlaylist = await cache.getPlaylist(playlist.url);
    expect(loadedPlaylist?.tracks.length, 1);

    final recs = OnlineRecommendations(
      songs: const <OnlineTrack>[track],
      playlists: const <OnlinePlaylist>[playlist],
      seedLabel: 'Based on Artist A',
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await cache.saveRecommendations(recs);
    final loadedRecs = await cache.loadRecommendations();
    expect(loadedRecs.songs.length, 1);
    expect(loadedRecs.playlists.length, 1);
    expect(loadedRecs.isFresh(), isTrue);
  });

  test('OnlineController caches streams, backs off on 429, respects offline',
      () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db = await LibraryDatabase.openInMemory();
    final fake = _FakeOnlineBridge();
    final container = ProviderContainer(
      overrides: [
        localKeyValueStoreProvider.overrideWithValue(store),
        libraryDatabaseProvider.overrideWithValue(db),
        onlineAudioBridgeProvider.overrideWithValue(fake),
      ],
    );
    addTearDown(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      container.dispose();
      await db.close();
    });

    final ctrl = container.read(onlineControllerProvider.notifier);
    // Cache stream resolution (2nd call hits memory cache, zero extra call).
    final first =
        await ctrl.resolveStreamUrl('https://www.youtube.com/watch?v=vid1');
    final second =
        await ctrl.resolveStreamUrl('https://www.youtube.com/watch?v=vid1');
    expect(first?.streamUrl, second?.streamUrl);
    expect(fake.resolveCalls, 1);

    // Rate-limit triggers immediate backoff without looping.
    fake.throwRateLimit = true;
    final failed =
        await ctrl.resolveStreamUrl('https://www.youtube.com/watch?v=vid2');
    expect(failed, isNull);
    expect(container.read(onlineControllerProvider).isBackedOff, isTrue);

    // Offline mode halts online resolution.
    await container
        .read(downloadsControllerProvider.notifier)
        .setOfflineMode(true);
    expect(
      await ctrl.resolveStreamUrl('https://www.youtube.com/watch?v=vid3'),
      isNull,
    );
    expect(await ctrl.clearCookies(), isTrue);
    expect(fake.cookieClears, 1);
  });
}
