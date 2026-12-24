import 'package:sqflite/sqflite.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/library/data/library_database.dart';

/// SQLite persistence layer for the `downloads` queue introduced in schema v4.
final class DownloadRepository {
  const DownloadRepository(this._database);

  final LibraryDatabase _database;

  Future<List<DownloadRecord>> listAll() async {
    final db = await _database.database;
    final rows = await db.query(
      'downloads',
      orderBy: 'updated_at_ms DESC, id DESC',
    );
    return rows.map(_fromMap).toList(growable: false);
  }

  Future<DownloadRecord?> findById(int id) async {
    final db = await _database.database;
    final rows = await db.query(
      'downloads',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return _fromMap(rows.first);
  }

  Future<DownloadRecord?> findBySourceAndTrack(
    String sourceId,
    String trackId,
  ) async {
    final db = await _database.database;
    final rows = await db.query(
      'downloads',
      where: 'source_id = ? AND track_id = ?',
      whereArgs: <Object?>[sourceId, trackId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return _fromMap(rows.first);
  }

  Future<Set<String>> listCompletedTrackKeys() async {
    final db = await _database.database;
    final rows = await db.query(
      'downloads',
      columns: <String>['source_id', 'track_id'],
      where: 'status = ?',
      whereArgs: <Object?>[DownloadStatus.completed.name],
    );
    return rows
        .map(
          (row) => DownloadRecord.composeTrackKey(
            (row['source_id'] as String?) ?? '',
            (row['track_id'] as String?) ?? '',
          ),
        )
        .toSet();
  }

  Future<DownloadRecord?> insertQueued({
    required String sourceId,
    required String trackId,
    required String title,
    required String artist,
    required String album,
    required int durationMs,
    required String destinationPath,
    required String tempPath,
    required DownloadStatus status,
    required bool supportsPauseResume,
    required bool requiresNetwork,
    int? totalBytes,
    String? expectedSha256,
  }) async {
    final db = await _database.database;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    try {
      final id = await db.insert(
        'downloads',
        <String, Object?>{
          'source_id': sourceId,
          'track_id': trackId,
          'title': title,
          'artist': artist,
          'album': album,
          'duration_ms': durationMs,
          'destination_path': destinationPath,
          'temp_path': tempPath,
          'bytes_downloaded': 0,
          'total_bytes': totalBytes,
          'expected_sha256': expectedSha256,
          'actual_sha256': null,
          'status': status.name,
          'error_message': null,
          'supports_pause_resume': supportsPauseResume ? 1 : 0,
          'requires_network': requiresNetwork ? 1 : 0,
          'created_at_ms': nowMs,
          'updated_at_ms': nowMs,
        },
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      return DownloadRecord(
        id: id,
        sourceId: sourceId,
        trackId: trackId,
        title: title,
        artist: artist,
        album: album,
        durationMs: durationMs,
        destinationPath: destinationPath,
        tempPath: tempPath,
        bytesDownloaded: 0,
        totalBytes: totalBytes,
        expectedSha256: expectedSha256,
        status: status,
        supportsPauseResume: supportsPauseResume,
        requiresNetwork: requiresNetwork,
        createdAtMs: nowMs,
        updatedAtMs: nowMs,
      );
    } on DatabaseException {
      return null;
    }
  }

  Future<void> updateProgress({
    required int id,
    required int bytesDownloaded,
    int? totalBytes,
    DownloadStatus? status,
  }) async {
    final db = await _database.database;
    await db.update(
      'downloads',
      <String, Object?>{
        'bytes_downloaded': bytesDownloaded,
        if (totalBytes != null) 'total_bytes': totalBytes,
        if (status != null) 'status': status.name,
        'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ? AND status = ?',
      whereArgs: <Object?>[id, DownloadStatus.downloading.name],
    );
  }

  Future<void> updateStatus({
    required int id,
    required DownloadStatus status,
    int? bytesDownloaded,
    int? totalBytes,
    String? actualSha256,
    String? errorMessage,
    bool clearError = false,
    String? destinationPath,
    String? tempPath,
  }) async {
    final db = await _database.database;
    final values = <String, Object?>{
      'status': status.name,
      'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
      if (bytesDownloaded != null) 'bytes_downloaded': bytesDownloaded,
      if (totalBytes != null) 'total_bytes': totalBytes,
      if (actualSha256 != null) 'actual_sha256': actualSha256,
      if (clearError) 'error_message': null,
      if (errorMessage != null) 'error_message': errorMessage,
      if (destinationPath != null) 'destination_path': destinationPath,
      if (tempPath != null) 'temp_path': tempPath,
    };
    await db.update(
      'downloads',
      values,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> deleteRecord(int id) async {
    final db = await _database.database;
    await db.delete(
      'downloads',
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  static DownloadRecord _fromMap(Map<String, Object?> row) {
    return DownloadRecord(
      id: (row['id'] as int?) ?? 0,
      sourceId: (row['source_id'] as String?) ?? '',
      trackId: (row['track_id'] as String?) ?? '',
      title: (row['title'] as String?) ?? '',
      artist: (row['artist'] as String?) ?? '',
      album: (row['album'] as String?) ?? '',
      durationMs: (row['duration_ms'] as int?) ?? 0,
      destinationPath: (row['destination_path'] as String?) ?? '',
      tempPath: (row['temp_path'] as String?) ?? '',
      bytesDownloaded: (row['bytes_downloaded'] as int?) ?? 0,
      totalBytes: row['total_bytes'] as int?,
      expectedSha256: row['expected_sha256'] as String?,
      actualSha256: row['actual_sha256'] as String?,
      status: DownloadStatus.fromStorage(row['status'] as String?),
      errorMessage: row['error_message'] as String?,
      supportsPauseResume: ((row['supports_pause_resume'] as int?) ?? 0) == 1,
      requiresNetwork: ((row['requires_network'] as int?) ?? 1) == 1,
      createdAtMs: (row['created_at_ms'] as int?) ?? 0,
      updatedAtMs: (row['updated_at_ms'] as int?) ?? 0,
    );
  }
}
