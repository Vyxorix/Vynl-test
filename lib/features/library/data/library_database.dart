import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Internal database fingerprint used by incremental scan diffing.
final class DbTrackFingerprint {
  const DbTrackFingerprint({
    required this.filePath,
    required this.dateModifiedMs,
    required this.fileSizeBytes,
    required this.artworkPath,
    required this.isLiked,
    this.userEditedFields = const <String>{},
  });

  final String filePath;
  final int dateModifiedMs;
  final int fileSizeBytes;
  final String? artworkPath;
  final bool isLiked;
  final Set<String> userEditedFields;
}

/// Internal database row representation kept isolated inside `data/`.
final class DbTrackRecord {
  const DbTrackRecord({
    required this.id,
    required this.sourceKey,
    required this.mediaStoreId,
    required this.contentUri,
    required this.filePath,
    required this.folderPath,
    required this.title,
    required this.artist,
    required this.album,
    required this.albumKey,
    required this.durationMs,
    required this.trackNumber,
    required this.genre,
    required this.artworkPath,
    required this.dateAddedMs,
    required this.dateModifiedMs,
    required this.fileSizeBytes,
    required this.isLiked,
  });

  factory DbTrackRecord.fromMap(Map<String, Object?> row) {
    return DbTrackRecord(
      id: (row['id'] as int?) ?? 0,
      sourceKey: (row['source_key'] as String?) ?? '',
      mediaStoreId: row['media_store_id'] as int?,
      contentUri: (row['content_uri'] as String?) ?? '',
      filePath: (row['file_path'] as String?) ?? '',
      folderPath: (row['folder_path'] as String?) ?? '/',
      title: (row['title'] as String?) ?? '',
      artist: (row['artist'] as String?) ?? '',
      album: (row['album'] as String?) ?? '',
      albumKey: (row['album_key'] as String?) ?? '',
      durationMs: (row['duration_ms'] as int?) ?? 0,
      trackNumber: row['track_number'] as int?,
      genre: row['genre'] as String?,
      artworkPath: row['artwork_path'] as String?,
      dateAddedMs: (row['date_added_ms'] as int?) ?? 0,
      dateModifiedMs: (row['date_modified_ms'] as int?) ?? 0,
      fileSizeBytes: (row['file_size_bytes'] as int?) ?? 0,
      isLiked: ((row['is_liked'] as int?) ?? 0) == 1,
    );
  }

  final int id;
  final String sourceKey;
  final int? mediaStoreId;
  final String contentUri;
  final String filePath;
  final String folderPath;
  final String title;
  final String artist;
  final String album;
  final String albumKey;
  final int durationMs;
  final int? trackNumber;
  final String? genre;
  final String? artworkPath;
  final int dateAddedMs;
  final int dateModifiedMs;
  final int fileSizeBytes;
  final bool isLiked;

  Map<String, Object?> toInsertMap(int lastScannedMs) {
    return <String, Object?>{
      'source_key': sourceKey,
      'media_store_id': mediaStoreId,
      'content_uri': contentUri,
      'file_path': filePath,
      'folder_path': folderPath,
      'title': title,
      'artist': artist,
      'album': album,
      'album_key': albumKey,
      'duration_ms': durationMs,
      'track_number': trackNumber,
      'genre': genre,
      'artwork_path': artworkPath,
      'date_added_ms': dateAddedMs,
      'date_modified_ms': dateModifiedMs,
      'file_size_bytes': fileSizeBytes,
      'is_liked': isLiked ? 1 : 0,
      'last_scanned_ms': lastScannedMs,
    };
  }

  Map<String, Object?> toUpdateMap(int lastScannedMs) {
    return <String, Object?>{
      'source_key': sourceKey,
      'media_store_id': mediaStoreId,
      'content_uri': contentUri,
      'folder_path': folderPath,
      'title': title,
      'artist': artist,
      'album': album,
      'album_key': albumKey,
      'duration_ms': durationMs,
      'track_number': trackNumber,
      'genre': genre,
      'artwork_path': artworkPath,
      'date_added_ms': dateAddedMs,
      'date_modified_ms': dateModifiedMs,
      'file_size_bytes': fileSizeBytes,
      'last_scanned_ms': lastScannedMs,
    };
  }
}

/// On-device SQLite persistence engine for indexed local music metadata.
final class LibraryDatabase {
  LibraryDatabase._(this._dbPath, {this.singleInstance = true});

  static const int schemaVersion = 10;
  static const String defaultFileName = 'vynl_library.db';
  static const String _keyLastScanMs = 'last_scan_ms';

  final String _dbPath;
  final bool singleInstance;
  Database? _database;

  static Future<LibraryDatabase> openDefault() async {
    final dbDir = await getDatabasesPath();
    final fullPath = p.join(dbDir, defaultFileName);
    return openAtPath(fullPath);
  }

  static Future<LibraryDatabase> openAtPath(
    String path, {
    bool singleInstance = true,
  }) async {
    final instance = LibraryDatabase._(path, singleInstance: singleInstance);
    await instance.database;
    return instance;
  }

  static Future<LibraryDatabase> openInMemory() async {
    final instance = LibraryDatabase._(
      inMemoryDatabasePath,
      singleInstance: false,
    );
    await instance.database;
    return instance;
  }

  Future<Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }

    final opened = await openDatabase(
      _dbPath,
      version: schemaVersion,
      singleInstance: singleInstance,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createSchemaV1(db);
        await _createQueueTableV2(db);
        await _createPhase4TablesV3(db);
        await _createDownloadsTableV4(db);
        await _createLyricsAndMetadataV5(db, includeColumn: false);
        await _createListeningEventsV6(db);
        await _createBookmarksTableV7(db);
        await _createAnnotationsTableV8(db);
        await _createOnlineCacheTablesV9(db);
        await _createOnlineLibraryTablesV10(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createQueueTableV2(db);
        }
        if (oldVersion < 3) {
          await _createPhase4TablesV3(db);
        }
        if (oldVersion < 4) {
          await _createDownloadsTableV4(db);
        }
        if (oldVersion < 5) {
          await _createLyricsAndMetadataV5(db, includeColumn: true);
        }
        if (oldVersion < 6) {
          await _createListeningEventsV6(db);
        }
        if (oldVersion < 7) {
          await _createBookmarksTableV7(db);
        }
        if (oldVersion < 8) {
          await _createAnnotationsTableV8(db);
        }
        if (oldVersion < 9) {
          await _createOnlineCacheTablesV9(db);
        }
        if (oldVersion < 10) {
          await _createOnlineLibraryTablesV10(db);
        }
      },
    );
    _database = opened;
    return opened;
  }

  Future<void> _createSchemaV1(Database db) async {
    await db.execute('''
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
        last_scanned_ms INTEGER NOT NULL,
        user_edited_fields TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute('''
      CREATE TABLE excluded_folders (
        folder_path TEXT PRIMARY KEY,
        added_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE scan_state (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_tracks_title ON tracks(title COLLATE NOCASE)',
    );
    await db.execute(
      'CREATE INDEX idx_tracks_artist ON tracks(artist COLLATE NOCASE)',
    );
    await db.execute(
      'CREATE INDEX idx_tracks_album ON tracks(album COLLATE NOCASE)',
    );
    await db.execute(
      'CREATE INDEX idx_tracks_album_key ON tracks(album_key)',
    );
    await db.execute(
      'CREATE INDEX idx_tracks_folder ON tracks(folder_path)',
    );
    await db.execute(
      'CREATE INDEX idx_tracks_liked ON tracks(is_liked)',
    );
  }

  Future<void> _createQueueTableV2(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS queue_snapshots (
        position_index INTEGER PRIMARY KEY,
        track_json TEXT NOT NULL
      )
    ''');
  }

  Future<List<String>> loadQueueSnapshot() async {
    final db = await database;
    final rows = await db.query(
      'queue_snapshots',
      columns: <String>['track_json'],
      orderBy: 'position_index ASC',
    );
    return rows
        .map((row) => row['track_json'] as String?)
        .whereType<String>()
        .toList(growable: false);
  }

  Future<void> saveQueueSnapshot(List<String> encodedTracks) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('queue_snapshots');
      final batch = txn.batch();
      for (var i = 0; i < encodedTracks.length; i++) {
        batch.insert(
          'queue_snapshots',
          <String, Object?>{
            'position_index': i,
            'track_json': encodedTracks[i],
          },
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> clearQueueSnapshot() async {
    final db = await database;
    await db.delete('queue_snapshots');
  }

  Future<void> _createPhase4TablesV3(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS playlist_folders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE COLLATE NOCASE,
        created_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS playlists (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        artwork_path TEXT,
        folder_id INTEGER REFERENCES playlist_folders(id) ON DELETE SET NULL,
        is_pinned INTEGER NOT NULL DEFAULT 0,
        created_at_ms INTEGER NOT NULL,
        updated_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS playlist_entries (
        playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
        track_source_key TEXT NOT NULL,
        position_index INTEGER NOT NULL,
        added_at_ms INTEGER NOT NULL,
        PRIMARY KEY (playlist_id, track_source_key)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_playlist_entries_order '
      'ON playlist_entries(playlist_id, position_index)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS listening_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        track_source_key TEXT NOT NULL,
        played_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_listening_history_time '
      'ON listening_history(played_at_ms DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_listening_history_track '
      'ON listening_history(track_source_key)',
    );
  }

  Future<void> _createDownloadsTableV4(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS downloads (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        source_id TEXT NOT NULL,
        track_id TEXT NOT NULL,
        title TEXT NOT NULL,
        artist TEXT NOT NULL,
        album TEXT NOT NULL DEFAULT '',
        duration_ms INTEGER NOT NULL DEFAULT 0,
        destination_path TEXT NOT NULL,
        temp_path TEXT NOT NULL,
        bytes_downloaded INTEGER NOT NULL DEFAULT 0,
        total_bytes INTEGER,
        expected_sha256 TEXT,
        actual_sha256 TEXT,
        status TEXT NOT NULL,
        error_message TEXT,
        supports_pause_resume INTEGER NOT NULL DEFAULT 0,
        requires_network INTEGER NOT NULL DEFAULT 1,
        created_at_ms INTEGER NOT NULL,
        updated_at_ms INTEGER NOT NULL,
        UNIQUE(source_id, track_id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_downloads_status '
      'ON downloads(status, updated_at_ms DESC)',
    );
  }

  Future<void> _createLyricsAndMetadataV5(
    Database db, {
    required bool includeColumn,
  }) async {
    if (includeColumn) {
      await db.execute(
        "ALTER TABLE tracks ADD COLUMN user_edited_fields TEXT NOT NULL DEFAULT ''",
      );
    }
    await db.execute('''
      CREATE TABLE IF NOT EXISTS lyrics (
        track_source_key TEXT PRIMARY KEY,
        source_name TEXT NOT NULL,
        source_id TEXT,
        synced_lrc TEXT,
        plain_lyrics TEXT,
        translation_lrc TEXT,
        translation_label TEXT,
        is_instrumental INTEGER NOT NULL DEFAULT 0,
        is_user_edited INTEGER NOT NULL DEFAULT 0,
        offset_ms INTEGER NOT NULL DEFAULT 0,
        fetched_at_ms INTEGER NOT NULL,
        updated_at_ms INTEGER NOT NULL
      )
    ''');
  }

  Future<void> _createListeningEventsV6(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS listening_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id TEXT NOT NULL,
        track_source_key TEXT NOT NULL,
        title TEXT NOT NULL,
        artist TEXT NOT NULL,
        album TEXT NOT NULL DEFAULT '',
        genre TEXT,
        source_label TEXT NOT NULL DEFAULT 'Local',
        listened_ms INTEGER NOT NULL DEFAULT 0,
        track_duration_ms INTEGER NOT NULL DEFAULT 0,
        was_skipped INTEGER NOT NULL DEFAULT 0,
        completed INTEGER NOT NULL DEFAULT 0,
        started_at_ms INTEGER NOT NULL,
        ended_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_listening_events_started '
      'ON listening_events(started_at_ms DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_listening_events_track '
      'ON listening_events(track_source_key)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_listening_events_session '
      'ON listening_events(session_id)',
    );
  }

  Future<void> _createBookmarksTableV7(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS track_bookmarks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        track_source_key TEXT NOT NULL,
        position_ms INTEGER NOT NULL,
        label TEXT NOT NULL DEFAULT '',
        created_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_track_bookmarks_key '
      'ON track_bookmarks(track_source_key, position_ms ASC)',
    );
  }

  Future<void> _createAnnotationsTableV8(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS track_annotations (
        track_source_key TEXT PRIMARY KEY,
        rating INTEGER NOT NULL DEFAULT 0,
        notes TEXT NOT NULL DEFAULT '',
        tags TEXT NOT NULL DEFAULT '',
        updated_at_ms INTEGER NOT NULL
      )
    ''');
  }

  Future<void> _createOnlineCacheTablesV9(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS online_track_cache (
        track_url TEXT PRIMARY KEY,
        video_id TEXT NOT NULL,
        title TEXT NOT NULL,
        artist TEXT NOT NULL,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        thumbnail_url TEXT,
        local_thumb_path TEXT,
        cached_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS online_playlist_cache (
        playlist_url TEXT PRIMARY KEY,
        playlist_id TEXT NOT NULL,
        title TEXT NOT NULL,
        uploader TEXT NOT NULL,
        stream_count INTEGER NOT NULL DEFAULT 0,
        thumbnail_url TEXT,
        local_thumb_path TEXT,
        items_json TEXT,
        cached_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS online_recommendations_cache (
        cache_key TEXT PRIMARY KEY,
        payload_json TEXT NOT NULL,
        updated_at_ms INTEGER NOT NULL
      )
    ''');
  }

  Future<void> _createOnlineLibraryTablesV10(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS online_liked_tracks (
        track_id TEXT PRIMARY KEY,
        url TEXT NOT NULL UNIQUE,
        title TEXT NOT NULL,
        artist TEXT NOT NULL,
        artist_url TEXT,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        thumbnail_url TEXT,
        local_thumb_path TEXT,
        liked_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS online_playlists (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        source_url TEXT,
        uploader TEXT NOT NULL DEFAULT 'Online',
        thumbnail_url TEXT,
        custom_artwork_path TEXT,
        is_artist_playlist INTEGER NOT NULL DEFAULT 0,
        created_at_ms INTEGER NOT NULL,
        updated_at_ms INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS online_playlist_entries (
        playlist_id TEXT NOT NULL REFERENCES online_playlists(id) ON DELETE CASCADE,
        track_id TEXT NOT NULL,
        url TEXT NOT NULL,
        title TEXT NOT NULL,
        artist TEXT NOT NULL,
        artist_url TEXT,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        thumbnail_url TEXT,
        local_thumb_path TEXT,
        position_index INTEGER NOT NULL,
        added_at_ms INTEGER NOT NULL,
        PRIMARY KEY (playlist_id, track_id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_online_playlist_entries_order '
      'ON online_playlist_entries(playlist_id, position_index)',
    );
  }

  Future<List<DbTrackRecord>> querySmartPlaylistTracks(String ruleName) async {
    final db = await database;
    final List<Map<String, Object?>> rows;
    switch (ruleName) {
      case 'neverPlayed':
        rows = await db.rawQuery('''
          SELECT t.*
          FROM tracks t
          LEFT JOIN listening_history h ON h.track_source_key = t.source_key
          LEFT JOIN listening_events e ON e.track_source_key = t.source_key
          WHERE h.id IS NULL AND e.id IS NULL
          ORDER BY t.title COLLATE NOCASE ASC
          LIMIT 200
        ''');
      case 'mostPlayedMonth':
        final cutoff = DateTime.now()
            .subtract(const Duration(days: 30))
            .millisecondsSinceEpoch;
        rows = await db.rawQuery(
          '''
          SELECT t.*, COUNT(e.id) AS play_cnt, COALESCE(SUM(e.listened_ms), 0) AS total_ms
          FROM tracks t
          INNER JOIN listening_events e ON e.track_source_key = t.source_key
          WHERE e.started_at_ms >= ?
          GROUP BY t.source_key
          ORDER BY play_cnt DESC, total_ms DESC, t.title COLLATE NOCASE ASC
          LIMIT 50
          ''',
          <Object?>[cutoff],
        );
      case 'recentlyAdded':
        rows = await db.query(
          'tracks',
          orderBy: 'date_added_ms DESC, title COLLATE NOCASE ASC',
          limit: 50,
        );
      case 'longTracks':
        rows = await db.query(
          'tracks',
          where: 'duration_ms >= ?',
          whereArgs: <Object?>[6 * 60 * 1000],
          orderBy: 'duration_ms DESC, title COLLATE NOCASE ASC',
          limit: 100,
        );
      case 'losslessAudio':
        rows = await db.rawQuery('''
          SELECT * FROM tracks
          WHERE LOWER(file_path) LIKE '%.flac'
             OR LOWER(file_path) LIKE '%.wav'
             OR LOWER(file_path) LIKE '%.alac'
             OR LOWER(file_path) LIKE '%.aiff'
             OR LOWER(file_path) LIKE '%.wv'
             OR LOWER(file_path) LIKE '%.ape'
             OR LOWER(file_path) LIKE '%.dsf'
             OR LOWER(file_path) LIKE '%.dff'
          ORDER BY title COLLATE NOCASE ASC
          LIMIT 200
        ''');
      default:
        return const <DbTrackRecord>[];
    }
    return rows.map(DbTrackRecord.fromMap).toList(growable: false);
  }

  static Set<String> parseEditedFields(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const <String>{};
    }
    return raw
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toSet();
  }

  Future<Set<String>> getUserEditedFields(String sourceKey) async {
    final db = await database;
    final rows = await db.query(
      'tracks',
      columns: <String>['user_edited_fields'],
      where: 'source_key = ?',
      whereArgs: <Object?>[sourceKey],
      limit: 1,
    );
    if (rows.isEmpty) {
      return const <String>{};
    }
    return parseEditedFields(rows.first['user_edited_fields'] as String?);
  }

  Future<void> updateTrackMetadataFields({
    required String sourceKey,
    String? title,
    String? artist,
    String? album,
    String? albumKey,
    String? genre,
    required Set<String> markEditedFields,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'tracks',
        columns: <String>['user_edited_fields'],
        where: 'source_key = ?',
        whereArgs: <Object?>[sourceKey],
        limit: 1,
      );
      final existing = rows.isEmpty
          ? const <String>{}
          : parseEditedFields(rows.first['user_edited_fields'] as String?);
      final merged = <String>{...existing, ...markEditedFields}.toList()
        ..sort();
      final values = <String, Object?>{
        'user_edited_fields': merged.join(','),
        if (title != null) 'title': title,
        if (artist != null) 'artist': artist,
        if (album != null) 'album': album,
        if (albumKey != null) 'album_key': albumKey,
        if (genre != null) 'genre': genre,
      };
      await txn.update(
        'tracks',
        values,
        where: 'source_key = ?',
        whereArgs: <Object?>[sourceKey],
      );
    });
  }

  Future<Map<String, DbTrackFingerprint>> fetchTrackFingerprints() async {
    final db = await database;
    final rows = await db.query(
      'tracks',
      columns: <String>[
        'file_path',
        'date_modified_ms',
        'file_size_bytes',
        'artwork_path',
        'is_liked',
        'user_edited_fields',
      ],
    );

    final result = <String, DbTrackFingerprint>{};
    for (final row in rows) {
      final path = row['file_path'] as String?;
      if (path == null || path.isEmpty) {
        continue;
      }
      result[path] = DbTrackFingerprint(
        filePath: path,
        dateModifiedMs: (row['date_modified_ms'] as int?) ?? 0,
        fileSizeBytes: (row['file_size_bytes'] as int?) ?? 0,
        artworkPath: row['artwork_path'] as String?,
        isLiked: ((row['is_liked'] as int?) ?? 0) == 1,
        userEditedFields: parseEditedFields(
          row['user_edited_fields'] as String?,
        ),
      );
    }
    return result;
  }

  Future<void> applySyncDelta({
    required List<DbTrackRecord> inserts,
    required List<DbTrackRecord> updates,
    required List<String> removals,
    required int scanTimeMs,
    Map<String, Set<String>> protectedFieldsByPath =
        const <String, Set<String>>{},
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final record in inserts) {
        batch.insert(
          'tracks',
          record.toInsertMap(scanTimeMs),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      for (final record in updates) {
        final updateMap = record.toUpdateMap(scanTimeMs);
        final protected = protectedFieldsByPath[record.filePath];
        if (protected != null && protected.isNotEmpty) {
          for (final field in protected) {
            updateMap.remove(field);
          }
          if (protected.contains('album') || protected.contains('artist')) {
            updateMap.remove('album_key');
          }
        }
        batch.update(
          'tracks',
          updateMap,
          where: 'file_path = ?',
          whereArgs: <Object?>[record.filePath],
        );
      }
      for (final path in removals) {
        batch.delete(
          'tracks',
          where: 'file_path = ?',
          whereArgs: <Object?>[path],
        );
      }
      batch.insert(
        'scan_state',
        <String, Object?>{
          'key': _keyLastScanMs,
          'value': scanTimeMs.toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await batch.commit(noResult: true);
    });
  }

  Future<List<DbTrackRecord>> queryTracks({
    String searchQuery = '',
    String? genre,
    bool likedOnly = false,
    String? albumKey,
    String? artistName,
    String orderBy = 'title COLLATE NOCASE ASC',
    String? statSortKey,
    bool statAscending = true,
    int? limit,
  }) async {
    final db = await database;
    final whereClauses = <String>[];
    final whereArgs = <Object?>[];

    final trimmedQuery = searchQuery.trim();
    if (trimmedQuery.isNotEmpty) {
      final likePattern = '%$trimmedQuery%';
      whereClauses.add(
        '(t.title LIKE ? OR t.artist LIKE ? OR t.album LIKE ? OR t.genre LIKE ?)',
      );
      whereArgs.addAll(<Object?>[
        likePattern,
        likePattern,
        likePattern,
        likePattern,
      ]);
    }

    if (genre != null && genre.trim().isNotEmpty) {
      whereClauses.add('t.genre = ?');
      whereArgs.add(genre.trim());
    }

    if (likedOnly) {
      whereClauses.add('t.is_liked = 1');
    }

    if (albumKey != null && albumKey.isNotEmpty) {
      whereClauses.add('t.album_key = ?');
      whereArgs.add(albumKey);
    }

    if (artistName != null && artistName.isNotEmpty) {
      whereClauses.add('t.artist = ?');
      whereArgs.add(artistName);
    }

    if (statSortKey == 'playCount' || statSortKey == 'listeningTime') {
      final dir = statAscending ? 'ASC' : 'DESC';
      final metric = statSortKey == 'playCount' ? 'play_cnt' : 'listen_ms';
      final whereSql =
          whereClauses.isEmpty ? '' : 'WHERE ${whereClauses.join(' AND ')}';
      final limitSql = limit != null ? 'LIMIT $limit' : '';
      final rows = await db.rawQuery(
        '''
        SELECT
          t.*,
          COALESCE(s.play_cnt, 0) AS play_cnt,
          COALESCE(s.listen_ms, 0) AS listen_ms
        FROM tracks t
        LEFT JOIN (
          SELECT
            track_source_key,
            COUNT(*) AS play_cnt,
            SUM(listened_ms) AS listen_ms
          FROM listening_events
          GROUP BY track_source_key
        ) s ON s.track_source_key = t.source_key
        $whereSql
        ORDER BY $metric $dir, t.title COLLATE NOCASE ASC
        $limitSql
        ''',
        whereArgs,
      );
      return rows.map(DbTrackRecord.fromMap).toList(growable: false);
    }

    final rows = await db.query(
      'tracks t',
      where: whereClauses.isEmpty ? null : whereClauses.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: orderBy,
      limit: limit,
    );

    return rows.map(DbTrackRecord.fromMap).toList(growable: false);
  }

  Future<List<Map<String, Object?>>> queryAlbumAggregates({
    String searchQuery = '',
    bool ascending = true,
  }) async {
    final db = await database;
    final trimmed = searchQuery.trim();
    final where = trimmed.isEmpty ? '' : 'WHERE album LIKE ? OR artist LIKE ?';
    final args =
        trimmed.isEmpty ? <Object?>[] : <Object?>['%$trimmed%', '%$trimmed%'];
    final dir = ascending ? 'ASC' : 'DESC';

    return db.rawQuery(
      '''
      SELECT
        album_key,
        album AS album_name,
        MIN(artist) AS primary_artist,
        COUNT(*) AS track_count,
        SUM(duration_ms) AS total_duration_ms,
        MAX(artwork_path) AS artwork_path
      FROM tracks
      $where
      GROUP BY album_key
      ORDER BY album COLLATE NOCASE $dir, primary_artist COLLATE NOCASE $dir
      ''',
      args,
    );
  }

  Future<List<Map<String, Object?>>> queryArtistAggregates({
    String searchQuery = '',
    bool ascending = true,
  }) async {
    final db = await database;
    final trimmed = searchQuery.trim();
    final where = trimmed.isEmpty ? '' : 'WHERE artist LIKE ?';
    final args = trimmed.isEmpty ? <Object?>[] : <Object?>['%$trimmed%'];
    final dir = ascending ? 'ASC' : 'DESC';

    return db.rawQuery(
      '''
      SELECT
        artist AS artist_name,
        COUNT(*) AS track_count,
        COUNT(DISTINCT album_key) AS album_count,
        MAX(artwork_path) AS artwork_path
      FROM tracks
      $where
      GROUP BY artist
      ORDER BY artist COLLATE NOCASE $dir
      ''',
      args,
    );
  }

  Future<List<Map<String, Object?>>> queryFolderCounts() async {
    final db = await database;
    return db.rawQuery('''
      SELECT folder_path, COUNT(*) AS track_count
      FROM tracks
      GROUP BY folder_path
      ORDER BY folder_path COLLATE NOCASE ASC
    ''');
  }

  Future<List<String>> queryGenres() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT DISTINCT genre
      FROM tracks
      WHERE genre IS NOT NULL AND TRIM(genre) != ''
      ORDER BY genre COLLATE NOCASE ASC
    ''');
    return rows
        .map((row) => row['genre'] as String?)
        .whereType<String>()
        .toList(growable: false);
  }

  Future<int> countTracks({bool likedOnly = false}) async {
    final db = await database;
    final where = likedOnly ? 'WHERE is_liked = 1' : '';
    final rows = await db.rawQuery('SELECT COUNT(*) AS cnt FROM tracks $where');
    if (rows.isEmpty) {
      return 0;
    }
    return (rows.first['cnt'] as int?) ?? 0;
  }

  Future<void> setTrackLiked(String sourceKey, bool isLiked) async {
    final db = await database;
    await db.update(
      'tracks',
      <String, Object?>{'is_liked': isLiked ? 1 : 0},
      where: 'source_key = ?',
      whereArgs: <Object?>[sourceKey],
    );
  }

  Future<void> clearArtworkPaths() async {
    final db = await database;
    await db.rawUpdate(
      'UPDATE tracks SET artwork_path = NULL WHERE artwork_path IS NOT NULL',
    );
  }

  Future<Set<String>> getExcludedFolders() async {
    final db = await database;
    final rows = await db.query(
      'excluded_folders',
      orderBy: 'folder_path COLLATE NOCASE ASC',
    );
    return rows
        .map((row) => row['folder_path'] as String?)
        .whereType<String>()
        .toSet();
  }

  Future<void> setFolderExcluded(
    String folderPath, {
    required bool excluded,
    required int nowMs,
  }) async {
    final db = await database;
    if (excluded) {
      await db.insert(
        'excluded_folders',
        <String, Object?>{
          'folder_path': folderPath,
          'added_at_ms': nowMs,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } else {
      await db.delete(
        'excluded_folders',
        where: 'folder_path = ?',
        whereArgs: <Object?>[folderPath],
      );
    }
  }

  Future<void> setAllFoldersExcluded(
    Iterable<String> folderPaths, {
    required bool excluded,
    required int nowMs,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      if (!excluded) {
        await txn.delete('excluded_folders');
        return;
      }
      final batch = txn.batch();
      for (final folderPath in folderPaths) {
        batch.insert(
          'excluded_folders',
          <String, Object?>{
            'folder_path': folderPath,
            'added_at_ms': nowMs,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<int> deleteTracksBySourceKeys(List<String> sourceKeys) async {
    if (sourceKeys.isEmpty) {
      return 0;
    }
    final db = await database;
    var deleted = 0;
    await db.transaction((txn) async {
      for (final key in sourceKeys) {
        deleted += await txn.delete(
          'tracks',
          where: 'source_key = ?',
          whereArgs: <Object?>[key],
        );
      }
    });
    return deleted;
  }

  Future<int?> getLastScanTimeMs() async {
    final db = await database;
    final rows = await db.query(
      'scan_state',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>[_keyLastScanMs],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    final raw = rows.first['value'] as String?;
    return raw == null ? null : int.tryParse(raw);
  }

  Future<void> close() async {
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
