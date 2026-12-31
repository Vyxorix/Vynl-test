import 'package:flutter/foundation.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/sources/domain/music_source.dart';

/// Runtime status of Android local audio read permissions.
enum MediaPermissionStatus {
  unknown,
  granted,
  denied,
  permanentlyDenied,
}

/// Available library tabs in Vynl.
enum LibrarySection {
  songs(label: 'Songs'),
  albums(label: 'Albums'),
  artists(label: 'Artists'),
  playlists(label: 'Playlists'),
  folders(label: 'Folders'),
  liked(label: 'Liked');

  const LibrarySection({required this.label});

  final String label;
}

/// Sort fields supported for indexed library tracks.
enum LibrarySortOption {
  title(label: 'Title'),
  artist(label: 'Artist'),
  album(label: 'Album'),
  duration(label: 'Duration'),
  dateAdded(label: 'Date added'),
  trackNumber(label: 'Track #'),
  playCount(label: 'Play count'),
  listeningTime(label: 'Listening time');

  const LibrarySortOption({required this.label});

  final String label;
}

/// Sort direction for library queries.
enum SortDirection {
  ascending,
  descending,
}

/// Query filter and sort specification for local library browsing.
@immutable
class LibraryQueryFilter {
  const LibraryQueryFilter({
    this.searchQuery = '',
    this.sortBy = LibrarySortOption.title,
    this.direction = SortDirection.ascending,
    this.genre,
    this.likedOnly = false,
  });

  final String searchQuery;
  final LibrarySortOption sortBy;
  final SortDirection direction;
  final String? genre;
  final bool likedOnly;

  static const Object _unset = Object();

  LibraryQueryFilter copyWith({
    String? searchQuery,
    LibrarySortOption? sortBy,
    SortDirection? direction,
    Object? genre = _unset,
    bool? likedOnly,
  }) {
    return LibraryQueryFilter(
      searchQuery: searchQuery ?? this.searchQuery,
      sortBy: sortBy ?? this.sortBy,
      direction: direction ?? this.direction,
      genre: identical(genre, _unset) ? this.genre : genre as String?,
      likedOnly: likedOnly ?? this.likedOnly,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is LibraryQueryFilter &&
        other.searchQuery == searchQuery &&
        other.sortBy == sortBy &&
        other.direction == direction &&
        other.genre == genre &&
        other.likedOnly == likedOnly;
  }

  @override
  int get hashCode {
    return Object.hash(searchQuery, sortBy, direction, genre, likedOnly);
  }
}

/// Clean domain model for a locally indexed audio track.
@immutable
class LibraryTrack {
  const LibraryTrack({
    required this.sourceKey,
    required this.contentUri,
    required this.filePath,
    required this.folderPath,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.dateAddedMs,
    required this.dateModifiedMs,
    required this.fileSizeBytes,
    this.id,
    this.mediaStoreId,
    this.trackNumber,
    this.genre,
    this.artworkPath,
    this.isLiked = false,
  });

  final int? id;
  final String sourceKey;
  final int? mediaStoreId;
  final String contentUri;
  final String filePath;
  final String folderPath;
  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final int? trackNumber;
  final String? genre;
  final String? artworkPath;
  final int dateAddedMs;
  final int dateModifiedMs;
  final int fileSizeBytes;
  final bool isLiked;

  TrackSummary toTrackSummary() {
    return TrackSummary(
      id: sourceKey,
      title: title,
      artist: artist,
      album: album,
      duration: duration,
      artworkPath: artworkPath,
      contentUri: contentUri,
      filePath: filePath,
      sourceLabel: 'Local',
    );
  }

  MusicSourceTrack toMusicSourceTrack() {
    return MusicSourceTrack(
      sourceId: 'local_device',
      trackId: sourceKey,
      title: title,
      artist: artist,
      album: album,
      duration: duration,
      sourceLabel: 'Local',
      trackNumber: trackNumber,
      genre: genre,
      artworkPath: artworkPath,
      contentUri: contentUri,
      filePath: filePath,
    );
  }

  LibraryTrack copyWith({
    bool? isLiked,
  }) {
    return LibraryTrack(
      id: id,
      sourceKey: sourceKey,
      mediaStoreId: mediaStoreId,
      contentUri: contentUri,
      filePath: filePath,
      folderPath: folderPath,
      title: title,
      artist: artist,
      album: album,
      duration: duration,
      trackNumber: trackNumber,
      genre: genre,
      artworkPath: artworkPath,
      dateAddedMs: dateAddedMs,
      dateModifiedMs: dateModifiedMs,
      fileSizeBytes: fileSizeBytes,
      isLiked: isLiked ?? this.isLiked,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is LibraryTrack &&
        other.id == id &&
        other.sourceKey == sourceKey &&
        other.mediaStoreId == mediaStoreId &&
        other.contentUri == contentUri &&
        other.filePath == filePath &&
        other.folderPath == folderPath &&
        other.title == title &&
        other.artist == artist &&
        other.album == album &&
        other.duration == duration &&
        other.trackNumber == trackNumber &&
        other.genre == genre &&
        other.artworkPath == artworkPath &&
        other.dateAddedMs == dateAddedMs &&
        other.dateModifiedMs == dateModifiedMs &&
        other.fileSizeBytes == fileSizeBytes &&
        other.isLiked == isLiked;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      sourceKey,
      mediaStoreId,
      contentUri,
      filePath,
      folderPath,
      title,
      artist,
      album,
      duration,
      trackNumber,
      genre,
      artworkPath,
      dateAddedMs,
      dateModifiedMs,
      fileSizeBytes,
      isLiked,
    );
  }
}

/// Aggregated album summary derived from indexed local tracks.
@immutable
class LibraryAlbum {
  const LibraryAlbum({
    required this.albumKey,
    required this.name,
    required this.artist,
    required this.trackCount,
    required this.totalDuration,
    this.artworkPath,
  });

  final String albumKey;
  final String name;
  final String artist;
  final int trackCount;
  final Duration totalDuration;
  final String? artworkPath;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is LibraryAlbum &&
        other.albumKey == albumKey &&
        other.name == name &&
        other.artist == artist &&
        other.trackCount == trackCount &&
        other.totalDuration == totalDuration &&
        other.artworkPath == artworkPath;
  }

  @override
  int get hashCode {
    return Object.hash(
      albumKey,
      name,
      artist,
      trackCount,
      totalDuration,
      artworkPath,
    );
  }
}

/// Aggregated artist summary derived from indexed local tracks.
@immutable
class LibraryArtist {
  const LibraryArtist({
    required this.name,
    required this.trackCount,
    required this.albumCount,
    this.artworkPath,
  });

  final String name;
  final int trackCount;
  final int albumCount;
  final String? artworkPath;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is LibraryArtist &&
        other.name == name &&
        other.trackCount == trackCount &&
        other.albumCount == albumCount &&
        other.artworkPath == artworkPath;
  }

  @override
  int get hashCode => Object.hash(name, trackCount, albumCount, artworkPath);
}

/// Discovered or configured audio directory entry for exclusion management.
@immutable
class AudioFolderInfo {
  const AudioFolderInfo({
    required this.folderPath,
    required this.folderName,
    required this.trackCount,
    required this.isExcluded,
  });

  final String folderPath;
  final String folderName;
  final int trackCount;
  final bool isExcluded;
}

/// Lightweight inventory snapshot entry returned by [LocalAudioScanner].
@immutable
class RawAudioInventoryItem {
  const RawAudioInventoryItem({
    required this.mediaStoreId,
    required this.contentUri,
    required this.filePath,
    required this.folderPath,
    required this.dateAddedMs,
    required this.dateModifiedMs,
    required this.fileSizeBytes,
    this.title,
    this.artist,
    this.album,
    this.durationMs,
    this.trackNumber,
    this.genre,
  });

  final int mediaStoreId;
  final String contentUri;
  final String filePath;
  final String folderPath;
  final String? title;
  final String? artist;
  final String? album;
  final int? durationMs;
  final int? trackNumber;
  final String? genre;
  final int dateAddedMs;
  final int dateModifiedMs;
  final int fileSizeBytes;
}

/// Deeply extracted tags and cached artwork for a single audio file.
@immutable
class ExtractedAudioMetadata {
  const ExtractedAudioMetadata({
    required this.filePath,
    this.title,
    this.artist,
    this.album,
    this.durationMs,
    this.trackNumber,
    this.genre,
    this.artworkPath,
  });

  final String filePath;
  final String? title;
  final String? artist;
  final String? album;
  final int? durationMs;
  final int? trackNumber;
  final String? genre;
  final String? artworkPath;
}

/// Platform-agnostic scanner contract implemented by Android MediaStore bridge.
abstract interface class LocalAudioScanner {
  Future<MediaPermissionStatus> checkPermission();

  Future<MediaPermissionStatus> requestPermission();

  Future<void> requestNotificationPermission();

  Future<bool> openAppSettings();

  Future<String?> pickPlaylistArtwork();

  Future<List<RawAudioInventoryItem>> scanInventory({
    int minDurationMs = 5000,
  });

  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<RawAudioInventoryItem> items,
  );
}

/// Live progress snapshot emitted while scanning local audio.
@immutable
class LibraryScanProgress {
  const LibraryScanProgress({
    this.isScanning = false,
    this.phaseLabel = '',
    this.processedItems = 0,
    this.totalItems = 0,
  });

  final bool isScanning;
  final String phaseLabel;
  final int processedItems;
  final int totalItems;

  double? get fraction {
    if (!isScanning || totalItems <= 0) {
      return null;
    }
    return (processedItems / totalItems).clamp(0.0, 1.0);
  }
}

/// Summary returned after an incremental or full local library sync.
@immutable
class LibrarySyncSummary {
  const LibrarySyncSummary({
    this.addedCount = 0,
    this.updatedCount = 0,
    this.removedCount = 0,
    this.skippedCount = 0,
    this.totalTracks = 0,
    this.permissionDenied = false,
  });

  final int addedCount;
  final int updatedCount;
  final int removedCount;
  final int skippedCount;
  final int totalTracks;
  final bool permissionDenied;
}
