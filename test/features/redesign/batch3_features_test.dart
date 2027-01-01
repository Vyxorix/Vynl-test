import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/backup/data/backup_repository.dart';
import 'package:vynl/features/backup/domain/backup_models.dart';
import 'package:vynl/features/effects/domain/audio_effects_models.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/data/track_annotations_repository.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  test('AudioEffectsConfig persists balance and rich AudioOutputDevice info',
      () {
    const config = AudioEffectsConfig(
      globalProfile: AudioEffectsProfile(
        enabled: true,
        preampDb: -1.5,
        balance: -0.65,
      ),
    );
    final decoded = AudioEffectsConfig.decode(config.encode());
    expect(decoded.globalProfile.balance, closeTo(-0.65, 0.001));

    final clamped = AudioEffectsProfile.fromJson(<String, Object?>{
      'balance': 4.2,
    });
    expect(clamped.balance, 1.0);

    final device = AudioOutputDevice.fromMap(<Object?, Object?>{
      'id': 'usb',
      'label': 'USB audio',
      'productName': 'Apple USB-C DAC',
      'sampleRateHint': '96 kHz max',
      'encodingHint': 'PCM 24-bit',
    });
    expect(device.productName, 'Apple USB-C DAC');
    expect(device.sampleRateHint, '96 kHz max');
    expect(device.encodingHint, 'PCM 24-bit');
  });

  test('Selective backup restore honors checkboxes and trackAnnotations',
      () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db1 = await LibraryDatabase.openInMemory();
    final db2 = await LibraryDatabase.openInMemory();
    addTearDown(() async {
      await db1.close();
      await db2.close();
    });

    final annRepo1 = TrackAnnotationsRepository(db1);
    await annRepo1.upsert(
      trackSourceKey: 'k1',
      rating: 4,
      notes: 'Night drive',
      tags: '#ambient',
    );
    final db1Raw = await db1.database;
    await db1Raw.insert('excluded_folders', <String, Object?>{
      'folder_path': '/storage/emulated/0/Ringtones',
      'added_at_ms': 1000,
    });

    final repo1 = BackupRepository(database: db1, store: store);
    final payload = await repo1.exportPayload();
    expect(payload.trackAnnotations.length, 1);

    final decoded = VynlBackupPayload.decode(payload.encodePretty());
    final repo2 = BackupRepository(database: db2, store: store);
    final summary = await repo2.restorePayload(
      decoded,
      encrypted: false,
      selection: const BackupRestoreSelection(
        playlists: false,
        lyrics: false,
        stats: false,
        excludedFolders: false,
        trackMeta: false,
        annotations: true,
        preferences: false,
      ),
    );
    expect(summary.annotationCount, 1);
    expect(summary.excludedFolderCount, 0);

    final loaded = await TrackAnnotationsRepository(db2).getForTrack('k1');
    expect(loaded.rating, 4);
    expect(loaded.notes, 'Night drive');
    final excluded = await (await db2.database).query('excluded_folders');
    expect(excluded, isEmpty);
  });

  test('deleteTracksBySourceKeys removes only targeted rows', () async {
    final db = await LibraryDatabase.openInMemory();
    addTearDown(db.close);

    await db.applySyncDelta(
      inserts: const <DbTrackRecord>[
        DbTrackRecord(
          id: 0,
          sourceKey: 'keep_1',
          mediaStoreId: 1,
          contentUri: 'content://1',
          filePath: '/music/keep.flac',
          folderPath: '/music',
          title: 'Keep',
          artist: 'A',
          album: 'B',
          albumKey: 'b|a',
          durationMs: 120000,
          trackNumber: 1,
          genre: 'Jazz',
          artworkPath: null,
          dateAddedMs: 0,
          dateModifiedMs: 0,
          fileSizeBytes: 100,
          isLiked: false,
        ),
        DbTrackRecord(
          id: 0,
          sourceKey: 'gone_1',
          mediaStoreId: 2,
          contentUri: 'content://2',
          filePath: '/music/gone.mp3',
          folderPath: '/music',
          title: 'Gone',
          artist: 'A',
          album: 'B',
          albumKey: 'b|a',
          durationMs: 120000,
          trackNumber: 2,
          genre: 'Jazz',
          artworkPath: null,
          dateAddedMs: 0,
          dateModifiedMs: 0,
          fileSizeBytes: 100,
          isLiked: false,
        ),
      ],
      updates: const <DbTrackRecord>[],
      removals: const <String>[],
      scanTimeMs: 1,
    );

    final deleted = await db.deleteTracksBySourceKeys(const <String>['gone_1']);
    expect(deleted, 1);
    final remaining = await db.queryTracks(orderBy: 'title ASC');
    expect(remaining.map((r) => r.sourceKey), <String>['keep_1']);
  });
}
