import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/online/domain/online_models.dart';

/// Persists online track, playlist, and recommendation metadata in SQLite v9
/// so scrolling and reopening never re-fetch metadata from YouTube.
final class OnlineCacheRepository {
  const OnlineCacheRepository(this._database);

  final LibraryDatabase _database;

  static const String _homeRecsKey = 'home_recs';

  Future<void> upsertTracks(List<OnlineTrack> tracks) async {
    if (tracks.isEmpty) {
      return;
    }
    final db = await _database.database;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final batch = db.batch();
    for (final track in tracks) {
      batch.insert(
        'online_track_cache',
        <String, Object?>{
          'track_url': track.url,
          'video_id': track.id,
          'title': track.title,
          'artist': track.artist,
          'duration_ms': track.durationMs,
          'thumbnail_url': track.thumbnailUrl,
          'local_thumb_path': track.localThumbPath,
          'cached_at_ms': nowMs,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<OnlineTrack?> getTrack(String url) async {
    final db = await _database.database;
    final rows = await db.query(
      'online_track_cache',
      where: 'track_url = ?',
      whereArgs: <Object?>[url],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    final r = rows.first;
    return OnlineTrack(
      id: (r['video_id'] as String?) ?? url,
      url: url,
      title: (r['title'] as String?) ?? '',
      artist: (r['artist'] as String?) ?? OnlineSourceConstants.displayName,
      durationMs: (r['duration_ms'] as int?) ?? 0,
      thumbnailUrl: r['thumbnail_url'] as String?,
      localThumbPath: r['local_thumb_path'] as String?,
    );
  }

  Future<void> savePlaylist(OnlinePlaylist playlist) async {
    final db = await _database.database;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final itemsJson = playlist.tracks.isEmpty
        ? null
        : jsonEncode(playlist.tracks.map((t) => t.toJson()).toList());
    await db.insert(
      'online_playlist_cache',
      <String, Object?>{
        'playlist_url': playlist.url,
        'playlist_id': playlist.id,
        'title': playlist.title,
        'uploader': playlist.uploader,
        'stream_count': playlist.streamCount,
        'thumbnail_url': playlist.thumbnailUrl,
        'local_thumb_path': playlist.localThumbPath,
        'items_json': itemsJson,
        'cached_at_ms': nowMs,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    if (playlist.tracks.isNotEmpty) {
      await upsertTracks(playlist.tracks);
    }
  }

  Future<OnlinePlaylist?> getPlaylist(String url) async {
    final db = await _database.database;
    final rows = await db.query(
      'online_playlist_cache',
      where: 'playlist_url = ?',
      whereArgs: <Object?>[url],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    final r = rows.first;
    final rawItems = r['items_json'] as String?;
    final tracks = <OnlineTrack>[];
    if (rawItems != null && rawItems.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawItems);
        if (decoded is List<Object?>) {
          for (final item in decoded) {
            if (item is Map<Object?, Object?>) {
              final track = OnlineTrack.fromMap(item);
              if (track != null) {
                tracks.add(track);
              }
            }
          }
        }
      } on FormatException {
        // Ignore malformed cache payload safely.
      }
    }
    return OnlinePlaylist(
      id: (r['playlist_id'] as String?) ?? url,
      url: url,
      title: (r['title'] as String?) ?? '',
      uploader: (r['uploader'] as String?) ?? OnlineSourceConstants.displayName,
      streamCount: (r['stream_count'] as int?) ?? 0,
      thumbnailUrl: r['thumbnail_url'] as String?,
      localThumbPath: r['local_thumb_path'] as String?,
      tracks: tracks,
    );
  }

  Future<void> saveRecommendations(OnlineRecommendations recs) async {
    final db = await _database.database;
    final nowMs = recs.updatedAtMs > 0
        ? recs.updatedAtMs
        : DateTime.now().millisecondsSinceEpoch;
    await db.insert(
      'online_recommendations_cache',
      <String, Object?>{
        'cache_key': _homeRecsKey,
        'payload_json': jsonEncode(<String, Object?>{
          'seedLabel': recs.seedLabel,
          'songs': recs.songs.map((s) => s.toJson()).toList(),
          'playlists': recs.playlists.map((p) => p.toJson()).toList(),
        }),
        'updated_at_ms': nowMs,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<OnlineRecommendations> loadRecommendations() async {
    final db = await _database.database;
    final rows = await db.query(
      'online_recommendations_cache',
      where: 'cache_key = ?',
      whereArgs: <Object?>[_homeRecsKey],
      limit: 1,
    );
    if (rows.isEmpty) {
      return const OnlineRecommendations();
    }
    final r = rows.first;
    final raw = r['payload_json'] as String?;
    final updatedAtMs = (r['updated_at_ms'] as int?) ?? 0;
    if (raw == null || raw.isEmpty) {
      return const OnlineRecommendations();
    }
    try {
      final map = jsonDecode(raw);
      if (map is! Map<Object?, Object?>) {
        return const OnlineRecommendations();
      }
      final songs = <OnlineTrack>[];
      final rawSongs = map['songs'];
      if (rawSongs is List<Object?>) {
        for (final item in rawSongs) {
          if (item is Map<Object?, Object?>) {
            final t = OnlineTrack.fromMap(item);
            if (t != null) {
              songs.add(t);
            }
          }
        }
      }
      final playlists = <OnlinePlaylist>[];
      final rawPlaylists = map['playlists'];
      if (rawPlaylists is List<Object?>) {
        for (final item in rawPlaylists) {
          if (item is Map<Object?, Object?>) {
            final p = OnlinePlaylist.fromMap(item);
            if (p != null) {
              playlists.add(p);
            }
          }
        }
      }
      return OnlineRecommendations(
        songs: songs,
        playlists: playlists,
        seedLabel: map['seedLabel'] as String?,
        updatedAtMs: updatedAtMs,
      );
    } on FormatException {
      return const OnlineRecommendations();
    }
  }

  /// Queries top on-device artist/title taste seeds strictly locally.
  Future<List<String>> readLocalTasteSeeds() async {
    final db = await _database.database;
    final seeds = <String>[];
    final topArtists = await db.rawQuery('''
      SELECT artist, COUNT(*) AS c
      FROM listening_events
      WHERE artist != '' AND LOWER(artist) != 'unknown artist'
      GROUP BY LOWER(artist)
      ORDER BY c DESC, MAX(ended_at_ms) DESC
      LIMIT 3
    ''');
    for (final row in topArtists) {
      final artist = (row['artist'] as String?)?.trim();
      if (artist != null && artist.isNotEmpty) {
        seeds.add(artist);
      }
    }
    if (seeds.isEmpty) {
      final liked = await db.query(
        'tracks',
        columns: <String>['artist', 'title'],
        where: 'is_liked = 1',
        orderBy: 'date_added_ms DESC',
        limit: 2,
      );
      for (final row in liked) {
        final artist = (row['artist'] as String?)?.trim();
        if (artist != null &&
            artist.isNotEmpty &&
            artist.toLowerCase() != 'unknown artist') {
          seeds.add(artist);
        }
      }
    }
    return seeds;
  }
}
