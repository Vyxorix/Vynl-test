import 'package:sqflite/sqflite.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/online/domain/online_models.dart';

/// Persists online likes, saved online playlists, and editable artist playlists
/// inside SQLite v10 (strictly separate from the local device library).
final class OnlineLibraryRepository {
  const OnlineLibraryRepository(this._database);

  final LibraryDatabase _database;

  Future<Map<String, OnlineTrack>> loadLikedTracks() async {
    final db = await _database.database;
    final rows = await db.query(
      'online_liked_tracks',
      orderBy: 'liked_at_ms DESC',
    );
    final result = <String, OnlineTrack>{};
    for (final r in rows) {
      final track = OnlineTrack(
        id: (r['track_id'] as String?) ?? '',
        url: (r['url'] as String?) ?? '',
        title: (r['title'] as String?) ?? '',
        artist: (r['artist'] as String?) ?? OnlineSourceConstants.displayName,
        artistUrl: r['artist_url'] as String?,
        durationMs: (r['duration_ms'] as int?) ?? 0,
        thumbnailUrl: r['thumbnail_url'] as String?,
        localThumbPath: r['local_thumb_path'] as String?,
      );
      if (track.id.isNotEmpty && track.url.isNotEmpty) {
        result[track.id] = track;
      }
    }
    return result;
  }

  Future<void> setTrackLiked(OnlineTrack track, {required bool liked}) async {
    final db = await _database.database;
    if (!liked) {
      await db.delete(
        'online_liked_tracks',
        where: 'track_id = ?',
        whereArgs: <Object?>[track.id],
      );
      return;
    }
    await db.insert(
      'online_liked_tracks',
      <String, Object?>{
        'track_id': track.id,
        'url': track.url,
        'title': track.title,
        'artist': track.artist,
        'artist_url': track.artistUrl,
        'duration_ms': track.durationMs,
        'thumbnail_url': track.thumbnailUrl,
        'local_thumb_path': track.localThumbPath,
        'liked_at_ms': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<OnlineSavedPlaylist>> loadSavedPlaylists() async {
    final db = await _database.database;
    final rows = await db.query(
      'online_playlists',
      orderBy: 'updated_at_ms DESC',
    );
    final entryRows = await db.query(
      'online_playlist_entries',
      orderBy: 'playlist_id ASC, position_index ASC',
    );
    final entriesByPlaylist = <String, List<OnlineTrack>>{};
    for (final e in entryRows) {
      final pid = (e['playlist_id'] as String?) ?? '';
      entriesByPlaylist.putIfAbsent(pid, () => <OnlineTrack>[]).add(
            OnlineTrack(
              id: (e['track_id'] as String?) ?? '',
              url: (e['url'] as String?) ?? '',
              title: (e['title'] as String?) ?? '',
              artist: (e['artist'] as String?) ??
                  OnlineSourceConstants.displayName,
              artistUrl: e['artist_url'] as String?,
              durationMs: (e['duration_ms'] as int?) ?? 0,
              thumbnailUrl: e['thumbnail_url'] as String?,
              localThumbPath: e['local_thumb_path'] as String?,
            ),
          );
    }
    return rows.map((r) {
      final id = (r['id'] as String?) ?? '';
      return OnlineSavedPlaylist(
        id: id,
        title: (r['title'] as String?) ?? 'Playlist',
        sourceUrl: r['source_url'] as String?,
        uploader:
            (r['uploader'] as String?) ?? OnlineSourceConstants.displayName,
        thumbnailUrl: r['thumbnail_url'] as String?,
        customArtworkPath: r['custom_artwork_path'] as String?,
        isArtistPlaylist: ((r['is_artist_playlist'] as int?) ?? 0) == 1,
        tracks: entriesByPlaylist[id] ?? const <OnlineTrack>[],
        createdAtMs: (r['created_at_ms'] as int?) ?? 0,
        updatedAtMs: (r['updated_at_ms'] as int?) ?? 0,
      );
    }).toList(growable: false);
  }

  Future<void> upsertPlaylist({
    required String id,
    required String title,
    String? sourceUrl,
    String uploader = OnlineSourceConstants.displayName,
    String? thumbnailUrl,
    String? customArtworkPath,
    bool isArtistPlaylist = false,
    List<OnlineTrack> tracks = const <OnlineTrack>[],
    bool mergeTracks = false,
  }) async {
    final db = await _database.database;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final existing = await txn.query(
        'online_playlists',
        where: 'id = ?',
        whereArgs: <Object?>[id],
        limit: 1,
      );
      if (existing.isEmpty) {
        await txn.insert('online_playlists', <String, Object?>{
          'id': id,
          'title': title.trim().isEmpty ? 'Playlist' : title.trim(),
          'source_url': sourceUrl,
          'uploader': uploader,
          'thumbnail_url': thumbnailUrl,
          'custom_artwork_path': customArtworkPath,
          'is_artist_playlist': isArtistPlaylist ? 1 : 0,
          'created_at_ms': nowMs,
          'updated_at_ms': nowMs,
        });
      } else {
        await txn.update(
          'online_playlists',
          <String, Object?>{
            'updated_at_ms': nowMs,
            if (!mergeTracks)
              'title': title.trim().isEmpty ? 'Playlist' : title.trim(),
            if (thumbnailUrl != null &&
                existing.first['thumbnail_url'] == null)
              'thumbnail_url': thumbnailUrl,
          },
          where: 'id = ?',
          whereArgs: <Object?>[id],
        );
      }

      if (tracks.isNotEmpty) {
        var nextPos = 0;
        if (!mergeTracks) {
          await txn.delete(
            'online_playlist_entries',
            where: 'playlist_id = ?',
            whereArgs: <Object?>[id],
          );
        } else {
          final currentRows = await txn.query(
            'online_playlist_entries',
            columns: <String>['position_index'],
            where: 'playlist_id = ?',
            whereArgs: <Object?>[id],
            orderBy: 'position_index DESC',
            limit: 1,
          );
          if (currentRows.isNotEmpty) {
            nextPos = ((currentRows.first['position_index'] as int?) ?? 0) + 1;
          }
        }
        final batch = txn.batch();
        for (final t in tracks) {
          batch.insert(
            'online_playlist_entries',
            <String, Object?>{
              'playlist_id': id,
              'track_id': t.id,
              'url': t.url,
              'title': t.title,
              'artist': t.artist,
              'artist_url': t.artistUrl,
              'duration_ms': t.durationMs,
              'thumbnail_url': t.thumbnailUrl,
              'local_thumb_path': t.localThumbPath,
              'position_index': nextPos++,
              'added_at_ms': nowMs,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        await batch.commit(noResult: true);
      }
    });
  }

  Future<void> addTrackToPlaylist(String playlistId, OnlineTrack track) async {
    final db = await _database.database;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'online_playlist_entries',
        columns: <String>['position_index'],
        where: 'playlist_id = ?',
        whereArgs: <Object?>[playlistId],
        orderBy: 'position_index DESC',
        limit: 1,
      );
      final nextPos = rows.isEmpty
          ? 0
          : (((rows.first['position_index'] as int?) ?? 0) + 1);
      await txn.insert(
        'online_playlist_entries',
        <String, Object?>{
          'playlist_id': playlistId,
          'track_id': track.id,
          'url': track.url,
          'title': track.title,
          'artist': track.artist,
          'artist_url': track.artistUrl,
          'duration_ms': track.durationMs,
          'thumbnail_url': track.thumbnailUrl,
          'local_thumb_path': track.localThumbPath,
          'position_index': nextPos,
          'added_at_ms': nowMs,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.update(
        'online_playlists',
        <String, Object?>{'updated_at_ms': nowMs},
        where: 'id = ?',
        whereArgs: <Object?>[playlistId],
      );
    });
  }

  Future<void> removeTrackFromPlaylist(
    String playlistId,
    String trackId,
  ) async {
    final db = await _database.database;
    await db.delete(
      'online_playlist_entries',
      where: 'playlist_id = ? AND track_id = ?',
      whereArgs: <Object?>[playlistId, trackId],
    );
  }

  Future<void> updatePlaylistDetails({
    required String playlistId,
    String? title,
    String? customArtworkPath,
    bool clearCustomArtwork = false,
  }) async {
    final db = await _database.database;
    final values = <String, Object?>{
      'updated_at_ms': DateTime.now().millisecondsSinceEpoch,
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
      if (clearCustomArtwork)
        'custom_artwork_path': null
      else if (customArtworkPath != null)
        'custom_artwork_path': customArtworkPath,
    };
    await db.update(
      'online_playlists',
      values,
      where: 'id = ?',
      whereArgs: <Object?>[playlistId],
    );
  }

  Future<void> deletePlaylist(String playlistId) async {
    final db = await _database.database;
    await db.delete(
      'online_playlists',
      where: 'id = ?',
      whereArgs: <Object?>[playlistId],
    );
  }
}
