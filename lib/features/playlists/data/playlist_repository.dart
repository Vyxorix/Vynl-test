import 'package:sqflite/sqflite.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/playlists/domain/playlist_models.dart';

/// SQLite repository managing playlists, playlist folders, and play history.
final class PlaylistRepository {
  const PlaylistRepository(this._database);

  final LibraryDatabase _database;

  Future<List<PlaylistFolder>> loadFolders() async {
    final db = await _database.database;
    final rows = await db.query(
      'playlist_folders',
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows
        .map(
          (row) => PlaylistFolder(
            id: (row['id'] as int?) ?? 0,
            name: (row['name'] as String?) ?? '',
            createdAtMs: (row['created_at_ms'] as int?) ?? 0,
          ),
        )
        .toList(growable: false);
  }

  Future<int> createFolder(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Folder name cannot be empty.');
    }
    final db = await _database.database;
    final existing = await db.query(
      'playlist_folders',
      columns: <String>['id'],
      where: 'name = ? COLLATE NOCASE',
      whereArgs: <Object?>[trimmed],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return (existing.first['id'] as int?) ?? 0;
    }
    return db.insert(
      'playlist_folders',
      <String, Object?>{
        'name': trimmed,
        'created_at_ms': DateTime.now().millisecondsSinceEpoch,
      },
    );
  }

  Future<void> deleteFolder(int folderId) async {
    final db = await _database.database;
    await db.delete(
      'playlist_folders',
      where: 'id = ?',
      whereArgs: <Object?>[folderId],
    );
  }

  Future<List<PlaylistSummary>> loadPlaylists({
    int? folderId,
    bool pinnedOnly = false,
  }) async {
    final db = await _database.database;
    final clauses = <String>[];
    final args = <Object?>[];
    if (folderId != null) {
      clauses.add('p.folder_id = ?');
      args.add(folderId);
    }
    if (pinnedOnly) {
      clauses.add('p.is_pinned = 1');
    }
    final whereSql = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';

    final rows = await db.rawQuery(
      '''
      SELECT
        p.id,
        p.name,
        p.description,
        p.artwork_path,
        p.folder_id,
        p.is_pinned,
        p.created_at_ms,
        p.updated_at_ms,
        COUNT(t.source_key) AS track_count,
        COALESCE(SUM(t.duration_ms), 0) AS total_duration_ms
      FROM playlists p
      LEFT JOIN playlist_entries pe ON pe.playlist_id = p.id
      LEFT JOIN tracks t ON t.source_key = pe.track_source_key
      $whereSql
      GROUP BY p.id
      ORDER BY p.is_pinned DESC, p.updated_at_ms DESC, p.name COLLATE NOCASE ASC
      ''',
      args,
    );

    final artRows = await db.rawQuery('''
      SELECT pe.playlist_id, t.artwork_path
      FROM playlist_entries pe
      INNER JOIN tracks t ON t.source_key = pe.track_source_key
      WHERE t.artwork_path IS NOT NULL AND TRIM(t.artwork_path) != ''
      ORDER BY pe.playlist_id ASC, pe.position_index ASC
    ''');
    final previewMap = <int, List<String>>{};
    for (final row in artRows) {
      final pid = row['playlist_id'] as int?;
      final path = row['artwork_path'] as String?;
      if (pid == null || path == null || path.isEmpty) continue;
      final list = previewMap.putIfAbsent(pid, () => <String>[]);
      if (list.length < 4 && !list.contains(path)) {
        list.add(path);
      }
    }

    return rows.map((row) {
      final id = (row['id'] as int?) ?? 0;
      return PlaylistSummary(
        id: id,
        name: (row['name'] as String?) ?? '',
        description: (row['description'] as String?) ?? '',
        artworkPath: row['artwork_path'] as String?,
        folderId: row['folder_id'] as int?,
        isPinned: ((row['is_pinned'] as int?) ?? 0) == 1,
        trackCount: (row['track_count'] as int?) ?? 0,
        totalDuration:
            Duration(milliseconds: (row['total_duration_ms'] as int?) ?? 0),
        createdAtMs: (row['created_at_ms'] as int?) ?? 0,
        updatedAtMs: (row['updated_at_ms'] as int?) ?? 0,
        previewArtPaths: previewMap[id] ?? const <String>[],
      );
    }).toList(growable: false);
  }

  Future<int> createPlaylist({
    required String name,
    String description = '',
    String? artworkPath,
    int? folderId,
    bool isPinned = false,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Playlist name cannot be empty.');
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final db = await _database.database;
    return db.insert(
      'playlists',
      <String, Object?>{
        'name': trimmed,
        'description': description.trim(),
        'artwork_path': artworkPath,
        'folder_id': folderId,
        'is_pinned': isPinned ? 1 : 0,
        'created_at_ms': now,
        'updated_at_ms': now,
      },
    );
  }

  Future<void> updatePlaylist({
    required int id,
    required String name,
    required String description,
    String? artworkPath,
    bool clearArtwork = false,
    int? folderId,
    bool updateFolder = false,
    bool? isPinned,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Playlist name cannot be empty.');
    }
    final values = <String, Object?>{
      'name': trimmed,
      'description': description.trim(),
      'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
    };
    if (clearArtwork) {
      values['artwork_path'] = null;
    } else if (artworkPath != null) {
      values['artwork_path'] = artworkPath;
    }
    if (updateFolder) {
      values['folder_id'] = folderId;
    }
    if (isPinned != null) {
      values['is_pinned'] = isPinned ? 1 : 0;
    }
    final db = await _database.database;
    await db.update(
      'playlists',
      values,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> setPlaylistPinned(int id, {required bool pinned}) async {
    final db = await _database.database;
    await db.update(
      'playlists',
      <String, Object?>{
        'is_pinned': pinned ? 1 : 0,
        'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> deletePlaylist(int id) async {
    final db = await _database.database;
    await db.delete('playlists', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  Future<List<LibraryTrack>> loadPlaylistTracks(int playlistId) async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      '''
      SELECT t.*
      FROM playlist_entries pe
      INNER JOIN tracks t ON t.source_key = pe.track_source_key
      WHERE pe.playlist_id = ?
      ORDER BY pe.position_index ASC
      ''',
      <Object?>[playlistId],
    );
    return rows.map(_mapTrack).toList(growable: false);
  }

  Future<PlaylistAddResult> addTracksToPlaylist(
    int playlistId,
    Iterable<String> sourceKeys,
  ) async {
    final uniqueKeys = sourceKeys.where((k) => k.isNotEmpty).toSet().toList();
    if (uniqueKeys.isEmpty) {
      return const PlaylistAddResult(addedCount: 0, duplicateCount: 0);
    }

    final db = await _database.database;
    return db.transaction((txn) async {
      final existingRows = await txn.query(
        'playlist_entries',
        columns: <String>['track_source_key', 'position_index'],
        where: 'playlist_id = ?',
        whereArgs: <Object?>[playlistId],
      );
      final existingKeys = <String>{};
      var maxPos = -1;
      for (final row in existingRows) {
        final key = row['track_source_key'] as String?;
        final pos = (row['position_index'] as int?) ?? -1;
        if (key != null) existingKeys.add(key);
        if (pos > maxPos) maxPos = pos;
      }

      var added = 0;
      var duplicates = 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      final batch = txn.batch();

      for (final key in uniqueKeys) {
        if (existingKeys.contains(key)) {
          duplicates++;
          continue;
        }
        maxPos++;
        added++;
        batch.insert(
          'playlist_entries',
          <String, Object?>{
            'playlist_id': playlistId,
            'track_source_key': key,
            'position_index': maxPos,
            'added_at_ms': now,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }

      if (added > 0) {
        batch.update(
          'playlists',
          <String, Object?>{'updated_at_ms': now},
          where: 'id = ?',
          whereArgs: <Object?>[playlistId],
        );
        await batch.commit(noResult: true);
      }

      return PlaylistAddResult(addedCount: added, duplicateCount: duplicates);
    });
  }

  Future<void> removeTracksFromPlaylist(
    int playlistId,
    Iterable<String> sourceKeys,
  ) async {
    final keys = sourceKeys.where((k) => k.isNotEmpty).toSet().toList();
    if (keys.isEmpty) {
      return;
    }
    final db = await _database.database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final key in keys) {
        batch.delete(
          'playlist_entries',
          where: 'playlist_id = ? AND track_source_key = ?',
          whereArgs: <Object?>[playlistId, key],
        );
      }
      batch.update(
        'playlists',
        <String, Object?>{
          'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: <Object?>[playlistId],
      );
      await batch.commit(noResult: true);

      // Re-compact position indexes cleanly.
      final remaining = await txn.query(
        'playlist_entries',
        columns: <String>['track_source_key'],
        where: 'playlist_id = ?',
        whereArgs: <Object?>[playlistId],
        orderBy: 'position_index ASC',
      );
      final compact = txn.batch();
      for (var i = 0; i < remaining.length; i++) {
        compact.update(
          'playlist_entries',
          <String, Object?>{'position_index': i},
          where: 'playlist_id = ? AND track_source_key = ?',
          whereArgs: <Object?>[playlistId, remaining[i]['track_source_key']],
        );
      }
      await compact.commit(noResult: true);
    });
  }

  Future<void> reorderPlaylistTracks(
    int playlistId,
    List<String> orderedSourceKeys,
  ) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (var i = 0; i < orderedSourceKeys.length; i++) {
        batch.update(
          'playlist_entries',
          <String, Object?>{'position_index': i},
          where: 'playlist_id = ? AND track_source_key = ?',
          whereArgs: <Object?>[playlistId, orderedSourceKeys[i]],
        );
      }
      batch.update(
        'playlists',
        <String, Object?>{
          'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: <Object?>[playlistId],
      );
      await batch.commit(noResult: true);
    });
  }

  Future<void> recordPlayedTrack(
    String sourceKey, {
    int? playedAtMs,
    int maxEntries = 200,
  }) async {
    if (sourceKey.isEmpty) {
      return;
    }
    final timestamp = playedAtMs ?? DateTime.now().millisecondsSinceEpoch;
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.insert(
        'listening_history',
        <String, Object?>{
          'track_source_key': sourceKey,
          'played_at_ms': timestamp,
        },
      );
      // Trim oldest rows beyond maxEntries to keep DB compact.
      await txn.rawDelete(
        '''
        DELETE FROM listening_history
        WHERE id NOT IN (
          SELECT id FROM listening_history
          ORDER BY played_at_ms DESC
          LIMIT ?
        )
        ''',
        <Object?>[maxEntries],
      );
    });
  }

  Future<List<ListeningHistoryEntry>> loadRecentlyPlayed({
    int limit = 20,
  }) async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      '''
      SELECT t.*, MAX(h.played_at_ms) AS last_played_ms
      FROM listening_history h
      INNER JOIN tracks t ON t.source_key = h.track_source_key
      GROUP BY t.source_key
      ORDER BY last_played_ms DESC
      LIMIT ?
      ''',
      <Object?>[limit],
    );
    return rows
        .map(
          (row) => ListeningHistoryEntry(
            track: _mapTrack(row),
            playedAtMs: (row['last_played_ms'] as int?) ?? 0,
          ),
        )
        .toList(growable: false);
  }

  static LibraryTrack _mapTrack(Map<String, Object?> row) {
    final record = DbTrackRecord.fromMap(row);
    return LibraryTrack(
      id: record.id,
      sourceKey: record.sourceKey,
      mediaStoreId: record.mediaStoreId,
      contentUri: record.contentUri,
      filePath: record.filePath,
      folderPath: record.folderPath,
      title: record.title,
      artist: record.artist,
      album: record.album,
      duration: Duration(milliseconds: record.durationMs),
      trackNumber: record.trackNumber,
      genre: record.genre,
      artworkPath: record.artworkPath,
      dateAddedMs: record.dateAddedMs,
      dateModifiedMs: record.dateModifiedMs,
      fileSizeBytes: record.fileSizeBytes,
      isLiked: record.isLiked,
    );
  }
}
