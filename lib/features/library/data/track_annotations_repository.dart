import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';

/// User-authored local rating (0..5), personal notes, and `#tag` labels.
@immutable
class TrackAnnotation {
  const TrackAnnotation({
    required this.trackSourceKey,
    this.rating = 0,
    this.notes = '',
    this.tags = '',
    this.updatedAtMs = 0,
  });

  final String trackSourceKey;
  final int rating;
  final String notes;
  final String tags;
  final int updatedAtMs;

  bool get isEmpty =>
      rating == 0 && notes.trim().isEmpty && tags.trim().isEmpty;
}

final trackAnnotationsRepositoryProvider =
    Provider<TrackAnnotationsRepository>((ref) {
  return TrackAnnotationsRepository(ref.watch(libraryDatabaseProvider));
});

/// SQLite repository persisting per-track 5-star ratings, notes, and tags.
final class TrackAnnotationsRepository {
  const TrackAnnotationsRepository(this._database);

  final LibraryDatabase _database;

  Future<TrackAnnotation> getForTrack(String trackSourceKey) async {
    final db = await _database.database;
    final rows = await db.query(
      'track_annotations',
      where: 'track_source_key = ?',
      whereArgs: <Object?>[trackSourceKey],
      limit: 1,
    );
    if (rows.isEmpty) {
      return TrackAnnotation(trackSourceKey: trackSourceKey);
    }
    return _fromMap(rows.first);
  }

  Future<Map<String, TrackAnnotation>> loadAll() async {
    final db = await _database.database;
    final rows = await db.query('track_annotations');
    return <String, TrackAnnotation>{
      for (final row in rows)
        (row['track_source_key'] as String? ?? ''): _fromMap(row),
    };
  }

  Future<void> upsert({
    required String trackSourceKey,
    required int rating,
    required String notes,
    required String tags,
  }) async {
    final db = await _database.database;
    final safeRating = rating.clamp(0, 5);
    final trimmedNotes = notes.trim();
    final trimmedTags = tags.trim();
    if (safeRating == 0 && trimmedNotes.isEmpty && trimmedTags.isEmpty) {
      await db.delete(
        'track_annotations',
        where: 'track_source_key = ?',
        whereArgs: <Object?>[trackSourceKey],
      );
      return;
    }
    await db.insert(
      'track_annotations',
      <String, Object?>{
        'track_source_key': trackSourceKey,
        'rating': safeRating,
        'notes': trimmedNotes,
        'tags': trimmedTags,
        'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static TrackAnnotation _fromMap(Map<String, Object?> row) {
    return TrackAnnotation(
      trackSourceKey: (row['track_source_key'] as String?) ?? '',
      rating: ((row['rating'] as int?) ?? 0).clamp(0, 5),
      notes: (row['notes'] as String?) ?? '',
      tags: (row['tags'] as String?) ?? '',
      updatedAtMs: (row['updated_at_ms'] as int?) ?? 0,
    );
  }
}
