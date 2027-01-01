import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:vynl/core/diagnostics/local_log.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/online/data/online_audio_bridge.dart';
import 'package:vynl/features/online/data/online_cache_repository.dart';
import 'package:vynl/features/online/data/online_music_source_provider.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/sources/application/sources_providers.dart';

final onlineAudioBridgeProvider = Provider<OnlineAudioBridge>((ref) {
  return const AndroidOnlineAudioBridge();
});

final onlineCacheRepositoryProvider = Provider<OnlineCacheRepository>((ref) {
  return OnlineCacheRepository(ref.watch(libraryDatabaseProvider));
});

final onlineMusicSourceProvider = Provider<OnlineMusicSourceProvider>((ref) {
  return OnlineMusicSourceProvider(
    bridge: ref.watch(onlineAudioBridgeProvider),
    cacheRepository: ref.watch(onlineCacheRepositoryProvider),
  );
});

final onlineControllerProvider =
    NotifierProvider<OnlineController, OnlineState>(OnlineController.new);

/// Immutable view state for on-device online streaming & recommendations.
@immutable
class OnlineState {
  const OnlineState({
    this.recommendations = const OnlineRecommendations(),
    this.isLoadingRecs = false,
    this.isResolvingStream = false,
    this.backoffRemainingSec = 0,
    this.backoffMessage,
    this.errorMessage,
    this.activeDownloadIds = const <String>{},
    this.completedDownloadsById = const <String, String>{},
  });

  final OnlineRecommendations recommendations;
  final bool isLoadingRecs;
  final bool isResolvingStream;
  final int backoffRemainingSec;
  final String? backoffMessage;
  final String? errorMessage;
  final Set<String> activeDownloadIds;
  final Map<String, String> completedDownloadsById;

  bool get isBackedOff => backoffRemainingSec > 0;

  static const Object _unset = Object();

  OnlineState copyWith({
    OnlineRecommendations? recommendations,
    bool? isLoadingRecs,
    bool? isResolvingStream,
    int? backoffRemainingSec,
    Object? backoffMessage = _unset,
    Object? errorMessage = _unset,
    Set<String>? activeDownloadIds,
    Map<String, String>? completedDownloadsById,
  }) {
    return OnlineState(
      recommendations: recommendations ?? this.recommendations,
      isLoadingRecs: isLoadingRecs ?? this.isLoadingRecs,
      isResolvingStream: isResolvingStream ?? this.isResolvingStream,
      backoffRemainingSec: backoffRemainingSec ?? this.backoffRemainingSec,
      backoffMessage: identical(backoffMessage, _unset)
          ? this.backoffMessage
          : backoffMessage as String?,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      activeDownloadIds: activeDownloadIds ?? this.activeDownloadIds,
      completedDownloadsById:
          completedDownloadsById ?? this.completedDownloadsById,
    );
  }
}

/// Coordinates lazy stream resolution, on-device recommendations, metadata
/// caching, explicit offline downloads, and rate-limit backoff.
class OnlineController extends Notifier<OnlineState> {
  final Map<String, OnlineStreamResolution> _streamCache =
      <String, OnlineStreamResolution>{};
  String? _lastPrefetchedUrl;
  bool _recsFetchInFlight = false;

  @override
  OnlineState build() {
    unawaited(Future<void>.microtask(_hydrateFromCache));
    return const OnlineState();
  }

  bool get _canUseNetwork {
    final offlineMode = ref.read(downloadsControllerProvider).offlineMode;
    if (offlineMode) {
      return false;
    }
    final registry = ref.read(sourceRegistryProvider);
    final source = ref.read(onlineMusicSourceProvider);
    return registry.isSourceEnabled(source.descriptor);
  }

  Future<void> _hydrateFromCache() async {
    try {
      final cache = ref.read(onlineCacheRepositoryProvider);
      final cachedRecs = await cache.loadRecommendations();
      final downloads = ref.read(downloadsControllerProvider).downloads;
      final completed = <String, String>{};
      for (final d in downloads) {
        if (d.sourceId == OnlineSourceConstants.sourceId &&
            d.status == DownloadStatus.completed &&
            File(d.destinationPath).existsSync()) {
          completed[d.trackId] = d.destinationPath;
        }
      }
      final status = await ref.read(onlineAudioBridgeProvider).getStatus();
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(
        recommendations: cachedRecs,
        backoffRemainingSec: status.backoffRemainingSec,
        backoffMessage: status.backoffReason,
        completedDownloadsById: completed,
      );
      if (!cachedRecs.isFresh() && _canUseNetwork && !status.isBackedOff) {
        unawaited(loadRecommendations());
      }
    } on Object catch (error) {
      VynlLocalLog.record('online', 'Hydrate cache failed: $error');
    }
  }

  /// Resolves a completed offline download path for an online track ID if any.
  String? localFilePathForUrl(String? watchUrl) {
    if (watchUrl == null || watchUrl.isEmpty) {
      return null;
    }
    for (final entry in state.completedDownloadsById.entries) {
      if (watchUrl.contains(entry.key) && File(entry.value).existsSync()) {
        return entry.value;
      }
    }
    return null;
  }

  /// Lazily resolves a single audio stream URL (never pre-fetching playlists).
  Future<OnlineStreamResolution?> resolveStreamUrl(
    String watchUrl, {
    bool isPrefetch = false,
  }) async {
    final cached = _streamCache[watchUrl];
    if (cached != null && !cached.isExpired) {
      return cached;
    }
    if (!_canUseNetwork) {
      return null;
    }
    if (state.isBackedOff && !isPrefetch) {
      return null;
    }

    if (!isPrefetch) {
      state = state.copyWith(isResolvingStream: true, errorMessage: null);
    }
    try {
      final resolved =
          await ref.read(onlineAudioBridgeProvider).resolveStream(watchUrl);
      _streamCache[watchUrl] = resolved;
      if (ref.mounted) {
        state = state.copyWith(
          isResolvingStream: false,
          backoffRemainingSec: 0,
          backoffMessage: null,
        );
        // Fold related tracks/playlists straight into recommendations with
        // ZERO additional network requests.
        if (resolved.relatedTracks.isNotEmpty ||
            resolved.relatedPlaylists.isNotEmpty) {
          unawaited(_mergeRelatedIntoRecommendations(resolved));
        }
      }
      return resolved;
    } on OnlineExtractorException catch (error) {
      VynlLocalLog.record('online', 'Stream resolve failed: ${error.message}');
      if (ref.mounted) {
        if (error.isBackoff) {
          state = state.copyWith(
            isResolvingStream: false,
            backoffRemainingSec: error.backoffRemainingSec > 0
                ? error.backoffRemainingSec
                : 180,
            backoffMessage: error.message,
            errorMessage: error.message,
          );
        } else if (!isPrefetch) {
          state = state.copyWith(
            isResolvingStream: false,
            errorMessage: error.message,
          );
        }
      }
      return null;
    } on Object catch (error) {
      VynlLocalLog.record('online', 'Stream resolve error: $error');
      if (ref.mounted && !isPrefetch) {
        state = state.copyWith(
          isResolvingStream: false,
          errorMessage: 'Unable to load audio stream right now.',
        );
      }
      return null;
    }
  }

  /// Lazily resolves at most ONE upcoming online track near end of playback.
  void prefetchNextIfNeeded(String? nextWatchUrl) {
    if (nextWatchUrl == null ||
        nextWatchUrl.isEmpty ||
        !OnlineSourceConstants.isYouTubeTrackUrl(nextWatchUrl) ||
        nextWatchUrl == _lastPrefetchedUrl ||
        localFilePathForUrl(nextWatchUrl) != null) {
      return;
    }
    _lastPrefetchedUrl = nextWatchUrl;
    unawaited(resolveStreamUrl(nextWatchUrl, isPrefetch: true));
  }

  /// On-device recommendation loader using local seeds + SQLite cache.
  Future<void> loadRecommendations({bool forceRefresh = false}) async {
    if (_recsFetchInFlight || !_canUseNetwork) {
      return;
    }
    if (!forceRefresh && state.recommendations.isFresh()) {
      return;
    }
    if (state.isBackedOff && !forceRefresh) {
      return;
    }

    _recsFetchInFlight = true;
    state = state.copyWith(isLoadingRecs: true, errorMessage: null);
    try {
      final cache = ref.read(onlineCacheRepositoryProvider);
      final bridge = ref.read(onlineAudioBridgeProvider);
      final seeds = await cache.readLocalTasteSeeds();
      final seedQuery = seeds.isNotEmpty ? seeds.first : 'chill indie music';
      final seedLabel = seeds.isNotEmpty ? 'Based on ${seeds.first}' : null;

      final songRes = await bridge.search(seedQuery, filter: 'music_songs');
      final playlistRes =
          await bridge.search('$seedQuery mix', filter: 'music_playlists');

      final dedupSongs = _dedupTracks(songRes.tracks).take(12).toList();
      final dedupPlaylists =
          _dedupPlaylists(playlistRes.playlists).take(8).toList();

      final recs = OnlineRecommendations(
        songs: dedupSongs,
        playlists: dedupPlaylists,
        seedLabel: seedLabel,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      await cache.upsertTracks(dedupSongs);
      await cache.saveRecommendations(recs);
      if (ref.mounted) {
        state = state.copyWith(
          recommendations: recs,
          isLoadingRecs: false,
          backoffRemainingSec: 0,
          backoffMessage: null,
        );
      }
      unawaited(_cacheRecThumbnails(dedupSongs, dedupPlaylists));
    } on OnlineExtractorException catch (error) {
      VynlLocalLog.record('online', 'Recs load failed: ${error.message}');
      if (ref.mounted) {
        state = state.copyWith(
          isLoadingRecs: false,
          backoffRemainingSec:
              error.isBackoff ? error.backoffRemainingSec.clamp(30, 600) : 0,
          backoffMessage: error.isBackoff ? error.message : null,
          errorMessage: error.message,
        );
      }
    } on Object catch (error) {
      VynlLocalLog.record('online', 'Recs error: $error');
      if (ref.mounted) {
        state = state.copyWith(
          isLoadingRecs: false,
          errorMessage: 'Recommendations unavailable right now.',
        );
      }
    } finally {
      _recsFetchInFlight = false;
    }
  }

  Future<void> _mergeRelatedIntoRecommendations(
    OnlineStreamResolution resolved,
  ) async {
    final current = state.recommendations;
    final mergedSongs = _dedupTracks(
      <OnlineTrack>[...resolved.relatedTracks, ...current.songs],
    ).take(14).toList(growable: false);
    final mergedPlaylists = _dedupPlaylists(
      <OnlinePlaylist>[...resolved.relatedPlaylists, ...current.playlists],
    ).take(10).toList(growable: false);
    final updated = OnlineRecommendations(
      songs: mergedSongs,
      playlists: mergedPlaylists,
      seedLabel: current.seedLabel,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await ref.read(onlineCacheRepositoryProvider).saveRecommendations(updated);
    if (ref.mounted) {
      state = state.copyWith(recommendations: updated);
    }
  }

  Future<void> _cacheRecThumbnails(
    List<OnlineTrack> songs,
    List<OnlinePlaylist> playlists,
  ) async {
    final bridge = ref.read(onlineAudioBridgeProvider);
    final cache = ref.read(onlineCacheRepositoryProvider);
    final updatedSongs = <OnlineTrack>[];
    var changed = false;
    for (var i = 0; i < songs.length; i++) {
      final s = songs[i];
      if (i < 6 && s.localThumbPath == null && s.thumbnailUrl != null) {
        final local = await bridge.cacheThumbnail(s.thumbnailUrl!, s.url);
        if (local != null) {
          updatedSongs.add(s.copyWith(localThumbPath: local));
          changed = true;
          continue;
        }
      }
      updatedSongs.add(s);
    }
    final updatedPlaylists = <OnlinePlaylist>[];
    for (var i = 0; i < playlists.length; i++) {
      final pl = playlists[i];
      if (i < 6 && pl.localThumbPath == null && pl.thumbnailUrl != null) {
        final local = await bridge.cacheThumbnail(pl.thumbnailUrl!, pl.url);
        if (local != null) {
          updatedPlaylists.add(pl.copyWith(localThumbPath: local));
          changed = true;
          continue;
        }
      }
      updatedPlaylists.add(pl);
    }
    if (changed && ref.mounted) {
      final next = OnlineRecommendations(
        songs: updatedSongs,
        playlists: updatedPlaylists,
        seedLabel: state.recommendations.seedLabel,
        updatedAtMs: state.recommendations.updatedAtMs,
      );
      await cache.upsertTracks(updatedSongs);
      await cache.saveRecommendations(next);
      state = state.copyWith(recommendations: next);
    }
  }

  /// Metadata-only playlist loader backed by SQLite v9 cache (no stream fetch).
  Future<OnlinePlaylist?> loadPlaylist(
    String playlistUrl, {
    bool forceRefresh = false,
  }) async {
    final cache = ref.read(onlineCacheRepositoryProvider);
    if (!forceRefresh) {
      final cached = await cache.getPlaylist(playlistUrl);
      if (cached != null && cached.tracks.isNotEmpty) {
        return cached;
      }
    }
    if (!_canUseNetwork) {
      return cache.getPlaylist(playlistUrl);
    }
    try {
      final loaded =
          await ref.read(onlineAudioBridgeProvider).getPlaylist(playlistUrl);
      if (loaded != null) {
        await cache.savePlaylist(loaded);
      }
      return loaded;
    } on OnlineExtractorException catch (error) {
      VynlLocalLog.record('online', 'Playlist load failed: ${error.message}');
      if (ref.mounted && error.isBackoff) {
        state = state.copyWith(
          backoffRemainingSec: error.backoffRemainingSec.clamp(30, 600),
          backoffMessage: error.message,
        );
      }
      return cache.getPlaylist(playlistUrl);
    }
  }

  /// Downloads one online track strictly on explicit user tap, honoring
  /// Offline Mode, Wi-Fi-only policy, and app-managed storage paths.
  Future<bool> downloadOnlineTrack(OnlineTrack track) async {
    final downloadsState = ref.read(downloadsControllerProvider);
    if (downloadsState.offlineMode) {
      state = state.copyWith(
        errorMessage: 'Disable Offline mode to download tracks.',
      );
      return false;
    }
    if (downloadsState.wifiOnlyDownloads &&
        downloadsState.networkType != NetworkConnectionType.wifi) {
      state = state.copyWith(
        errorMessage: 'Wi-Fi required for downloads (Settings → Downloads).',
      );
      return false;
    }
    if (state.activeDownloadIds.contains(track.id) ||
        state.completedDownloadsById.containsKey(track.id)) {
      return false;
    }

    state = state.copyWith(
      activeDownloadIds: <String>{...state.activeDownloadIds, track.id},
      errorMessage: null,
    );
    try {
      final resolved = await resolveStreamUrl(track.url);
      if (resolved == null) {
        return false;
      }
      final baseDir = downloadsState.activeLocation?.path ??
          downloadsState.selectedLocationPath;
      if (baseDir == null || baseDir.isEmpty) {
        state = state.copyWith(
          errorMessage: 'No app-managed download folder available.',
        );
        return false;
      }
      final integrity = ref.read(downloadIntegrityServiceProvider);
      final destPath = p.join(
        baseDir,
        integrity.buildSafeFileName(
          sourceId: OnlineSourceConstants.sourceId,
          trackId: track.id,
          extension: resolved.extension,
        ),
      );
      final tempPath = '$destPath.part';
      final result =
          await ref.read(onlineAudioBridgeProvider).downloadAudioStream(
                streamUrl: resolved.streamUrl,
                destinationPath: destPath,
                tempPath: tempPath,
              );
      if (result['cancelled'] == true) {
        return false;
      }
      final savedPath = (result['filePath'] as String?) ?? destPath;
      final sha = result['sha256'] as String?;
      final bytes = (result['bytesDownloaded'] as num?)?.toInt() ?? 0;

      final repo = ref.read(downloadRepositoryProvider);
      final record = await repo.insertQueued(
        sourceId: OnlineSourceConstants.sourceId,
        trackId: track.id,
        title: track.title,
        artist: track.artist,
        album: OnlineSourceConstants.displayName,
        durationMs: track.durationMs,
        destinationPath: savedPath,
        tempPath: tempPath,
        status: DownloadStatus.completed,
        supportsPauseResume: false,
        requiresNetwork: true,
        totalBytes: bytes,
      );
      if (record != null) {
        await repo.updateStatus(
          id: record.id,
          status: DownloadStatus.completed,
          bytesDownloaded: bytes,
          totalBytes: bytes,
          actualSha256: sha,
        );
      }
      await ref.read(downloadsControllerProvider.notifier).refreshEnvironment();
      if (ref.mounted) {
        state = state.copyWith(
          completedDownloadsById: <String, String>{
            ...state.completedDownloadsById,
            track.id: savedPath,
          },
        );
      }
      return true;
    } on OnlineExtractorException catch (error) {
      VynlLocalLog.record('online', 'Download failed: ${error.message}');
      if (ref.mounted) {
        state = state.copyWith(
          errorMessage: error.message,
          backoffRemainingSec:
              error.isBackoff ? error.backoffRemainingSec.clamp(30, 600) : 0,
          backoffMessage: error.isBackoff ? error.message : null,
        );
      }
      return false;
    } finally {
      if (ref.mounted) {
        final next = Set<String>.from(state.activeDownloadIds)
          ..remove(track.id);
        state = state.copyWith(activeDownloadIds: next);
      }
    }
  }

  Future<void> clearBackoffAndRetry() async {
    await ref.read(onlineAudioBridgeProvider).resetBackoff();
    if (ref.mounted) {
      state = state.copyWith(
        backoffRemainingSec: 0,
        backoffMessage: null,
        errorMessage: null,
      );
      await loadRecommendations(forceRefresh: true);
    }
  }

  Future<bool> clearCookies() async {
    final cleared = await ref.read(onlineAudioBridgeProvider).clearCookies();
    _streamCache.clear();
    return cleared;
  }

  List<OnlineTrack> _dedupTracks(List<OnlineTrack> input) {
    final seen = <String>{};
    final out = <OnlineTrack>[];
    for (final t in input) {
      if (seen.add(t.url)) {
        out.add(t);
      }
    }
    return out;
  }

  List<OnlinePlaylist> _dedupPlaylists(List<OnlinePlaylist> input) {
    final seen = <String>{};
    final out = <OnlinePlaylist>[];
    for (final p in input) {
      if (seen.add(p.url)) {
        out.add(p);
      }
    }
    return out;
  }
}
