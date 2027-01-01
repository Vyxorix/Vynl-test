import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/domain/metadata_sanitizer.dart';

/// Bridges SQLite persistence ([LibraryDatabase]) and domain models.
final class LocalLibraryRepository {
  const LocalLibraryRepository(this._database);

  final LibraryDatabase _database;

  Future<Map<String, DbTrackFingerprint>> fetchFingerprints() {
    return _database.fetchTrackFingerprints();
  }

  Future<void> applySyncDelta({
    required List<LibraryTrack> inserts,
    required List<LibraryTrack> updates,
    required List<String> removals,
    required int scanTimeMs,
    Map<String, Set<String>> protectedFieldsByPath =
        const <String, Set<String>>{},
  }) {
    return _database.applySyncDelta(
      inserts: inserts.map(_toDbRecord).toList(growable: false),
      updates: updates.map(_toDbRecord).toList(growable: false),
      removals: removals,
      scanTimeMs: scanTimeMs,
      protectedFieldsByPath: protectedFieldsByPath,
    );
  }

  Future<Set<String>> getUserEditedFields(String sourceKey) {
    return _database.getUserEditedFields(sourceKey);
  }

  Future<void> updateTrackMetadata({
    required String sourceKey,
    String? title,
    String? artist,
    String? album,
    String? genre,
    required Set<String> editedFields,
  }) async {
    String? computedAlbumKey;
    if (album != null || artist != null) {
      final current = await _database.database.then(
        (db) => db.query(
          'tracks',
          columns: <String>['album', 'artist'],
          where: 'source_key = ?',
          whereArgs: <Object?>[sourceKey],
          limit: 1,
        ),
      );
      if (current.isNotEmpty) {
        final effectiveAlbum =
            album ?? (current.first['album'] as String?) ?? '';
        final effectiveArtist =
            artist ?? (current.first['artist'] as String?) ?? '';
        computedAlbumKey =
            MetadataSanitizer.albumGroupKey(effectiveAlbum, effectiveArtist);
      }
    }
    await _database.updateTrackMetadataFields(
      sourceKey: sourceKey,
      title: title,
      artist: artist,
      album: album,
      albumKey: computedAlbumKey,
      genre: genre,
      markEditedFields: editedFields,
    );
  }

  Future<List<LibraryTrack>> queryTracks(LibraryQueryFilter filter) async {
    final statSortKey = switch (filter.sortBy) {
      LibrarySortOption.playCount => 'playCount',
      LibrarySortOption.listeningTime => 'listeningTime',
      _ => null,
    };
    final rows = await _database.queryTracks(
      searchQuery: filter.searchQuery,
      genre: filter.genre,
      likedOnly: filter.likedOnly,
      orderBy: _buildOrderBy(filter.sortBy, filter.direction),
      statSortKey: statSortKey,
      statAscending: filter.direction == SortDirection.ascending,
    );
    return rows.map(_toDomainTrack).toList(growable: false);
  }

  Future<List<LibraryTrack>> queryRecentlyAdded({int limit = 8}) async {
    final rows = await _database.queryTracks(
      orderBy: 'date_added_ms DESC, title COLLATE NOCASE ASC',
      limit: limit,
    );
    return rows.map(_toDomainTrack).toList(growable: false);
  }

  Future<List<LibraryTrack>> queryLikedTracks({int limit = 20}) async {
    final rows = await _database.queryTracks(
      likedOnly: true,
      orderBy: 'title COLLATE NOCASE ASC',
      limit: limit,
    );
    return rows.map(_toDomainTrack).toList(growable: false);
  }

  Future<List<LibraryAlbum>> queryAlbums({
    String searchQuery = '',
    SortDirection direction = SortDirection.ascending,
  }) async {
    final rows = await _database.queryAlbumAggregates(
      searchQuery: searchQuery,
      ascending: direction == SortDirection.ascending,
    );
    return rows
        .map(
          (row) => LibraryAlbum(
            albumKey: (row['album_key'] as String?) ?? '',
            name: (row['album_name'] as String?) ??
                MetadataSanitizer.fallbackAlbum,
            artist: (row['primary_artist'] as String?) ??
                MetadataSanitizer.fallbackArtist,
            trackCount: (row['track_count'] as int?) ?? 0,
            totalDuration: Duration(
              milliseconds: (row['total_duration_ms'] as int?) ?? 0,
            ),
            artworkPath: row['artwork_path'] as String?,
          ),
        )
        .toList(growable: false);
  }

  Future<List<LibraryTrack>> queryTracksForAlbum(String albumKey) async {
    final rows = await _database.queryTracks(
      albumKey: albumKey,
      orderBy: 'CASE WHEN track_number IS NULL THEN 1 ELSE 0 END ASC, '
          'track_number ASC, title COLLATE NOCASE ASC',
    );
    return rows.map(_toDomainTrack).toList(growable: false);
  }

  Future<List<LibraryArtist>> queryArtists({
    String searchQuery = '',
    SortDirection direction = SortDirection.ascending,
  }) async {
    final rows = await _database.queryArtistAggregates(
      searchQuery: searchQuery,
      ascending: direction == SortDirection.ascending,
    );
    return rows
        .map(
          (row) => LibraryArtist(
            name: (row['artist_name'] as String?) ??
                MetadataSanitizer.fallbackArtist,
            trackCount: (row['track_count'] as int?) ?? 0,
            albumCount: (row['album_count'] as int?) ?? 0,
            artworkPath: row['artwork_path'] as String?,
          ),
        )
        .toList(growable: false);
  }

  Future<List<LibraryTrack>> queryTracksForArtist(String artistName) async {
    final rows = await _database.queryTracks(
      artistName: artistName,
      orderBy: 'album COLLATE NOCASE ASC, '
          'CASE WHEN track_number IS NULL THEN 1 ELSE 0 END ASC, '
          'track_number ASC, title COLLATE NOCASE ASC',
    );
    return rows.map(_toDomainTrack).toList(growable: false);
  }

  Future<List<String>> queryGenres() => _database.queryGenres();

  Future<int> countTracks({bool likedOnly = false}) {
    return _database.countTracks(likedOnly: likedOnly);
  }

  Future<void> setTrackLiked(String sourceKey, bool isLiked) {
    return _database.setTrackLiked(sourceKey, isLiked);
  }

  Future<Set<String>> getExcludedFolders() => _database.getExcludedFolders();

  Future<void> setFolderExcluded(String folderPath, {required bool excluded}) {
    final normalized = MetadataSanitizer.normalizeFolderPath(folderPath);
    return _database.setFolderExcluded(
      normalized,
      excluded: excluded,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<void> setAllFoldersExcluded(
    Iterable<String> folderPaths, {
    required bool excluded,
  }) {
    final normalized =
        folderPaths.map(MetadataSanitizer.normalizeFolderPath).toSet();
    return _database.setAllFoldersExcluded(
      normalized,
      excluded: excluded,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<List<AudioFolderInfo>> queryFolders({
    Set<String> discoveredFolders = const <String>{},
  }) async {
    final countsRows = await _database.queryFolderCounts();
    final excluded = await _database.getExcludedFolders();
    final countsByFolder = <String, int>{};

    for (final row in countsRows) {
      final path = row['folder_path'] as String?;
      if (path != null && path.isNotEmpty) {
        countsByFolder[MetadataSanitizer.normalizeFolderPath(path)] =
            (row['track_count'] as int?) ?? 0;
      }
    }

    final allFolders = <String>{
      ...countsByFolder.keys,
      ...discoveredFolders.map(MetadataSanitizer.normalizeFolderPath),
      ...excluded.map(MetadataSanitizer.normalizeFolderPath),
    }.toList(growable: false)
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return allFolders
        .map(
          (folder) => AudioFolderInfo(
            folderPath: folder,
            folderName: MetadataSanitizer.folderDisplayName(folder),
            trackCount: countsByFolder[folder] ?? 0,
            isExcluded: MetadataSanitizer.isPathExcluded(folder, excluded),
          ),
        )
        .toList(growable: false);
  }

  Future<int> deleteTracksBySourceKeys(List<String> sourceKeys) {
    return _database.deleteTracksBySourceKeys(sourceKeys);
  }

  Future<int?> getLastScanTimeMs() => _database.getLastScanTimeMs();

  static String _buildOrderBy(
    LibrarySortOption sortBy,
    SortDirection direction,
  ) {
    final dir = direction == SortDirection.ascending ? 'ASC' : 'DESC';
    return switch (sortBy) {
      LibrarySortOption.title => 'title COLLATE NOCASE $dir',
      LibrarySortOption.artist =>
        'artist COLLATE NOCASE $dir, title COLLATE NOCASE ASC',
      LibrarySortOption.album => 'album COLLATE NOCASE $dir, '
          'CASE WHEN track_number IS NULL THEN 1 ELSE 0 END ASC, '
          'track_number ASC, title COLLATE NOCASE ASC',
      LibrarySortOption.duration =>
        'duration_ms $dir, title COLLATE NOCASE ASC',
      LibrarySortOption.dateAdded =>
        'date_added_ms $dir, title COLLATE NOCASE ASC',
      LibrarySortOption.trackNumber =>
        'CASE WHEN track_number IS NULL THEN 1 ELSE 0 END ASC, '
            'track_number $dir, title COLLATE NOCASE ASC',
      LibrarySortOption.playCount ||
      LibrarySortOption.listeningTime =>
        'title COLLATE NOCASE ASC',
    };
  }

  static LibraryTrack _toDomainTrack(DbTrackRecord record) {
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

  static DbTrackRecord _toDbRecord(LibraryTrack track) {
    return DbTrackRecord(
      id: track.id ?? 0,
      sourceKey: track.sourceKey,
      mediaStoreId: track.mediaStoreId,
      contentUri: track.contentUri,
      filePath: track.filePath,
      folderPath: track.folderPath,
      title: track.title,
      artist: track.artist,
      album: track.album,
      albumKey: MetadataSanitizer.albumGroupKey(track.album, track.artist),
      durationMs: track.duration.inMilliseconds,
      trackNumber: track.trackNumber,
      genre: track.genre,
      artworkPath: track.artworkPath,
      dateAddedMs: track.dateAddedMs,
      dateModifiedMs: track.dateModifiedMs,
      fileSizeBytes: track.fileSizeBytes,
      isLiked: track.isLiked,
    );
  }
}
