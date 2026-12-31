import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/data/local_library_repository.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/application/playback_enhancements.dart';
import 'package:vynl/features/playback/data/bookmark_repository.dart';
import 'package:vynl/features/playback/data/replay_gain_reader.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

import '../../helpers/fake_audio_engine.dart';

Uint8List _buildFlacWithReplayGain(String trackGain, String trackPeak) {
  final comment1 = utf8.encode('REPLAYGAIN_TRACK_GAIN=$trackGain');
  final comment2 = utf8.encode('REPLAYGAIN_TRACK_PEAK=$trackPeak');
  final vendor = utf8.encode('vynl-test');
  final block = BytesBuilder();
  void addU32LE(int v) {
    block.add(<int>[v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, v >> 24]);
  }

  addU32LE(vendor.length);
  block.add(vendor);
  addU32LE(2);
  addU32LE(comment1.length);
  block.add(comment1);
  addU32LE(comment2.length);
  block.add(comment2);

  final payload = block.toBytes();
  final out = BytesBuilder();
  out.add(ascii.encode('fLaC'));
  // Last metadata block (0x80) | type 4 (VORBIS_COMMENT)
  out.add(<int>[
    0x84,
    (payload.length >> 16) & 0xFF,
    (payload.length >> 8) & 0xFF,
    payload.length & 0xFF,
  ]);
  out.add(payload);
  return out.toBytes();
}

Uint8List _buildId3v23WithReplayGain(String albumGain) {
  final desc = utf8.encode('REPLAYGAIN_ALBUM_GAIN');
  final val = utf8.encode(albumGain);
  final framePayload = <int>[0, ...desc, 0, ...val];
  final frameLen = framePayload.length;
  final tagSize = 10 + frameLen;
  return Uint8List.fromList(<int>[
    0x49, 0x44, 0x33, 3, 0, 0, // ID3v2.3 header
    (tagSize >> 21) & 0x7F,
    (tagSize >> 14) & 0x7F,
    (tagSize >> 7) & 0x7F,
    tagSize & 0x7F,
    0x54, 0x58, 0x58, 0x58, // TXXX
    (frameLen >> 24) & 0xFF,
    (frameLen >> 16) & 0xFF,
    (frameLen >> 8) & 0xFF,
    frameLen & 0xFF,
    0, 0,
    ...framePayload,
  ]);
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

  test('ReplayGain parser reads FLAC Vorbis and ID3v2.3 tags safely', () {
    final flac = _buildFlacWithReplayGain('-6.0 dB', '0.95');
    final flacInfo = parseReplayGainBytes(flac);
    expect(flacInfo.trackGainDb, closeTo(-6.0, 0.001));
    expect(flacInfo.trackPeak, closeTo(0.95, 0.001));
    expect(flacInfo.computeVolume(ReplayGainMode.track), closeTo(0.501, 0.01));
    expect(flacInfo.computeVolume(ReplayGainMode.off), 1.0);

    final mp3 = _buildId3v23WithReplayGain('-3.0 dB');
    final mp3Info = parseReplayGainBytes(mp3);
    expect(mp3Info.albumGainDb, closeTo(-3.0, 0.001));
    expect(mp3Info.computeVolume(ReplayGainMode.album), closeTo(0.708, 0.01));

    // Peak limiting keeps loud tracks <= 1.0 without clipping.
    expect(
      computeReplayGainVolume(gainDb: 4.0, peak: 1.2),
      closeTo(0.833, 0.01),
    );
    expect(computeReplayGainVolume(gainDb: 12.0, peak: 0.5), 1.0);
  });

  test('SQLite v7 supports bookmarks, smart playlists, and stat sorting',
      () async {
    final db = await LibraryDatabase.openInMemory();
    addTearDown(db.close);
    final repo = LocalLibraryRepository(db);
    final now = DateTime.now().millisecondsSinceEpoch;

    await repo.applySyncDelta(
      inserts: <LibraryTrack>[
        LibraryTrack(
          sourceKey: 't_flac',
          contentUri: 'content://1',
          filePath: '/music/alpha.flac',
          folderPath: '/music',
          title: 'Alpha Lossless',
          artist: 'Artist A',
          album: 'Album 1',
          duration: const Duration(minutes: 8),
          dateAddedMs: now - 1000,
          dateModifiedMs: now - 1000,
          fileSizeBytes: 50000000,
        ),
        LibraryTrack(
          sourceKey: 't_mp3',
          contentUri: 'content://2',
          filePath: '/music/beta.mp3',
          folderPath: '/music',
          title: 'Beta Standard',
          artist: 'Artist B',
          album: 'Album 2',
          duration: const Duration(minutes: 3),
          dateAddedMs: now - 5000,
          dateModifiedMs: now - 5000,
          fileSizeBytes: 5000000,
        ),
      ],
      updates: const <LibraryTrack>[],
      removals: const <String>[],
      scanTimeMs: now,
    );

    final rawDb = await db.database;
    await rawDb.insert('listening_events', <String, Object?>{
      'session_id': 's1',
      'track_source_key': 't_mp3',
      'title': 'Beta Standard',
      'artist': 'Artist B',
      'album': 'Album 2',
      'source_label': 'Local',
      'listened_ms': 180000,
      'track_duration_ms': 180000,
      'was_skipped': 0,
      'completed': 1,
      'started_at_ms': now - 2000,
      'ended_at_ms': now - 1000,
    });

    final lossless = await db.querySmartPlaylistTracks('losslessAudio');
    expect(lossless.map((t) => t.sourceKey), <String>['t_flac']);

    final longTracks = await db.querySmartPlaylistTracks('longTracks');
    expect(longTracks.map((t) => t.sourceKey), <String>['t_flac']);

    final neverPlayed = await db.querySmartPlaylistTracks('neverPlayed');
    expect(neverPlayed.map((t) => t.sourceKey), <String>['t_flac']);

    final mostPlayed = await db.querySmartPlaylistTracks('mostPlayedMonth');
    expect(mostPlayed.map((t) => t.sourceKey), <String>['t_mp3']);

    final sortedByPlays = await repo.queryTracks(
      const LibraryQueryFilter(
        sortBy: LibrarySortOption.playCount,
        direction: SortDirection.descending,
      ),
    );
    expect(sortedByPlays.first.sourceKey, 't_mp3');

    final sortedByTime = await repo.queryTracks(
      const LibraryQueryFilter(
        sortBy: LibrarySortOption.listeningTime,
        direction: SortDirection.descending,
      ),
    );
    expect(sortedByTime.first.sourceKey, 't_mp3');

    final bookmarks = BookmarkRepository(db);
    final added = await bookmarks.addBookmark(
      trackSourceKey: 't_flac',
      position: const Duration(minutes: 2, seconds: 15),
      label: 'Bridge',
    );
    final loaded = await bookmarks.loadForTrack('t_flac');
    expect(loaded.length, 1);
    expect(loaded.first.label, 'Bridge');
    expect(loaded.first.position, const Duration(minutes: 2, seconds: 15));
    await bookmarks.deleteBookmark(added.id);
    expect(await bookmarks.loadForTrack('t_flac'), isEmpty);
  });

  test('PlaybackController handles A-B loop and end-of-track sleep timer',
      () async {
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
        audioEngineProvider.overrideWithValue(engine),
      ],
    );
    addTearDown(container.dispose);

    final playback = container.read(playbackControllerProvider.notifier);
    await playback.playQueue(
      const <TrackSummary>[
        TrackSummary(
          id: 'loop-1',
          title: 'Loop Study',
          artist: 'Artist',
          duration: Duration(minutes: 4),
          contentUri: 'content://loop/1',
        ),
      ],
      initialIndex: 0,
    );

    engine.emitPosition(const Duration(seconds: 20));
    await Future<void>.delayed(Duration.zero);
    playback.setLoopPointA();

    engine.emitPosition(const Duration(seconds: 50));
    await Future<void>.delayed(Duration.zero);
    playback.setLoopPointB();
    expect(container.read(playbackControllerProvider).hasAbLoop, isTrue);

    engine.emitPosition(const Duration(seconds: 52));
    await Future<void>.delayed(Duration.zero);
    expect(engine.position, const Duration(seconds: 20));

    playback.clearAbLoop();
    expect(container.read(playbackControllerProvider).hasAbLoop, isFalse);

    container.read(sleepTimerProvider.notifier).startEndOfTrack();
    expect(container.read(sleepTimerProvider).stopAtEndOfTrack, isTrue);
    engine.emitCompleted();
    await Future<void>.delayed(Duration.zero);
    expect(container.read(sleepTimerProvider).isActive, isFalse);
    expect(engine.status, isNot(PlaybackStatus.playing));

    await container
        .read(playbackEnhancementsProvider.notifier)
        .setSkipSilence(true);
    expect(engine.skipSilenceEnabled, isTrue);
  });
}
