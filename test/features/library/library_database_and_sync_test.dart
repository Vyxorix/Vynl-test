import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/features/library/application/library_sync_service.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/data/local_library_repository.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/sources/data/local_music_source_provider.dart';

final class _FakeLocalAudioScanner implements LocalAudioScanner {
  MediaPermissionStatus permission = MediaPermissionStatus.granted;
  List<RawAudioInventoryItem> inventory = <RawAudioInventoryItem>[];
  Map<String, ExtractedAudioMetadata> extractedByPath =
      <String, ExtractedAudioMetadata>{};
  final List<List<String>> extractBatchCalls = <List<String>>[];

  @override
  Future<MediaPermissionStatus> checkPermission() async => permission;

  @override
  Future<MediaPermissionStatus> requestPermission() async => permission;

  @override
  Future<void> requestNotificationPermission() async {}

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<String?> pickPlaylistArtwork() async => null;

  @override
  Future<List<RawAudioInventoryItem>> scanInventory({
    int minDurationMs = 5000,
  }) async {
    return inventory;
  }

  @override
  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<RawAudioInventoryItem> items,
  ) async {
    extractBatchCalls.add(items.map((item) => item.filePath).toList());
    return items
        .map(
          (item) =>
              extractedByPath[item.filePath] ??
              ExtractedAudioMetadata(filePath: item.filePath),
        )
        .toList(growable: false);
  }
}

RawAudioInventoryItem _rawItem({
  required int id,
  required String path,
  required String folder,
  int modifiedMs = 1000,
  int sizeBytes = 5000,
  String? title,
  String? artist,
  String? album,
  int durationMs = 180000,
  int? trackNumber,
  String? genre,
}) {
  return RawAudioInventoryItem(
    mediaStoreId: id,
    contentUri: 'content://media/external/audio/media/$id',
    filePath: path,
    folderPath: folder,
    title: title,
    artist: artist,
    album: album,
    durationMs: durationMs,
    trackNumber: trackNumber,
    genre: genre,
    dateAddedMs: id * 1000,
    dateModifiedMs: modifiedMs,
    fileSizeBytes: sizeBytes,
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  late LibraryDatabase db;
  late LocalLibraryRepository repository;
  late _FakeLocalAudioScanner scanner;
  late LibrarySyncService syncService;

  setUp(() async {
    db = await LibraryDatabase.openInMemory();
    repository = LocalLibraryRepository(db);
    scanner = _FakeLocalAudioScanner();
    syncService = LibrarySyncService(
      scanner: scanner,
      repository: repository,
      batchSize: 2,
      fileExists: (_) => true,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('deduplicates inventory, skips unchanged tracks, and handles deltas', (
      // Keep callback signature aligned with test framework.
      ) async {
    final item1 = _rawItem(
      id: 1,
      path: '/music/A/one.flac',
      folder: '/music/A',
      title: 'One',
      artist: 'Alpha',
      album: 'First',
      trackNumber: 1,
      genre: 'Ambient',
      durationMs: 210000,
    );
    final item2 = _rawItem(
      id: 2,
      path: '/music/A/two.flac',
      folder: '/music/A',
      title: 'Two',
      artist: 'Alpha',
      album: 'First',
      trackNumber: 2,
      genre: 'Electronic',
      durationMs: 140000,
    );

    // Include duplicate item1 intentionally to verify duplicate protection.
    scanner.inventory = <RawAudioInventoryItem>[item1, item1, item2];
    scanner.extractedByPath = <String, ExtractedAudioMetadata>{
      item1.filePath: const ExtractedAudioMetadata(
        filePath: '/music/A/one.flac',
        title: 'One',
        artist: 'Alpha',
        album: 'First',
        durationMs: 210000,
        trackNumber: 1,
        genre: 'Ambient',
        artworkPath: '/cache/art1.jpg',
      ),
      item2.filePath: const ExtractedAudioMetadata(
        filePath: '/music/A/two.flac',
        title: 'Two',
        artist: 'Alpha',
        album: 'First',
        durationMs: 140000,
        trackNumber: 2,
        genre: 'Electronic',
      ),
    };

    final firstSummary = await syncService.sync(nowMs: 10000);
    expect(firstSummary.addedCount, 2);
    expect(firstSummary.totalTracks, 2);
    expect(scanner.extractBatchCalls.length, 1);

    // Like track 1 to verify user state survives incremental updates.
    await repository.setTrackLiked(item1.filePath, true);

    // Second sync with unchanged inventory skips extraction completely.
    scanner.extractBatchCalls.clear();
    final secondSummary = await syncService.sync(nowMs: 11000);
    expect(secondSummary.addedCount, 0);
    expect(secondSummary.updatedCount, 0);
    expect(secondSummary.skippedCount, 2);
    expect(scanner.extractBatchCalls, isEmpty);

    // Modify item1, delete item2, add item3.
    final item1Modified = _rawItem(
      id: 1,
      path: '/music/A/one.flac',
      folder: '/music/A',
      modifiedMs: 2000,
      sizeBytes: 5100,
    );
    final item3 = _rawItem(
      id: 3,
      path: '/music/B/three.mp3',
      folder: '/music/B',
      title: 'Three',
      artist: 'Beta',
      album: 'Second',
      durationMs: 300000,
    );
    scanner.inventory = <RawAudioInventoryItem>[item1Modified, item3];
    scanner.extractedByPath[item1Modified.filePath] =
        const ExtractedAudioMetadata(
      filePath: '/music/A/one.flac',
      title: 'One (Remastered)',
      artist: 'Alpha',
      album: 'First',
      durationMs: 215000,
      trackNumber: 1,
      genre: 'Ambient',
      artworkPath: '/cache/art1.jpg',
    );

    final thirdSummary = await syncService.sync(nowMs: 12000);
    expect(thirdSummary.addedCount, 1);
    expect(thirdSummary.updatedCount, 1);
    expect(thirdSummary.removedCount, 1);
    expect(thirdSummary.skippedCount, 0);

    final tracks = await repository.queryTracks(const LibraryQueryFilter());
    expect(tracks.length, 2);
    final updatedOne = tracks.firstWhere(
      (t) => t.filePath == '/music/A/one.flac',
    );
    expect(updatedOne.title, 'One (Remastered)');
    expect(updatedOne.isLiked, isTrue);

    // Force full rescan re-extracts all active tracks.
    scanner.extractBatchCalls.clear();
    final fullSummary = await syncService.sync(
      forceFullRescan: true,
      nowMs: 13000,
    );
    expect(fullSummary.updatedCount, 2);
    expect(scanner.extractBatchCalls.expand((batch) => batch).length, 2);
  });

  test(
      'supports excluded folders, sorting, filtering, albums, artists, and source',
      () async {
    final itemA = _rawItem(
      id: 10,
      path: '/music/Keep/zeta.mp3',
      folder: '/music/Keep',
      title: 'Zeta',
      artist: 'Artist A',
      album: 'Album One',
      durationMs: 120000,
      genre: 'Rock',
    );
    final itemB = _rawItem(
      id: 11,
      path: '/music/Keep/alpha.mp3',
      folder: '/music/Keep',
      title: 'Alpha',
      artist: 'Artist B',
      album: 'Album Two',
      durationMs: 240000,
      genre: 'Jazz',
    );
    final itemVoice = _rawItem(
      id: 12,
      path: '/recordings/call.m4a',
      folder: '/recordings',
      title: 'Voice Note',
      artist: 'Phone',
      album: 'Recordings',
      durationMs: 60000,
    );

    scanner.inventory = <RawAudioInventoryItem>[itemA, itemB, itemVoice];
    await syncService.sync(nowMs: 1000);

    expect(await repository.countTracks(), 3);

    // Exclude /recordings and resync -> Voice Note removed, folder remains listed.
    await repository.setFolderExcluded('/recordings', excluded: true);
    await syncService.sync(nowMs: 2000);

    expect(await repository.countTracks(), 2);
    final folders = await repository.queryFolders(
      discoveredFolders: syncService.lastDiscoveredFolders,
    );
    final recordingsFolder = folders.firstWhere(
      (f) => f.folderPath == '/recordings',
    );
    expect(recordingsFolder.isExcluded, isTrue);

    // Sorting by duration descending puts Alpha (240s) before Zeta (120s).
    final byDuration = await repository.queryTracks(
      const LibraryQueryFilter(
        sortBy: LibrarySortOption.duration,
        direction: SortDirection.descending,
      ),
    );
    expect(byDuration.map((t) => t.title).toList(), <String>['Alpha', 'Zeta']);

    // Genre filtering returns only Jazz track.
    final jazzOnly = await repository.queryTracks(
      const LibraryQueryFilter(genre: 'Jazz'),
    );
    expect(jazzOnly.single.title, 'Alpha');

    // Albums and artists aggregation.
    final albums = await repository.queryAlbums();
    expect(albums.length, 2);
    final artists = await repository.queryArtists();
    expect(artists.length, 2);

    // MusicSourceProvider abstraction searches local library cleanly.
    final source = LocalMusicSourceProvider(repository);
    final matches = await source.search('Zeta');
    expect(matches.single.title, 'Zeta');
  });

  test('upgrades schema v1 database to v6 preserving tracks and queue state',
      () async {
    const dbPath = 'vynl_migration_test.db';
    await databaseFactory.deleteDatabase(dbPath);
    final legacy = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (rawDb, version) async {
        await rawDb.execute('''
          CREATE TABLE tracks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            source_key TEXT NOT NULL UNIQUE,
            media_store_id INTEGER,
            content_uri TEXT NOT NULL,
            file_path TEXT NOT NULL UNIQUE,
            folder_path TEXT NOT NULL,
            title TEXT NOT NULL,
            artist TEXT NOT NULL,
            album TEXT NOT NULL,
            album_key TEXT NOT NULL,
            duration_ms INTEGER NOT NULL,
            track_number INTEGER,
            genre TEXT,
            artwork_path TEXT,
            date_added_ms INTEGER NOT NULL,
            date_modified_ms INTEGER NOT NULL,
            file_size_bytes INTEGER NOT NULL,
            is_liked INTEGER NOT NULL DEFAULT 0,
            last_scanned_ms INTEGER NOT NULL
          )
        ''');
        await rawDb.execute('''
          CREATE TABLE excluded_folders (
            folder_path TEXT PRIMARY KEY,
            added_at_ms INTEGER NOT NULL
          )
        ''');
        await rawDb.execute('''
          CREATE TABLE scan_state (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
        await rawDb.insert('tracks', <String, Object?>{
          'source_key': 'legacy-1',
          'media_store_id': 99,
          'content_uri': 'content://media/external/audio/media/99',
          'file_path': '/music/legacy.flac',
          'folder_path': '/music',
          'title': 'Legacy Song',
          'artist': 'Artist',
          'album': 'Album',
          'album_key': 'album::artist',
          'duration_ms': 180000,
          'date_added_ms': 1000,
          'date_modified_ms': 1000,
          'file_size_bytes': 10000,
          'is_liked': 1,
          'last_scanned_ms': 1000,
        });
      },
    );
    await legacy.close();

    final upgraded = await LibraryDatabase.openAtPath(dbPath);
    addTearDown(() async {
      await upgraded.close();
      await databaseFactory.deleteDatabase(dbPath);
    });

    final repo = LocalLibraryRepository(upgraded);
    final tracks = await repo.queryTracks(const LibraryQueryFilter());
    expect(tracks.single.title, 'Legacy Song');
    expect(tracks.single.isLiked, isTrue);

    await upgraded.saveQueueSnapshot(<String>['{"id":"legacy-1"}']);
    expect(await upgraded.loadQueueSnapshot(), <String>['{"id":"legacy-1"}']);

    // Verify v3 bulk folder exclusion + re-inclusion.
    await repo.setAllFoldersExcluded(
      <String>['/music', '/podcasts'],
      excluded: true,
    );
    expect(await repo.getExcludedFolders(), <String>{'/music', '/podcasts'});
    await repo.setAllFoldersExcluded(
      <String>['/music', '/podcasts'],
      excluded: false,
    );
    expect(await repo.getExcludedFolders(), isEmpty);

    // Verify v4 downloads, v5 lyrics, and v6 listening_events exist.
    final rawUpgraded = await upgraded.database;
    final downloadTables = await rawUpgraded.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'downloads'",
    );
    expect(downloadTables, hasLength(1));

    final lyricsTables = await rawUpgraded.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'lyrics'",
    );
    expect(lyricsTables, hasLength(1));
    expect(await repo.getUserEditedFields('legacy-1'), isEmpty);

    final statsTables = await rawUpgraded.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'listening_events'",
    );
    expect(statsTables, hasLength(1));
  });
}
