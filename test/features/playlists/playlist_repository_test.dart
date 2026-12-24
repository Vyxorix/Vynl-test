import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/data/local_library_repository.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/playlists/data/playlist_repository.dart';

LibraryTrack _track(String key, String title, int durationMs) {
  return LibraryTrack(
    sourceKey: key,
    mediaStoreId: key.hashCode,
    contentUri: 'content://media/external/audio/media/${key.hashCode}',
    filePath: '/music/$key.flac',
    folderPath: '/music',
    title: title,
    artist: 'Artist',
    album: 'Album',
    duration: Duration(milliseconds: durationMs),
    dateAddedMs: 1000,
    dateModifiedMs: 1000,
    fileSizeBytes: 5000,
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  late LibraryDatabase db;
  late LocalLibraryRepository libraryRepo;
  late PlaylistRepository playlistRepo;

  setUp(() async {
    db = await LibraryDatabase.openInMemory();
    libraryRepo = LocalLibraryRepository(db);
    playlistRepo = PlaylistRepository(db);

    await libraryRepo.applySyncDelta(
      inserts: <LibraryTrack>[
        _track('t1', 'Track One', 180000),
        _track('t2', 'Track Two', 200000),
        _track('t3', 'Track Three', 150000),
      ],
      updates: const <LibraryTrack>[],
      removals: const <String>[],
      scanTimeMs: 1000,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('manages folders, playlists, pins, duplicates, reorder, and delete',
      () async {
    final folderId = await playlistRepo.createFolder('Focus');
    final playlistId = await playlistRepo.createPlaylist(
      name: 'Late Night',
      description: 'Warm analog cuts',
      folderId: folderId,
      isPinned: true,
    );

    final firstAdd = await playlistRepo.addTracksToPlaylist(
      playlistId,
      <String>['t1', 't2'],
    );
    expect(firstAdd.addedCount, 2);
    expect(firstAdd.duplicateCount, 0);

    final dupAdd = await playlistRepo.addTracksToPlaylist(
      playlistId,
      <String>['t2', 't3'],
    );
    expect(dupAdd.addedCount, 1);
    expect(dupAdd.duplicateCount, 1);

    await playlistRepo.reorderPlaylistTracks(
      playlistId,
      <String>['t3', 't1', 't2'],
    );
    final ordered = await playlistRepo.loadPlaylistTracks(playlistId);
    expect(
      ordered.map((t) => t.sourceKey).toList(),
      <String>['t3', 't1', 't2'],
    );

    final pinned = await playlistRepo.loadPlaylists(pinnedOnly: true);
    expect(pinned.single.name, 'Late Night');
    expect(pinned.single.trackCount, 3);
    expect(pinned.single.totalDuration.inMilliseconds, 530000);

    // Deleting folder keeps playlist with null folder_id (ON DELETE SET NULL).
    await playlistRepo.deleteFolder(folderId);
    final afterFolderDelete = await playlistRepo.loadPlaylists();
    expect(afterFolderDelete.single.folderId, isNull);

    await playlistRepo.removeTracksFromPlaylist(playlistId, <String>['t1']);
    final remaining = await playlistRepo.loadPlaylistTracks(playlistId);
    expect(
      remaining.map((t) => t.sourceKey).toList(),
      <String>['t3', 't2'],
    );

    await playlistRepo.deletePlaylist(playlistId);
    expect(await playlistRepo.loadPlaylists(), isEmpty);
  });

  test('records deduplicated recently played history', () async {
    await playlistRepo.recordPlayedTrack('t1', playedAtMs: 100);
    await playlistRepo.recordPlayedTrack('t2', playedAtMs: 200);
    await playlistRepo.recordPlayedTrack('t1', playedAtMs: 300);

    final recent = await playlistRepo.loadRecentlyPlayed(limit: 10);
    expect(recent.map((e) => e.track.sourceKey).toList(), <String>['t1', 't2']);
    expect(recent.first.playedAtMs, 300);
  });
}
