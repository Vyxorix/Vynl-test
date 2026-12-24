import 'package:flutter/foundation.dart';
import 'package:vynl/features/library/domain/library_models.dart';

/// User-created folder grouping optional playlists.
@immutable
class PlaylistFolder {
  const PlaylistFolder({
    required this.id,
    required this.name,
    required this.createdAtMs,
  });

  final int id;
  final String name;
  final int createdAtMs;
}

/// Summary view of a persistent user playlist.
@immutable
class PlaylistSummary {
  const PlaylistSummary({
    required this.id,
    required this.name,
    required this.description,
    required this.trackCount,
    required this.totalDuration,
    required this.isPinned,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.artworkPath,
    this.folderId,
    this.previewArtPaths = const <String>[],
  });

  final int id;
  final String name;
  final String description;
  final String? artworkPath;
  final int? folderId;
  final bool isPinned;
  final int trackCount;
  final Duration totalDuration;
  final int createdAtMs;
  final int updatedAtMs;
  final List<String> previewArtPaths;
}

/// Result summary returned after batch-adding tracks with duplicate prevention.
@immutable
class PlaylistAddResult {
  const PlaylistAddResult({
    required this.addedCount,
    required this.duplicateCount,
  });

  final int addedCount;
  final int duplicateCount;
}

/// Recently played history entry joined against live library metadata.
@immutable
class ListeningHistoryEntry {
  const ListeningHistoryEntry({
    required this.track,
    required this.playedAtMs,
  });

  final LibraryTrack track;
  final int playedAtMs;
}
