import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/core/diagnostics/local_log.dart';
import 'package:vynl/features/library/application/library_sync_service.dart';
import 'package:vynl/features/library/data/android_local_audio_scanner.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/data/local_library_repository.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/playlists/application/playlists_controller.dart';
import 'package:vynl/features/settings/application/visual_preferences.dart';

final libraryDatabaseProvider = Provider<LibraryDatabase>((ref) {
  throw UnimplementedError(
    'libraryDatabaseProvider must be overridden at app startup.',
  );
});

final localAudioScannerProvider = Provider<LocalAudioScanner>((ref) {
  return const AndroidLocalAudioScanner();
});

final localLibraryRepositoryProvider = Provider<LocalLibraryRepository>((ref) {
  final db = ref.watch(libraryDatabaseProvider);
  return LocalLibraryRepository(db);
});

final librarySyncServiceProvider = Provider<LibrarySyncService>((ref) {
  final minDurationMs = ref.watch(
    visualAndScanPrefsProvider.select((p) => p.minTrackDurationMs),
  );
  return LibrarySyncService(
    scanner: ref.watch(localAudioScannerProvider),
    repository: ref.watch(localLibraryRepositoryProvider),
    minDurationMs: minDurationMs,
  );
});

final libraryControllerProvider =
    NotifierProvider<LibraryController, LibraryState>(LibraryController.new);

/// Immutable view state for local library browsing, sorting, and scanning.
@immutable
class LibraryState {
  const LibraryState({
    this.isInitialized = false,
    this.isLoading = false,
    this.permissionStatus = MediaPermissionStatus.unknown,
    this.scanProgress = const LibraryScanProgress(),
    this.selectedSection = LibrarySection.songs,
    this.filter = const LibraryQueryFilter(),
    this.tracks = const <LibraryTrack>[],
    this.recentTracks = const <LibraryTrack>[],
    this.albums = const <LibraryAlbum>[],
    this.artists = const <LibraryArtist>[],
    this.folders = const <AudioFolderInfo>[],
    this.genres = const <String>[],
    this.excludedFolders = const <String>{},
    this.totalTrackCount = 0,
    this.likedCount = 0,
    this.lastScanMs,
    this.lastSyncSummary,
    this.errorMessage,
  });

  final bool isInitialized;
  final bool isLoading;
  final MediaPermissionStatus permissionStatus;
  final LibraryScanProgress scanProgress;
  final LibrarySection selectedSection;
  final LibraryQueryFilter filter;
  final List<LibraryTrack> tracks;
  final List<LibraryTrack> recentTracks;
  final List<LibraryAlbum> albums;
  final List<LibraryArtist> artists;
  final List<AudioFolderInfo> folders;
  final List<String> genres;
  final Set<String> excludedFolders;
  final int totalTrackCount;
  final int likedCount;
  final int? lastScanMs;
  final LibrarySyncSummary? lastSyncSummary;
  final String? errorMessage;

  static const Object _unset = Object();

  LibraryState copyWith({
    bool? isInitialized,
    bool? isLoading,
    MediaPermissionStatus? permissionStatus,
    LibraryScanProgress? scanProgress,
    LibrarySection? selectedSection,
    LibraryQueryFilter? filter,
    List<LibraryTrack>? tracks,
    List<LibraryTrack>? recentTracks,
    List<LibraryAlbum>? albums,
    List<LibraryArtist>? artists,
    List<AudioFolderInfo>? folders,
    List<String>? genres,
    Set<String>? excludedFolders,
    int? totalTrackCount,
    int? likedCount,
    Object? lastScanMs = _unset,
    Object? lastSyncSummary = _unset,
    Object? errorMessage = _unset,
  }) {
    return LibraryState(
      isInitialized: isInitialized ?? this.isInitialized,
      isLoading: isLoading ?? this.isLoading,
      permissionStatus: permissionStatus ?? this.permissionStatus,
      scanProgress: scanProgress ?? this.scanProgress,
      selectedSection: selectedSection ?? this.selectedSection,
      filter: filter ?? this.filter,
      tracks: tracks ?? this.tracks,
      recentTracks: recentTracks ?? this.recentTracks,
      albums: albums ?? this.albums,
      artists: artists ?? this.artists,
      folders: folders ?? this.folders,
      genres: genres ?? this.genres,
      excludedFolders: excludedFolders ?? this.excludedFolders,
      totalTrackCount: totalTrackCount ?? this.totalTrackCount,
      likedCount: likedCount ?? this.likedCount,
      lastScanMs:
          identical(lastScanMs, _unset) ? this.lastScanMs : lastScanMs as int?,
      lastSyncSummary: identical(lastSyncSummary, _unset)
          ? this.lastSyncSummary
          : lastSyncSummary as LibrarySyncSummary?,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

/// Manages local audio permissions, incremental sync, and library queries.
class LibraryController extends Notifier<LibraryState> {
  @override
  LibraryState build() => const LibraryState();

  Future<void> initialize() async {
    if (state.isInitialized) {
      return;
    }

    state = state.copyWith(isLoading: true, errorMessage: null);
    final scanner = ref.read(localAudioScannerProvider);
    final syncService = ref.read(librarySyncServiceProvider);

    try {
      final permission = await scanner.checkPermission();
      if (!ref.mounted) return;

      await _reloadFromDatabase(permissionStatus: permission);
      if (!ref.mounted) return;

      state = state.copyWith(isInitialized: true, isLoading: false);

      if (permission == MediaPermissionStatus.granted &&
          await syncService.shouldAutoSync()) {
        await refresh(forceFullRescan: false);
      }
    } catch (error) {
      VynlLocalLog.record('library', 'Load failed: $error');
      if (!ref.mounted) return;
      state = state.copyWith(
        isInitialized: true,
        isLoading: false,
        errorMessage: 'Unable to load local library: $error',
      );
    }
  }

  Future<void> requestPermissionAndScan() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final scanner = ref.read(localAudioScannerProvider);

    try {
      final status = await scanner.requestPermission();
      if (!ref.mounted) return;
      state = state.copyWith(permissionStatus: status, isLoading: false);
      if (status == MediaPermissionStatus.granted) {
        await refresh(forceFullRescan: false);
      }
    } catch (error) {
      VynlLocalLog.record('library', 'Permission check failed: $error');
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Permission check failed: $error',
      );
    }
  }

  Future<void> recheckPermissionAfterSettings() async {
    final scanner = ref.read(localAudioScannerProvider);
    final status = await scanner.checkPermission();
    if (!ref.mounted) return;
    final wasGranted = state.permissionStatus == MediaPermissionStatus.granted;
    state = state.copyWith(permissionStatus: status);
    if (!wasGranted && status == MediaPermissionStatus.granted) {
      await refresh(forceFullRescan: false);
    }
  }

  Future<bool> openAppSettings() {
    return ref.read(localAudioScannerProvider).openAppSettings();
  }

  Future<void> refresh({bool forceFullRescan = false}) async {
    final syncService = ref.read(librarySyncServiceProvider);
    final scanner = ref.read(localAudioScannerProvider);

    try {
      final permission = await scanner.checkPermission();
      if (!ref.mounted) return;
      if (permission != MediaPermissionStatus.granted) {
        await _reloadFromDatabase(permissionStatus: permission);
        return;
      }

      state = state.copyWith(
        permissionStatus: permission,
        errorMessage: null,
        scanProgress: const LibraryScanProgress(
          isScanning: true,
          phaseLabel: 'Checking local library...',
        ),
      );

      final summary = await syncService.sync(
        forceFullRescan: forceFullRescan,
        onProgress: (progress) {
          if (ref.mounted) {
            state = state.copyWith(scanProgress: progress);
          }
        },
      );
      if (!ref.mounted) return;

      await _reloadFromDatabase(
        permissionStatus: permission,
        lastSyncSummary: summary,
      );
      if (!ref.mounted) return;
      state = state.copyWith(
        scanProgress: const LibraryScanProgress(isScanning: false),
      );
    } catch (error) {
      VynlLocalLog.record('library', 'Scan failed: $error');
      if (!ref.mounted) return;
      state = state.copyWith(
        scanProgress: const LibraryScanProgress(isScanning: false),
        errorMessage: 'Library scan failed: $error',
      );
    }
  }

  void setSection(LibrarySection section) {
    if (state.selectedSection == section) {
      return;
    }
    state = state.copyWith(selectedSection: section);
  }

  Future<void> updateFilter(LibraryQueryFilter nextFilter) async {
    if (state.filter == nextFilter) {
      return;
    }
    state = state.copyWith(filter: nextFilter);
    await _reloadFromDatabase();
  }

  Future<void> setSortOption(LibrarySortOption sortBy) async {
    if (state.filter.sortBy == sortBy) {
      await toggleSortDirection();
      return;
    }
    await updateFilter(state.filter.copyWith(sortBy: sortBy));
  }

  Future<void> toggleSortDirection() async {
    final nextDir = state.filter.direction == SortDirection.ascending
        ? SortDirection.descending
        : SortDirection.ascending;
    await updateFilter(state.filter.copyWith(direction: nextDir));
  }

  Future<void> setGenreFilter(String? genre) async {
    await updateFilter(state.filter.copyWith(genre: genre));
  }

  Future<void> setSearchFilter(String query) async {
    await updateFilter(state.filter.copyWith(searchQuery: query));
  }

  Future<void> toggleTrackLiked(LibraryTrack track) async {
    final repository = ref.read(localLibraryRepositoryProvider);
    final nextLiked = !track.isLiked;
    await repository.setTrackLiked(track.sourceKey, nextLiked);
    if (!ref.mounted) return;
    await _reloadFromDatabase();
  }

  Future<void> setTrackLikedByKey(
    String sourceKey, {
    required bool isLiked,
  }) async {
    final repository = ref.read(localLibraryRepositoryProvider);
    await repository.setTrackLiked(sourceKey, isLiked);
    if (!ref.mounted) return;
    await _reloadFromDatabase();
  }

  Future<void> setTracksLikedBatch(
    Iterable<String> sourceKeys, {
    required bool isLiked,
  }) async {
    final db = ref.read(libraryDatabaseProvider);
    final rawDb = await db.database;
    final keys = sourceKeys.where((k) => k.isNotEmpty).toSet().toList();
    if (keys.isEmpty) return;
    await rawDb.transaction((txn) async {
      final batch = txn.batch();
      for (final key in keys) {
        batch.update(
          'tracks',
          <String, Object?>{'is_liked': isLiked ? 1 : 0},
          where: 'source_key = ?',
          whereArgs: <Object?>[key],
        );
      }
      await batch.commit(noResult: true);
    });
    if (!ref.mounted) return;
    await _reloadFromDatabase();
  }

  Future<void> setFolderExcluded(
    String folderPath, {
    required bool excluded,
  }) async {
    final repository = ref.read(localLibraryRepositoryProvider);
    await repository.setFolderExcluded(folderPath, excluded: excluded);
    if (!ref.mounted) return;
    if (state.permissionStatus == MediaPermissionStatus.granted) {
      await refresh(forceFullRescan: false);
    } else {
      await _reloadFromDatabase();
    }
  }

  Future<void> setAllFoldersExcluded(
    Iterable<String> folderPaths, {
    required bool excluded,
  }) async {
    final repository = ref.read(localLibraryRepositoryProvider);
    await repository.setAllFoldersExcluded(folderPaths, excluded: excluded);
    if (!ref.mounted) return;
    if (state.permissionStatus == MediaPermissionStatus.granted) {
      await refresh(forceFullRescan: false);
    } else {
      await _reloadFromDatabase();
    }
  }

  Future<List<LibraryTrack>> findMissingFileTracks() async {
    final repository = ref.read(localLibraryRepositoryProvider);
    final allTracks = await repository.queryTracks(const LibraryQueryFilter());
    final missing = <LibraryTrack>[];
    for (final track in allTracks) {
      final path = track.filePath.trim();
      if (!path.startsWith('/')) {
        continue;
      }
      if (!File(path).existsSync()) {
        missing.add(track);
      }
    }
    return missing;
  }

  Future<int> removeMissingTracks(List<String> sourceKeys) async {
    final repository = ref.read(localLibraryRepositoryProvider);
    final deleted = await repository.deleteTracksBySourceKeys(sourceKeys);
    if (ref.mounted) {
      await _reloadFromDatabase();
    }
    return deleted;
  }

  Future<void> refreshFromDatabase() => _reloadFromDatabase();

  Future<void> _reloadFromDatabase({
    MediaPermissionStatus? permissionStatus,
    LibrarySyncSummary? lastSyncSummary,
  }) async {
    final repository = ref.read(localLibraryRepositoryProvider);
    final syncService = ref.read(librarySyncServiceProvider);
    final effectiveFilter = state.selectedSection == LibrarySection.liked
        ? state.filter.copyWith(likedOnly: true)
        : state.filter;

    final results = await Future.wait<Object?>(<Future<Object?>>[
      repository.queryTracks(effectiveFilter),
      repository.queryRecentlyAdded(limit: 12),
      repository.queryAlbums(
        searchQuery: state.filter.searchQuery,
        direction: state.filter.direction,
      ),
      repository.queryArtists(
        searchQuery: state.filter.searchQuery,
        direction: state.filter.direction,
      ),
      repository.queryFolders(
        discoveredFolders: syncService.lastDiscoveredFolders,
      ),
      repository.queryGenres(),
      repository.getExcludedFolders(),
      repository.countTracks(),
      repository.countTracks(likedOnly: true),
      repository.getLastScanTimeMs(),
    ]);

    if (!ref.mounted) return;
    state = state.copyWith(
      permissionStatus: permissionStatus ?? state.permissionStatus,
      tracks: results[0]! as List<LibraryTrack>,
      recentTracks: results[1]! as List<LibraryTrack>,
      albums: results[2]! as List<LibraryAlbum>,
      artists: results[3]! as List<LibraryArtist>,
      folders: results[4]! as List<AudioFolderInfo>,
      genres: results[5]! as List<String>,
      excludedFolders: results[6]! as Set<String>,
      totalTrackCount: results[7]! as int,
      likedCount: results[8]! as int,
      lastScanMs: results[9] as int?,
      lastSyncSummary: lastSyncSummary ?? state.lastSyncSummary,
    );
    unawaited(ref.read(playlistsControllerProvider.notifier).refresh());
  }
}
