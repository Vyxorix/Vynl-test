import 'package:sqflite/sqflite.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/backup/domain/backup_models.dart';
import 'package:vynl/features/library/data/library_database.dart';

/// Exports and restores user-owned SQLite data and safe non-secret preferences.
final class BackupRepository {
  const BackupRepository({
    required LibraryDatabase database,
    required LocalKeyValueStore store,
  })  : _database = database,
        _store = store;

  final LibraryDatabase _database;
  final LocalKeyValueStore _store;

  /// Explicitly allowlisted non-secret keys (app-lock secrets are never exported).
  static const Set<String> _stringKeys = <String>{
    StorageKeys.themePreference,
    StorageKeys.downloadLocationPath,
    StorageKeys.disabledSourceIds,
    StorageKeys.selectedSearchSourceIds,
    StorageKeys.audioEffectsConfig,
    StorageKeys.localProfile,
    StorageKeys.localeCode,
  };

  static const Set<String> _boolKeys = <String>{
    StorageKeys.amoledForSystemDark,
    StorageKeys.offlineMode,
    StorageKeys.wifiOnlyDownloads,
    StorageKeys.onlineLyricsEnabled,
    StorageKeys.privateSessionEnabled,
  };

  Future<VynlBackupPayload> exportPayload({DateTime? now}) async {
    final db = await _database.database;
    final prefs = <String, Object?>{};
    for (final key in _stringKeys) {
      final value = _store.getString(key);
      if (value != null) {
        prefs[key] = value;
      }
    }
    for (final key in _boolKeys) {
      final value = _store.getBool(key);
      if (value != null) {
        prefs[key] = value;
      }
    }

    final excludedFolders = await db.query('excluded_folders');
    final playlistFolders = await db.query('playlist_folders');
    final playlists = await db.query('playlists');
    final playlistEntries = await db.query('playlist_entries');
    final lyrics = await db.query('lyrics');
    final listeningHistory = await db.query('listening_history');
    final listeningEvents = await db.query('listening_events');
    final trackAnnotations = await db.query('track_annotations');
    final trackMeta = await db.query(
      'tracks',
      columns: <String>[
        'source_key',
        'is_liked',
        'user_edited_fields',
        'title',
        'artist',
        'album',
        'genre',
        'track_number',
      ],
      where: "is_liked = 1 OR user_edited_fields != ''",
    );

    return VynlBackupPayload(
      createdAtIso: (now ?? DateTime.now()).toUtc().toIso8601String(),
      preferences: prefs,
      excludedFolders: excludedFolders,
      playlistFolders: playlistFolders,
      playlists: playlists,
      playlistEntries: playlistEntries,
      lyrics: lyrics,
      listeningHistory: listeningHistory,
      listeningEvents: listeningEvents,
      trackUserMetadata: trackMeta,
      trackAnnotations: trackAnnotations,
    );
  }

  Future<BackupSummary> restorePayload(
    VynlBackupPayload payload, {
    required bool encrypted,
    String? fileName,
    BackupRestoreSelection selection = const BackupRestoreSelection(),
  }) async {
    final db = await _database.database;
    var restoredPlaylists = 0;
    var restoredLyrics = 0;
    var restoredEvents = 0;
    var restoredExcluded = 0;
    var restoredAnnotations = 0;

    await db.transaction((txn) async {
      // Excluded folders.
      if (selection.excludedFolders) {
        for (final row in payload.excludedFolders) {
          final path = row['folder_path'];
          if (path is String && path.isNotEmpty) {
            await txn.insert(
              'excluded_folders',
              <String, Object?>{
                'folder_path': path,
                'added_at_ms': (row['added_at_ms'] as int?) ??
                    DateTime.now().millisecondsSinceEpoch,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            restoredExcluded++;
          }
        }
      }

      // Playlist folders & playlists with oldId -> newId mapping.
      if (selection.playlists) {
        final folderIdMap = <int, int>{};
        for (final row in payload.playlistFolders) {
          final oldId = row['id'];
          final name = row['name'];
          if (name is! String || name.trim().isEmpty) {
            continue;
          }
          final existing = await txn.query(
            'playlist_folders',
            columns: <String>['id'],
            where: 'name = ? COLLATE NOCASE',
            whereArgs: <Object?>[name.trim()],
            limit: 1,
          );
          final int newId;
          if (existing.isNotEmpty) {
            newId = existing.first['id']! as int;
          } else {
            newId = await txn.insert('playlist_folders', <String, Object?>{
              'name': name.trim(),
              'created_at_ms': (row['created_at_ms'] as int?) ??
                  DateTime.now().millisecondsSinceEpoch,
            });
          }
          if (oldId is int) {
            folderIdMap[oldId] = newId;
          }
        }

        final playlistIdMap = <int, int>{};
        for (final row in payload.playlists) {
          final oldId = row['id'];
          final name = row['name'];
          if (name is! String || name.trim().isEmpty) {
            continue;
          }
          final oldFolderId = row['folder_id'];
          final mappedFolderId =
              oldFolderId is int ? folderIdMap[oldFolderId] : null;
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          final newId = await txn.insert('playlists', <String, Object?>{
            'name': name.trim(),
            'description': (row['description'] as String?) ?? '',
            'artwork_path': row['artwork_path'] as String?,
            'folder_id': mappedFolderId,
            'is_pinned': (row['is_pinned'] as int?) ?? 0,
            'created_at_ms': (row['created_at_ms'] as int?) ?? nowMs,
            'updated_at_ms': (row['updated_at_ms'] as int?) ?? nowMs,
          });
          restoredPlaylists++;
          if (oldId is int) {
            playlistIdMap[oldId] = newId;
          }
        }

        for (final row in payload.playlistEntries) {
          final oldPlaylistId = row['playlist_id'];
          final trackKey = row['track_source_key'];
          if (oldPlaylistId is! int ||
              trackKey is! String ||
              trackKey.isEmpty) {
            continue;
          }
          final newPlaylistId = playlistIdMap[oldPlaylistId];
          if (newPlaylistId == null) {
            continue;
          }
          await txn.insert(
            'playlist_entries',
            <String, Object?>{
              'playlist_id': newPlaylistId,
              'track_source_key': trackKey,
              'position_index': (row['position_index'] as int?) ?? 0,
              'added_at_ms': (row['added_at_ms'] as int?) ??
                  DateTime.now().millisecondsSinceEpoch,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      // Lyrics cache & user-edited lyrics.
      if (selection.lyrics) {
        for (final row in payload.lyrics) {
          final trackKey = row['track_source_key'];
          if (trackKey is! String || trackKey.isEmpty) {
            continue;
          }
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          await txn.insert(
            'lyrics',
            <String, Object?>{
              'track_source_key': trackKey,
              'source_name': (row['source_name'] as String?) ?? 'Backup',
              'source_id': row['source_id'] as String?,
              'synced_lrc': row['synced_lrc'] as String?,
              'plain_lyrics': row['plain_lyrics'] as String?,
              'translation_lrc': row['translation_lrc'] as String?,
              'translation_label': row['translation_label'] as String?,
              'is_instrumental': (row['is_instrumental'] as int?) ?? 0,
              'is_user_edited': (row['is_user_edited'] as int?) ?? 0,
              'offset_ms': (row['offset_ms'] as int?) ?? 0,
              'fetched_at_ms': (row['fetched_at_ms'] as int?) ?? nowMs,
              'updated_at_ms': (row['updated_at_ms'] as int?) ?? nowMs,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          restoredLyrics++;
        }
      }

      // Replace listening history & events cleanly when restoring backup.
      if (selection.stats) {
        if (payload.listeningHistory.isNotEmpty) {
          await txn.delete('listening_history');
          for (final row in payload.listeningHistory) {
            final key = row['track_source_key'];
            final playedAt = row['played_at_ms'];
            if (key is String && key.isNotEmpty && playedAt is int) {
              await txn.insert('listening_history', <String, Object?>{
                'track_source_key': key,
                'played_at_ms': playedAt,
              });
            }
          }
        }
        if (payload.listeningEvents.isNotEmpty) {
          await txn.delete('listening_events');
          for (final row in payload.listeningEvents) {
            final key = row['track_source_key'];
            final startedAt = row['started_at_ms'];
            final endedAt = row['ended_at_ms'];
            if (key is String &&
                key.isNotEmpty &&
                startedAt is int &&
                endedAt is int) {
              await txn.insert('listening_events', <String, Object?>{
                'session_id': (row['session_id'] as String?) ?? '',
                'track_source_key': key,
                'title': (row['title'] as String?) ?? '',
                'artist': (row['artist'] as String?) ?? '',
                'album': (row['album'] as String?) ?? '',
                'genre': row['genre'] as String?,
                'source_label': (row['source_label'] as String?) ?? 'Local',
                'listened_ms': (row['listened_ms'] as int?) ?? 0,
                'track_duration_ms': (row['track_duration_ms'] as int?) ?? 0,
                'was_skipped': (row['was_skipped'] as int?) ?? 0,
                'completed': (row['completed'] as int?) ?? 0,
                'started_at_ms': startedAt,
                'ended_at_ms': endedAt,
              });
              restoredEvents++;
            }
          }
        }
      }

      // Restore personal ratings, notes, and #tags.
      if (selection.annotations) {
        for (final row in payload.trackAnnotations) {
          final key = row['track_source_key'];
          if (key is! String || key.isEmpty) {
            continue;
          }
          await txn.insert(
            'track_annotations',
            <String, Object?>{
              'track_source_key': key,
              'rating': ((row['rating'] as int?) ?? 0).clamp(0, 5),
              'notes': (row['notes'] as String?) ?? '',
              'tags': (row['tags'] as String?) ?? '',
              'updated_at_ms': (row['updated_at_ms'] as int?) ??
                  DateTime.now().millisecondsSinceEpoch,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          restoredAnnotations++;
        }
      }

      // Reapply liked flags and user-edited metadata onto matching local tracks.
      if (selection.trackMeta) {
        for (final row in payload.trackUserMetadata) {
          final key = row['source_key'];
          if (key is! String || key.isEmpty) {
            continue;
          }
          final edited = (row['user_edited_fields'] as String?) ?? '';
          final updates = <String, Object?>{
            'is_liked': (row['is_liked'] as int?) ?? 0,
          };
          if (edited.isNotEmpty) {
            updates['user_edited_fields'] = edited;
            final fields = LibraryDatabase.parseEditedFields(edited);
            if (fields.contains('title') && row['title'] is String) {
              updates['title'] = row['title'];
            }
            if (fields.contains('artist') && row['artist'] is String) {
              updates['artist'] = row['artist'];
            }
            if (fields.contains('album') && row['album'] is String) {
              updates['album'] = row['album'];
            }
            if (fields.contains('genre')) {
              updates['genre'] = row['genre'];
            }
            if (fields.contains('track_number')) {
              updates['track_number'] = row['track_number'];
            }
          }
          await txn.update(
            'tracks',
            updates,
            where: 'source_key = ?',
            whereArgs: <Object?>[key],
          );
        }
      }
    });

    // Restore allowlisted non-secret preferences only.
    var prefCount = 0;
    if (selection.preferences) {
      for (final entry in payload.preferences.entries) {
        final key = entry.key;
        final value = entry.value;
        if (_stringKeys.contains(key) && value is String) {
          await _store.setString(key, value);
          prefCount++;
        } else if (_boolKeys.contains(key) && value is bool) {
          await _store.setBool(key, value);
          prefCount++;
        }
      }
    }

    return BackupSummary(
      encrypted: encrypted,
      playlistCount: restoredPlaylists,
      lyricsCount: restoredLyrics,
      eventCount: restoredEvents,
      excludedFolderCount: restoredExcluded,
      preferenceCount: prefCount,
      annotationCount: restoredAnnotations,
      fileName: fileName,
    );
  }
}
