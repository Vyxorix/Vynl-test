import 'package:sqflite/sqflite.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/lyrics/domain/lyrics_models.dart';

/// SQLite persistence layer for cached and user-edited lyrics (`schema v5`).
final class LyricsRepository {
  const LyricsRepository(this._database);

  final LibraryDatabase _database;

  Future<LyricsDocument?> getByTrackKey(String trackSourceKey) async {
    final db = await _database.database;
    final rows = await db.query(
      'lyrics',
      where: 'track_source_key = ?',
      whereArgs: <Object?>[trackSourceKey],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return _fromMap(rows.first);
  }

  Future<void> upsert(LyricsDocument document) async {
    final db = await _database.database;
    await db.insert(
      'lyrics',
      <String, Object?>{
        'track_source_key': document.trackSourceKey,
        'source_name': document.sourceName,
        'source_id': document.sourceId,
        'synced_lrc': document.syncedLrc,
        'plain_lyrics': document.plainLyrics,
        'translation_lrc': document.translationLrc,
        'translation_label': document.translationLabel,
        'is_instrumental': document.isInstrumental ? 1 : 0,
        'is_user_edited': document.isUserEdited ? 1 : 0,
        'offset_ms': document.offsetMs,
        'fetched_at_ms': document.fetchedAtMs,
        'updated_at_ms': document.updatedAtMs,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateOffset(String trackSourceKey, int offsetMs) async {
    final db = await _database.database;
    await db.update(
      'lyrics',
      <String, Object?>{
        'offset_ms': offsetMs,
        'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'track_source_key = ?',
      whereArgs: <Object?>[trackSourceKey],
    );
  }

  Future<void> deleteByTrackKey(String trackSourceKey) async {
    final db = await _database.database;
    await db.delete(
      'lyrics',
      where: 'track_source_key = ?',
      whereArgs: <Object?>[trackSourceKey],
    );
  }

  static LyricsDocument _fromMap(Map<String, Object?> row) {
    return LyricsDocument(
      trackSourceKey: (row['track_source_key'] as String?) ?? '',
      sourceName: (row['source_name'] as String?) ?? 'Local cache',
      sourceId: row['source_id'] as String?,
      syncedLrc: row['synced_lrc'] as String?,
      plainLyrics: row['plain_lyrics'] as String?,
      translationLrc: row['translation_lrc'] as String?,
      translationLabel: row['translation_label'] as String?,
      isInstrumental: ((row['is_instrumental'] as int?) ?? 0) == 1,
      isUserEdited: ((row['is_user_edited'] as int?) ?? 0) == 1,
      offsetMs: (row['offset_ms'] as int?) ?? 0,
      fetchedAtMs: (row['fetched_at_ms'] as int?) ?? 0,
      updatedAtMs: (row['updated_at_ms'] as int?) ?? 0,
    );
  }
}
