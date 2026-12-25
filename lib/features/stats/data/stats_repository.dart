import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/stats/domain/stats_models.dart';

/// SQLite repository for private, on-device listening events (`schema v6`).
final class StatsRepository {
  const StatsRepository(this._database);

  final LibraryDatabase _database;

  Future<void> insertEvent(ListeningEvent event) async {
    final db = await _database.database;
    await db.insert(
      'listening_events',
      <String, Object?>{
        'session_id': event.sessionId,
        'track_source_key': event.trackSourceKey,
        'title': event.title,
        'artist': event.artist,
        'album': event.album,
        'genre': event.genre,
        'source_label': event.sourceLabel,
        'listened_ms': event.listenedMs,
        'track_duration_ms': event.trackDurationMs,
        'was_skipped': event.wasSkipped ? 1 : 0,
        'completed': event.completed ? 1 : 0,
        'started_at_ms': event.startedAtMs,
        'ended_at_ms': event.endedAtMs,
      },
    );
  }

  Future<List<ListeningEvent>> listAllEvents() async {
    final db = await _database.database;
    final rows = await db.query(
      'listening_events',
      orderBy: 'started_at_ms DESC',
    );
    return rows.map(_fromMap).toList(growable: false);
  }

  Future<void> clearAllStatistics() async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete('listening_events');
      await txn.delete('listening_history');
    });
  }

  static ListeningEvent _fromMap(Map<String, Object?> row) {
    return ListeningEvent(
      id: row['id'] as int?,
      sessionId: (row['session_id'] as String?) ?? '',
      trackSourceKey: (row['track_source_key'] as String?) ?? '',
      title: (row['title'] as String?) ?? '',
      artist: (row['artist'] as String?) ?? '',
      album: (row['album'] as String?) ?? '',
      genre: row['genre'] as String?,
      sourceLabel: (row['source_label'] as String?) ?? 'Local',
      listenedMs: (row['listened_ms'] as int?) ?? 0,
      trackDurationMs: (row['track_duration_ms'] as int?) ?? 0,
      wasSkipped: ((row['was_skipped'] as int?) ?? 0) == 1,
      completed: ((row['completed'] as int?) ?? 0) == 1,
      startedAtMs: (row['started_at_ms'] as int?) ?? 0,
      endedAtMs: (row['ended_at_ms'] as int?) ?? 0,
    );
  }
}
