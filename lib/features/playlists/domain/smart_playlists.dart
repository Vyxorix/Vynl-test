import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';

/// Deterministic local rule-based playlists over the user's own library.
/// Never generates recommendations, charts, or remote discovery feeds.
enum SmartPlaylistRule {
  neverPlayed(
    title: 'Never played',
    subtitle: 'Local tracks with zero plays yet',
  ),
  mostPlayedMonth(
    title: 'Most played (30d)',
    subtitle: 'Your top tracks this month',
  ),
  recentlyAdded(
    title: 'Recently added',
    subtitle: 'Newest 50 files in your library',
  ),
  longTracks(
    title: 'Long tracks',
    subtitle: 'Six minutes or longer',
  ),
  losslessAudio(
    title: 'Lossless audio',
    subtitle: 'FLAC, WAV, ALAC, AIFF, and DSD',
  );

  const SmartPlaylistRule({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;
}

final smartPlaylistTracksProvider =
    FutureProvider.family<List<LibraryTrack>, SmartPlaylistRule>(
  (ref, rule) async {
    final db = ref.watch(libraryDatabaseProvider);
    final rows = await db.querySmartPlaylistTracks(rule.name);
    return rows
        .map(
          (record) => LibraryTrack(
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
          ),
        )
        .toList(growable: false);
  },
);
