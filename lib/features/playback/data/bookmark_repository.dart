import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';

/// Persisted timestamp bookmark attached to a specific local track.
@immutable
class TrackBookmark {
  const TrackBookmark({
    required this.id,
    required this.trackSourceKey,
    required this.position,
    required this.label,
    required this.createdAtMs,
  });

  final int id;
  final String trackSourceKey;
  final Duration position;
  final String label;
  final int createdAtMs;
}

final bookmarkRepositoryProvider = Provider<BookmarkRepository>((ref) {
  return BookmarkRepository(ref.watch(libraryDatabaseProvider));
});

/// SQLite repository persisting per-track timestamp bookmarks.
final class BookmarkRepository {
  const BookmarkRepository(this._database);

  final LibraryDatabase _database;

  Future<List<TrackBookmark>> loadForTrack(String trackSourceKey) async {
    final db = await _database.database;
    final rows = await db.query(
      'track_bookmarks',
      where: 'track_source_key = ?',
      whereArgs: <Object?>[trackSourceKey],
      orderBy: 'position_ms ASC, id ASC',
    );
    return rows
        .map(
          (row) => TrackBookmark(
            id: (row['id'] as int?) ?? 0,
            trackSourceKey: (row['track_source_key'] as String?) ?? '',
            position: Duration(milliseconds: (row['position_ms'] as int?) ?? 0),
            label: (row['label'] as String?) ?? '',
            createdAtMs: (row['created_at_ms'] as int?) ?? 0,
          ),
        )
        .toList(growable: false);
  }

  Future<TrackBookmark> addBookmark({
    required String trackSourceKey,
    required Duration position,
    String label = '',
  }) async {
    final db = await _database.database;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final safePosMs = position.isNegative ? 0 : position.inMilliseconds;
    final trimmed = label.trim();
    final id = await db.insert(
      'track_bookmarks',
      <String, Object?>{
        'track_source_key': trackSourceKey,
        'position_ms': safePosMs,
        'label': trimmed,
        'created_at_ms': nowMs,
      },
    );
    return TrackBookmark(
      id: id,
      trackSourceKey: trackSourceKey,
      position: Duration(milliseconds: safePosMs),
      label: trimmed,
      createdAtMs: nowMs,
    );
  }

  Future<void> deleteBookmark(int id) async {
    final db = await _database.database;
    await db.delete(
      'track_bookmarks',
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }
}
