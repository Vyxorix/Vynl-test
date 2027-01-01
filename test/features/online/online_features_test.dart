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
import 'package:vynl/core/widgets/vynl_artwork.dart';
import 'package:vynl/core/widgets/vynl_filter_chip.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/online/data/online_audio_bridge.dart';
import 'package:vynl/features/online/data/online_cache_repository.dart';
import 'package:vynl/features/online/data/online_library_repository.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/online/domain/recommendation_engine.dart';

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
        message: 'Temporarily paused by the online service.',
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
            uploader: 'Online',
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
        message: 'Temporarily paused by the online service.',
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
  Future<OnlineArtist?> getArtist(String url) async => null;

  @override
  Future<String?> getInternalDownloadsDir() async => null;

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

  @override
  Future<String?> probeStreamStatus(String streamUrl) async => 'HTTP 206';
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  double contrastRatio(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    return ((l1 > l2 ? l1 : l2) + 0.05) / ((l1 > l2 ? l2 : l1) + 0.05);
  }

  testWidgets('VynlFilterChip rendered text has crisp contrast across themes',
      (tester) async {
    for (final entry in <(ThemeData, Color, Color)>[
      (
        VynlTheme.amoled(),
        VynlColors.amoled.canvas,
        VynlColors.amoled.inkPrimary,
      ),
      (
        VynlTheme.dark(),
        VynlColors.dark.canvas,
        VynlColors.dark.inkPrimary,
      ),
      (
        VynlTheme.light(),
        VynlColors.light.canvas,
        VynlColors.light.inkPrimary,
      ),
      (
        VynlTheme.dark(accentOverride: const Color(0xFFD99B66)),
        VynlColors.dark.canvas,
        VynlColors.dark.inkPrimary,
      ),
      (
        VynlTheme.light(accentOverride: const Color(0xFF3E63DD)),
        VynlColors.light.canvas,
        VynlColors.light.inkPrimary,
      ),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: entry.$1,
          themeAnimationDuration: Duration.zero,
          home: Scaffold(
            body: VynlFilterChip(
              label: const Text('Pinned'),
              selected: true,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final chip = tester.widget<FilterChip>(find.byType(FilterChip));
      final renderedColor =
          DefaultTextStyle.of(tester.element(find.text('Pinned'))).style.color;
      expect(renderedColor, entry.$2);
      expect(chip.selectedColor, entry.$3);
      expect(
        contrastRatio(renderedColor!, chip.selectedColor!),
        greaterThan(4.5),
      );
    }
  });

  test('VynlArtwork normalizes protocol-relative URLs and upgrades to HD', () {
    expect(
      VynlArtwork.normalizeHttpUrl('//i.ytimg.com/vi/abc/default.jpg'),
      'https://i.ytimg.com/vi/abc/sddefault.jpg',
    );
    expect(
      VynlArtwork.normalizeHttpUrl(
        'https://lh3.googleusercontent.com/abc=w120-h120-l90-rj',
      ),
      'https://lh3.googleusercontent.com/abc=w1080-h1080-l90-rj',
    );
    expect(
      VynlArtwork.normalizeHttpUrl('https://example.com/a.jpg'),
      'https://example.com/a.jpg',
    );
    expect(VynlArtwork.normalizeHttpUrl('ftp://example.com/a.jpg'), isNull);
    expect(
      StorageKeys.allowList.contains(StorageKeys.libraryShowOnline),
      isTrue,
    );
    expect(
      StorageKeys.allowList.contains(StorageKeys.dataSaverEnabled),
      isTrue,
    );
    expect(
      VynlTheme.dark().popupMenuTheme.shape,
      isA<RoundedRectangleBorder>(),
    );
  });

  test('RecommendationEngine matches language and avoids repeats/skips', () {
    expect(
      RecommendationEngine.detectLanguage(
        title: 'केसरिया',
        artist: 'अरिजीत सिंह',
      ),
      TrackLanguageBucket.hindiIndic,
    );
    expect(
      RecommendationEngine.detectLanguage(
        title: 'Night Drive',
        artist: 'Synth Wave',
      ),
      TrackLanguageBucket.english,
    );
    const englishCandidate = OnlineTrack(
      id: 'en1',
      url: 'https://www.youtube.com/watch?v=en1',
      title: 'Stay With Me Tonight',
      artist: 'Echo',
      durationMs: 210000,
    );
    const hindiCandidate = OnlineTrack(
      id: 'hi1',
      url: 'https://www.youtube.com/watch?v=hi1',
      title: 'तुम ही हो',
      artist: 'अरिजीत सिंह',
      durationMs: 240000,
    );
    final pickedEn = RecommendationEngine.pickAutoPlayNext(
      currentId: 'cur',
      currentTitle: 'Midnight City',
      currentArtist: 'M83',
      relatedCandidates: const <OnlineTrack>[hindiCandidate, englishCandidate],
      fallbackCandidates: const <OnlineTrack>[],
    );
    expect(pickedEn?.id, 'en1');

    final pickedHi = RecommendationEngine.pickAutoPlayNext(
      currentId: 'cur2',
      currentTitle: 'तेरे बिना',
      currentArtist: 'एआर रहमान',
      relatedCandidates: const <OnlineTrack>[englishCandidate, hindiCandidate],
      fallbackCandidates: const <OnlineTrack>[],
    );
    expect(pickedHi?.id, 'hi1');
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
      uploader: 'Online',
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

  test('SQLite v10 online library persists likes, playlists, and artist edits',
      () async {
    final db = await LibraryDatabase.openInMemory();
    addTearDown(db.close);
    final repo = OnlineLibraryRepository(db);
    const track = OnlineTrack(
      id: 'art_t1',
      url: 'https://www.youtube.com/watch?v=art_t1',
      title: 'First Song',
      artist: 'Demo Artist',
      artistUrl: 'https://www.youtube.com/channel/UC123',
      durationMs: 200000,
    );

    await repo.setTrackLiked(track, liked: true);
    var likes = await repo.loadLikedTracks();
    expect(likes.containsKey('art_t1'), isTrue);

    await repo.upsertPlaylist(
      id: 'artist_uc123',
      title: 'Demo Artist',
      sourceUrl: track.artistUrl,
      isArtistPlaylist: true,
      tracks: const <OnlineTrack>[track],
    );
    await repo.updatePlaylistDetails(
      playlistId: 'artist_uc123',
      title: 'My Favorite Artist Mix',
      customArtworkPath: '/tmp/custom.png',
    );
    final playlists = await repo.loadSavedPlaylists();
    expect(playlists.length, 1);
    expect(playlists.first.title, 'My Favorite Artist Mix');
    expect(playlists.first.customArtworkPath, '/tmp/custom.png');
    expect(playlists.first.isArtistPlaylist, isTrue);
    expect(playlists.first.tracks.length, 1);

    await repo.setTrackLiked(track, liked: false);
    likes = await repo.loadLikedTracks();
    expect(likes, isEmpty);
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
    final beforeRecs = container.read(onlineControllerProvider).recommendations;
    // Cache stream resolution (2nd call hits memory cache, zero extra call)
    // and never mutate Home recommendations mid-session.
    final first =
        await ctrl.resolveStreamUrl('https://www.youtube.com/watch?v=vid1');
    final second =
        await ctrl.resolveStreamUrl('https://www.youtube.com/watch?v=vid1');
    expect(first?.streamUrl, second?.streamUrl);
    expect(fake.resolveCalls, 1);
    expect(
      container.read(onlineControllerProvider).recommendations.songs,
      beforeRecs.songs,
    );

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
