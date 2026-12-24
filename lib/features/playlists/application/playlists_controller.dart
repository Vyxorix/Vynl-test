import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/playlists/data/playlist_repository.dart';
import 'package:vynl/features/playlists/domain/playlist_models.dart';

final playlistRepositoryProvider = Provider<PlaylistRepository>((ref) {
  return PlaylistRepository(ref.watch(libraryDatabaseProvider));
});

final playlistsControllerProvider =
    NotifierProvider<PlaylistsController, PlaylistsState>(
  PlaylistsController.new,
);

/// Immutable view state for playlists, optional folders, and play history.
@immutable
class PlaylistsState {
  const PlaylistsState({
    this.playlists = const <PlaylistSummary>[],
    this.folders = const <PlaylistFolder>[],
    this.recentlyPlayed = const <ListeningHistoryEntry>[],
    this.selectedFolderId,
    this.isLoaded = false,
  });

  final List<PlaylistSummary> playlists;
  final List<PlaylistFolder> folders;
  final List<ListeningHistoryEntry> recentlyPlayed;
  final int? selectedFolderId;
  final bool isLoaded;

  List<PlaylistSummary> get pinnedPlaylists =>
      playlists.where((p) => p.isPinned).toList(growable: false);

  List<PlaylistSummary> get filteredPlaylists {
    final folderId = selectedFolderId;
    if (folderId == null) {
      return playlists;
    }
    return playlists
        .where((p) => p.folderId == folderId)
        .toList(growable: false);
  }

  static const Object _unset = Object();

  PlaylistsState copyWith({
    List<PlaylistSummary>? playlists,
    List<PlaylistFolder>? folders,
    List<ListeningHistoryEntry>? recentlyPlayed,
    Object? selectedFolderId = _unset,
    bool? isLoaded,
  }) {
    return PlaylistsState(
      playlists: playlists ?? this.playlists,
      folders: folders ?? this.folders,
      recentlyPlayed: recentlyPlayed ?? this.recentlyPlayed,
      selectedFolderId: identical(selectedFolderId, _unset)
          ? this.selectedFolderId
          : selectedFolderId as int?,
      isLoaded: isLoaded ?? this.isLoaded,
    );
  }
}

/// Manages persistent playlists, optional folders, pins, and play history.
class PlaylistsController extends Notifier<PlaylistsState> {
  @override
  PlaylistsState build() => const PlaylistsState();

  Future<void> refresh() async {
    final repo = ref.read(playlistRepositoryProvider);
    final results = await Future.wait<Object>(<Future<Object>>[
      repo.loadPlaylists(),
      repo.loadFolders(),
      repo.loadRecentlyPlayed(limit: 20),
    ]);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      playlists: results[0] as List<PlaylistSummary>,
      folders: results[1] as List<PlaylistFolder>,
      recentlyPlayed: results[2] as List<ListeningHistoryEntry>,
      isLoaded: true,
    );
  }

  void selectFolderFilter(int? folderId) {
    state = state.copyWith(selectedFolderId: folderId);
  }

  Future<int> createPlaylist({
    required String name,
    String description = '',
    String? artworkPath,
    int? folderId,
    bool isPinned = false,
  }) async {
    final id = await ref.read(playlistRepositoryProvider).createPlaylist(
          name: name,
          description: description,
          artworkPath: artworkPath,
          folderId: folderId,
          isPinned: isPinned,
        );
    await refresh();
    return id;
  }

  Future<void> updatePlaylist({
    required int id,
    required String name,
    required String description,
    String? artworkPath,
    bool clearArtwork = false,
    int? folderId,
    bool updateFolder = false,
    bool? isPinned,
  }) async {
    await ref.read(playlistRepositoryProvider).updatePlaylist(
          id: id,
          name: name,
          description: description,
          artworkPath: artworkPath,
          clearArtwork: clearArtwork,
          folderId: folderId,
          updateFolder: updateFolder,
          isPinned: isPinned,
        );
    await refresh();
  }

  Future<void> togglePinned(PlaylistSummary playlist) async {
    await ref
        .read(playlistRepositoryProvider)
        .setPlaylistPinned(playlist.id, pinned: !playlist.isPinned);
    await refresh();
  }

  Future<void> deletePlaylist(int id) async {
    await ref.read(playlistRepositoryProvider).deletePlaylist(id);
    await refresh();
  }

  Future<int> createFolder(String name) async {
    final id = await ref.read(playlistRepositoryProvider).createFolder(name);
    await refresh();
    return id;
  }

  Future<void> deleteFolder(int folderId) async {
    await ref.read(playlistRepositoryProvider).deleteFolder(folderId);
    if (state.selectedFolderId == folderId) {
      state = state.copyWith(selectedFolderId: null);
    }
    await refresh();
  }

  Future<List<LibraryTrack>> loadPlaylistTracks(int playlistId) {
    return ref.read(playlistRepositoryProvider).loadPlaylistTracks(playlistId);
  }

  Future<PlaylistAddResult> addTracksToPlaylist(
    int playlistId,
    Iterable<String> sourceKeys,
  ) async {
    final result = await ref
        .read(playlistRepositoryProvider)
        .addTracksToPlaylist(playlistId, sourceKeys);
    await refresh();
    return result;
  }

  Future<void> removeTracksFromPlaylist(
    int playlistId,
    Iterable<String> sourceKeys,
  ) async {
    await ref
        .read(playlistRepositoryProvider)
        .removeTracksFromPlaylist(playlistId, sourceKeys);
    await refresh();
  }

  Future<void> reorderPlaylistTracks(
    int playlistId,
    List<String> orderedSourceKeys,
  ) async {
    await ref
        .read(playlistRepositoryProvider)
        .reorderPlaylistTracks(playlistId, orderedSourceKeys);
    await refresh();
  }

  Future<void> recordPlayedTrack(String sourceKey) async {
    try {
      await ref.read(playlistRepositoryProvider).recordPlayedTrack(sourceKey);
      final recent = await ref
          .read(playlistRepositoryProvider)
          .loadRecentlyPlayed(limit: 20);
      if (ref.mounted) {
        state = state.copyWith(recentlyPlayed: recent);
      }
    } on Object {
      // History failure must never interrupt playback.
    }
  }
}
