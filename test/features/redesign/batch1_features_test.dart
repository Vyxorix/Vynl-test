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
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/presentation/duplicates_screen.dart';
import 'package:vynl/features/lyrics/data/local_lyrics_reader.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/playlists/data/m3u_codec.dart';

import '../../helpers/fake_audio_engine.dart';

Uint8List _buildFlacWithLyrics(String lyricText) {
  final comment = utf8.encode('LYRICS=$lyricText');
  final vendor = utf8.encode('vynl');
  final block = BytesBuilder();
  void u32le(int v) {
    block.add(<int>[v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, v >> 24]);
  }

  u32le(vendor.length);
  block.add(vendor);
  u32le(1);
  u32le(comment.length);
  block.add(comment);
  final payload = block.toBytes();
  return Uint8List.fromList(<int>[
    ...ascii.encode('fLaC'),
    0x84,
    (payload.length >> 16) & 0xFF,
    (payload.length >> 8) & 0xFF,
    payload.length & 0xFF,
    ...payload,
  ]);
}

Uint8List _buildId3v23Uslt(String text) {
  final body = <int>[3, 0x65, 0x6E, 0x67, 0, ...utf8.encode(text)];
  final frameLen = body.length;
  final tagSize = 10 + frameLen;
  return Uint8List.fromList(<int>[
    0x49,
    0x44,
    0x33,
    3,
    0,
    0,
    (tagSize >> 21) & 0x7F,
    (tagSize >> 14) & 0x7F,
    (tagSize >> 7) & 0x7F,
    tagSize & 0x7F,
    0x55,
    0x53,
    0x4C,
    0x54,
    (frameLen >> 24) & 0xFF,
    (frameLen >> 16) & 0xFF,
    (frameLen >> 8) & 0xFF,
    frameLen & 0xFF,
    0,
    0,
    ...body,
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

  test('Local embedded lyrics reader parses FLAC and ID3v2.3 USLT', () {
    const sample = '[00:05.00]Hello Vynl';
    expect(extractEmbeddedLyricsBytes(_buildFlacWithLyrics(sample)), sample);
    expect(extractEmbeddedLyricsBytes(_buildId3v23Uslt(sample)), sample);
  });

  test('M3uCodec encodes/matches tracks and duplicate detector groups copies',
      () {
    const t1 = LibraryTrack(
      sourceKey: 'k1',
      contentUri: 'content://1',
      filePath: '/storage/Music/Alpha.flac',
      folderPath: '/storage/Music',
      title: 'Alpha',
      artist: 'Artist',
      album: 'Album',
      duration: Duration(seconds: 200),
      dateAddedMs: 0,
      dateModifiedMs: 0,
      fileSizeBytes: 1000,
    );
    const t2 = LibraryTrack(
      sourceKey: 'k2',
      contentUri: 'content://2',
      filePath: '/storage/Downloads/Alpha.flac',
      folderPath: '/storage/Downloads',
      title: 'alpha',
      artist: 'artist',
      album: 'Album',
      duration: Duration(seconds: 201),
      dateAddedMs: 0,
      dateModifiedMs: 0,
      fileSizeBytes: 980,
    );

    final encoded = M3uCodec.encode(const <LibraryTrack>[t1]);
    expect(encoded, contains('#EXTM3U'));
    final matched = M3uCodec.decodeAndMatch(encoded, const <LibraryTrack>[t1]);
    expect(matched.map((t) => t.sourceKey), <String>['k1']);

    final dupes = findDuplicateTrackGroups(const <LibraryTrack>[t1, t2]);
    expect(dupes.length, 1);
    expect(dupes.first.length, 2);
  });

  test('Long-audio resume, saved queues, remove played, and undo work',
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

    const longTrack = TrackSummary(
      id: 'mix-1',
      title: 'Deep Mix',
      artist: 'DJ',
      duration: Duration(minutes: 45),
      contentUri: 'content://mix/1',
    );
    const shortTrack = TrackSummary(
      id: 'short-2',
      title: 'Track 2',
      artist: 'A',
      duration: Duration(minutes: 3),
      contentUri: 'content://short/2',
    );

    final playback = container.read(playbackControllerProvider.notifier);
    await playback.playQueue(
      const <TrackSummary>[longTrack, shortTrack],
      initialIndex: 0,
    );
    engine.emitPosition(const Duration(minutes: 10));
    await Future<void>.delayed(Duration.zero);
    playback.persistPositionNow();

    // Switch away and back -> restores saved timestamp for >15m audio.
    await playback.playQueue(
      const <TrackSummary>[shortTrack],
      initialIndex: 0,
    );
    await playback.playQueue(
      const <TrackSummary>[longTrack],
      initialIndex: 0,
    );
    expect(engine.lastInitialPosition, const Duration(minutes: 10));

    // Saved queue persistence.
    await container.read(savedQueuesProvider.notifier).saveQueue(
          name: 'Night Set',
          tracks: const <TrackSummary>[longTrack, shortTrack],
          currentIndex: 1,
          position: const Duration(seconds: 30),
        );
    expect(container.read(savedQueuesProvider).first.name, 'Night Set');

    // Remove played + Undo.
    await playback.playQueue(
      const <TrackSummary>[longTrack, shortTrack],
      initialIndex: 1,
    );
    await playback.removePlayedFromQueue();
    expect(container.read(playbackControllerProvider).queue.length, 1);
    expect(playback.canUndoQueueEdit, isTrue);
    await playback.undoLastQueueEdit();
    expect(container.read(playbackControllerProvider).queue.length, 2);
    // Allow fire-and-forget SQLite persistence writes to settle before close.
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
}
