import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:vynl/core/diagnostics/local_log.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/online/data/online_audio_bridge.dart';
import 'package:vynl/features/online/data/online_cache_repository.dart';
import 'package:vynl/features/online/data/online_library_repository.dart';
import 'package:vynl/features/online/data/online_music_source_provider.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/online/domain/recommendation_engine.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';
import 'package:vynl/features/sources/application/sources_providers.dart';

final onlineAudioBridgeProvider = Provider<OnlineAudioBridge>((ref) {
  return const AndroidOnlineAudioBridge();
});

final onlineCacheRepositoryProvider = Provider<OnlineCacheRepository>((ref) {
  return OnlineCacheRepository(ref.watch(libraryDatabaseProvider));
});

final onlineLibraryRepositoryProvider =
    Provider<OnlineLibraryRepository>((ref) {
  return OnlineLibraryRepository(ref.watch(libraryDatabaseProvider));
});

final onlineMusicSourceProvider = Provider<OnlineMusicSourceProvider>((ref) {
  return OnlineMusicSourceProvider(
    bridge: ref.watch(onlineAudioBridgeProvider),
    cacheRepository: ref.watch(onlineCacheRepositoryProvider),
  );
});

final dataSaverEnabledProvider =
    NotifierProvider<DataSaverController, bool>(DataSaverController.new);

/// Persists whether Vynl minimizes preloading ahead to save mobile data.
class DataSaverController extends Notifier<bool> {
  @override
  bool build() {
    return ref
            .watch(localKeyValueStoreProvider)
            .getBool(StorageKeys.dataSaverEnabled) ??
        false;
  }

  Future<void> setEnabled(bool enabled) async {
    await ref
        .read(localKeyValueStoreProvider)
        .setBool(StorageKeys.dataSaverEnabled, enabled);
    if (ref.mounted) {
      state = enabled;
    }
  }
}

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
    this.streamInfoByTrackId = const <String, OnlineStreamResolution>{},
    this.likedTracksById = const <String, OnlineTrack>{},
    this.savedPlaylists = const <OnlineSavedPlaylist>[],
  });

  final OnlineRecommendations recommendations;
  final bool isLoadingRecs;
  final bool isResolvingStream;
  final int backoffRemainingSec;
  final String? backoffMessage;
  final String? errorMessage;
  final Set<String> activeDownloadIds;
  final Map<String, String> completedDownloadsById;
  final Map<String, OnlineStreamResolution> streamInfoByTrackId;
  final Map<String, OnlineTrack> likedTracksById;
  final List<OnlineSavedPlaylist> savedPlaylists;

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
    Map<String, OnlineStreamResolution>? streamInfoByTrackId,
    Map<String, OnlineTrack>? likedTracksById,
    List<OnlineSavedPlaylist>? savedPlaylists,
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
      streamInfoByTrackId: streamInfoByTrackId ?? this.streamInfoByTrackId,
      likedTracksById: likedTracksById ?? this.likedTracksById,
      savedPlaylists: savedPlaylists ?? this.savedPlaylists,
    );
  }
}

/// Coordinates lazy stream resolution, quiet twice-daily recommendations,
/// language-aware auto-play next, metadata caching, app-private offline
/// saving, and rate-limit backoff.
class OnlineController extends Notifier<OnlineState> {
  final Map<String, OnlineStreamResolution> _streamCache =
      <String, OnlineStreamResolution>{};
  final Map<String, List<OnlineTrack>> _relatedByTrackUrl =
      <String, List<OnlineTrack>>{};
  final Set<String> _recentPlayedIds = <String>{};
  final Set<String> _skippedTrackIds = <String>{};
  String? _lastPrefetchedUrl;
  bool _recsFetchInFlight = false;

  @override
  OnlineState build() {
    // Keep saved-offline index in lockstep whenever DownloadsController loads
    // or removes an item, eliminating cold-start race conditions.
    ref.listen<DownloadsState>(downloadsControllerProvider, (_, next) {
      final synced = <String, String>{};
      for (final d in next.downloads) {
        if (d.sourceId == OnlineSourceConstants.sourceId &&
            d.status == DownloadStatus.completed &&
            d.destinationPath.isNotEmpty) {
          synced[d.trackId] = d.destinationPath;
        }
      }
      if (!mapEquals(state.completedDownloadsById, synced)) {
        state = state.copyWith(completedDownloadsById: synced);
      }
    });
    unawaited(Future<void>.microtask(_hydrateFromCache));
    return const OnlineState();
  }

  bool get _canUseNetwork {
    final downloads = ref.read(downloadsControllerProvider);
    if (downloads.offlineMode) {
      return false;
    }
    if (downloads.isInitialized &&
        downloads.networkType == NetworkConnectionType.none) {
      return false;
    }
    final registry = ref.read(sourceRegistryProvider);
    final source = ref.read(onlineMusicSourceProvider);
    return registry.isSourceEnabled(source.descriptor);
  }

  Future<void> _hydrateFromCache() async {
    try {
      final cache = ref.read(onlineCacheRepositoryProvider);
      final onlineLib = ref.read(onlineLibraryRepositoryProvider);
      final downloadRepo = ref.read(downloadRepositoryProvider);
      final cachedRecs = await cache.loadRecommendations();
      final likedTracks = await onlineLib.loadLikedTracks();
      final savedPlaylists = await onlineLib.loadSavedPlaylists();
      final persistedDownloads = await downloadRepo.listAll();
      final completed = <String, String>{};
      for (final d in persistedDownloads) {
        if (d.sourceId == OnlineSourceConstants.sourceId &&
            d.status == DownloadStatus.completed &&
            d.destinationPath.isNotEmpty &&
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
        likedTracksById: likedTracks,
        savedPlaylists: savedPlaylists,
      );
      // Let Frame 1 settle and connectivity finish checking before hitting
      // the network so offline startup stays instant and never stalls.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!ref.mounted || !_canUseNetwork || status.isBackedOff) {
        return;
      }
      final downloadsNow = ref.read(downloadsControllerProvider);
      if (downloadsNow.networkType == NetworkConnectionType.none) {
        return;
      }
      if (!cachedRecs.isFresh(maxAge: const Duration(hours: 12))) {
        unawaited(loadRecommendations());
      } else if (!cachedRecs.isEmpty) {
        unawaited(_cacheRecThumbnails(cachedRecs.songs, cachedRecs.playlists));
      }
    } on Object catch (error) {
      VynlLocalLog.record('online', 'Hydrate cache failed: $error');
    }
  }

  /// Resolves a completed offline file path matching either [trackId] or [url].
  String? localFilePathForTrack({String? trackId, String? url}) {
    if (trackId != null && trackId.isNotEmpty) {
      final cleanId =
          trackId.startsWith('yt_') ? trackId.substring(3) : trackId;
      final path = state.completedDownloadsById[cleanId];
      if (path != null && File(path).existsSync()) {
        return path;
      }
    }
    return localFilePathForUrl(url);
  }

  /// Resolves a completed offline download path for an online track URL if any.
  String? localFilePathForUrl(String? watchUrl) {
    if (watchUrl == null || watchUrl.isEmpty) {
      return null;
    }
    final extracted = _extractTrackId(watchUrl);
    if (extracted != null) {
      final direct = state.completedDownloadsById[extracted];
      if (direct != null && File(direct).existsSync()) {
        return direct;
      }
    }
    for (final entry in state.completedDownloadsById.entries) {
      if (entry.key.isNotEmpty &&
          watchUrl.contains(entry.key) &&
          File(entry.value).existsSync()) {
        return entry.value;
      }
    }
    return null;
  }

  /// Direct SQLite fallback when a track is tapped right after cold start
  /// before in-memory state finishes hydrating.
  Future<String?> lookupOfflineFileFromDb({
    String? trackId,
    String? url,
  }) async {
    final mem = localFilePathForTrack(trackId: trackId, url: url);
    if (mem != null) {
      return mem;
    }
    final cleanId = trackId != null && trackId.startsWith('yt_')
        ? trackId.substring(3)
        : (trackId ?? (url != null ? _extractTrackId(url) : null));
    if (cleanId == null || cleanId.isEmpty) {
      return null;
    }
    try {
      final rows = await ref.read(downloadRepositoryProvider).listAll();
      for (final d in rows) {
        if (d.sourceId == OnlineSourceConstants.sourceId &&
            d.trackId == cleanId &&
            d.status == DownloadStatus.completed &&
            d.destinationPath.isNotEmpty &&
            File(d.destinationPath).existsSync()) {
          if (ref.mounted) {
            state = state.copyWith(
              completedDownloadsById: <String, String>{
                ...state.completedDownloadsById,
                d.trackId: d.destinationPath,
              },
            );
          }
          return d.destinationPath;
        }
      }
    } on Object {
      // Ignore best-effort fallback errors.
    }
    return null;
  }

  /// Drops a cached stream URL so the next play or offline save fetches fresh.
  void evictStreamCache(String watchUrl) {
    _streamCache.remove(watchUrl);
  }

  /// Performs a single non-retrying HTTP status probe for diagnostics.
  Future<String?> probeStreamStatus(String streamUrl) {
    return ref.read(onlineAudioBridgeProvider).probeStreamStatus(streamUrl);
  }

  /// Lazily resolves a single audio stream URL (never pre-fetching playlists).
  Future<OnlineStreamResolution?> resolveStreamUrl(
    String watchUrl, {
    bool isPrefetch = false,
    bool bypassCache = false,
  }) async {
    if (!bypassCache) {
      final cached = _streamCache[watchUrl];
      if (cached != null && !cached.isExpired) {
        return cached;
      }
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
        final trackKey = _extractTrackId(watchUrl);
        final nextStreamInfo = trackKey != null
            ? <String, OnlineStreamResolution>{
                ...state.streamInfoByTrackId,
                trackKey: resolved,
              }
            : state.streamInfoByTrackId;
        state = state.copyWith(
          isResolvingStream: false,
          backoffRemainingSec: 0,
          backoffMessage: null,
          streamInfoByTrackId: nextStreamInfo,
        );
        // Keep related tracks silently for auto-play next without shuffling
        // or mutating the visible Home/Search recommendation feed mid-session.
        if (resolved.relatedTracks.isNotEmpty) {
          _relatedByTrackUrl[watchUrl] = resolved.relatedTracks;
        }
      }
      return resolved;
    } on OnlineExtractorException catch (error) {
      VynlLocalLog.record('online', 'Stream resolve failed: ${error.message}');
      if (ref.mounted) {
        if (error.isBackoff) {
          state = state.copyWith(
            isResolvingStream: false,
            backoffRemainingSec:
                error.backoffRemainingSec > 0 ? error.backoffRemainingSec : 180,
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

  /// Records a track played or skipped in this session to keep auto-play next
  /// fresh and language-aware without touching Home recommendations.
  void recordSessionTrack(String trackId, {bool skipped = false}) {
    final cleanId = trackId.startsWith('yt_') ? trackId.substring(3) : trackId;
    if (cleanId.isEmpty) return;
    _recentPlayedIds.add(cleanId);
    if (_recentPlayedIds.length > 40) {
      _recentPlayedIds.remove(_recentPlayedIds.first);
    }
    if (skipped) {
      _skippedTrackIds.add(cleanId);
    }
  }

  /// Picks the next song silently when the queue ends (respecting language,
  /// artist affinity, and avoiding repeats/skips).
  OnlineTrack? pickAutoPlayNext(TrackSummary current) {
    if (!_canUseNetwork) {
      return null;
    }
    final cleanId =
        current.id.startsWith('yt_') ? current.id.substring(3) : current.id;
    final related = current.streamUri != null
        ? (_relatedByTrackUrl[current.streamUri!] ?? const <OnlineTrack>[])
        : const <OnlineTrack>[];
    final likedArtists = ref
        .read(libraryControllerProvider)
        .tracks
        .where((t) => t.isLiked)
        .map((t) => t.artist)
        .toSet();
    final picked = RecommendationEngine.pickAutoPlayNext(
      currentId: cleanId,
      currentTitle: current.title,
      currentArtist: current.artist,
      relatedCandidates: related,
      fallbackCandidates: state.recommendations.songs,
      recentTrackIds: _recentPlayedIds,
      likedArtists: likedArtists,
      skippedTrackIds: _skippedTrackIds,
    );
    if (picked != null) {
      recordSessionTrack(picked.id);
    }
    return picked;
  }

  /// Lazily pre-resolves the next 1 track (when Data saver is on or on mobile
  /// data) or up to 2 tracks ahead (Wi-Fi with Data saver off) with gentle
  /// spacing so pressing Next starts seamlessly without tripping rate limits.
  void preloadUpcomingTracks(
    List<TrackSummary> queue,
    int currentIndex,
  ) {
    if (!_canUseNetwork || state.isBackedOff || currentIndex < 0) {
      return;
    }
    final dataSaver = ref.read(dataSaverEnabledProvider);
    final downloads = ref.read(downloadsControllerProvider);
    final maxAhead =
        (!dataSaver && downloads.networkType == NetworkConnectionType.wifi)
            ? 2
            : 1;
    unawaited(_preloadAheadSequentially(queue, currentIndex, maxAhead));
  }

  Future<void> _preloadAheadSequentially(
    List<TrackSummary> queue,
    int currentIndex,
    int maxAhead,
  ) async {
    for (var offset = 1; offset <= maxAhead; offset++) {
      if (!ref.mounted || !_canUseNetwork || state.isBackedOff) {
        return;
      }
      final idx = currentIndex + offset;
      if (idx >= queue.length) {
        return;
      }
      final candidate = queue[idx];
      final url = candidate.streamUri;
      if (url == null ||
          url.isEmpty ||
          !OnlineSourceConstants.isOnlineTrackUrl(url) ||
          localFilePathForTrack(trackId: candidate.id, url: url) != null) {
        continue;
      }
      if (_streamCache[url] != null && !_streamCache[url]!.isExpired) {
        continue;
      }
      if (offset > 1) {
        await Future<void>.delayed(const Duration(milliseconds: 900));
        if (!ref.mounted || !_canUseNetwork || state.isBackedOff) {
          return;
        }
      }
      await resolveStreamUrl(url, isPrefetch: true);
    }
  }

  /// Lazily resolves at most ONE upcoming online track near end of playback.
  void prefetchNextIfNeeded(String? nextWatchUrl) {
    if (nextWatchUrl == null ||
        nextWatchUrl.isEmpty ||
        !OnlineSourceConstants.isOnlineTrackUrl(nextWatchUrl) ||
        nextWatchUrl == _lastPrefetchedUrl ||
        localFilePathForUrl(nextWatchUrl) != null) {
      return;
    }
    _lastPrefetchedUrl = nextWatchUrl;
    unawaited(resolveStreamUrl(nextWatchUrl, isPrefetch: true));
  }

  /// Quiet recommendation loader backed by a 12-hour cache (never reshuffles
  /// after every track tap).
  Future<void> loadRecommendations({bool forceRefresh = false}) async {
    if (_recsFetchInFlight || !_canUseNetwork) {
      return;
    }
    if (!forceRefresh &&
        state.recommendations.isFresh(maxAge: const Duration(hours: 12))) {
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

  Future<void> _cacheRecThumbnails(
    List<OnlineTrack> songs,
    List<OnlinePlaylist> playlists,
  ) async {
    final bridge = ref.read(onlineAudioBridgeProvider);
    final cache = ref.read(onlineCacheRepositoryProvider);
    final updatedSongs = <OnlineTrack>[];
    var changed = false;
    for (final s in songs) {
      final hasLocal =
          s.localThumbPath != null && File(s.localThumbPath!).existsSync();
      if (!hasLocal && s.thumbnailUrl != null) {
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
    for (final pl in playlists) {
      final hasLocal =
          pl.localThumbPath != null && File(pl.localThumbPath!).existsSync();
      if (!hasLocal && pl.thumbnailUrl != null) {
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

  /// Saves one online track into app-private storage (removed automatically
  /// when Vynl is uninstalled), honoring Offline Mode and Wi-Fi-only policy.
  Future<bool> downloadOnlineTrack(OnlineTrack track) async {
    final downloadsState = ref.read(downloadsControllerProvider);
    if (downloadsState.offlineMode) {
      state = state.copyWith(
        errorMessage: 'Turn off Offline mode to make songs available offline.',
      );
      return false;
    }
    if (downloadsState.wifiOnlyDownloads &&
        downloadsState.networkType != NetworkConnectionType.wifi &&
        downloadsState.networkType != NetworkConnectionType.other) {
      state = state.copyWith(
        errorMessage: 'Connect to Wi-Fi or turn off Wi-Fi only in Settings.',
      );
      return false;
    }
    if (state.activeDownloadIds.contains(track.id) ||
        state.completedDownloadsById.containsKey(track.id)) {
      return state.completedDownloadsById.containsKey(track.id);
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
      final internalDir =
          await ref.read(onlineAudioBridgeProvider).getInternalDownloadsDir();
      final baseDir = (internalDir != null && internalDir.isNotEmpty)
          ? internalDir
          : (downloadsState.activeLocation?.path ??
              downloadsState.selectedLocationPath);
      if (baseDir == null || baseDir.isEmpty) {
        state = state.copyWith(
          errorMessage: 'Unable to access private app storage.',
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
      if (!error.isBackoff) {
        _streamCache.remove(track.url);
      }
      VynlLocalLog.record('online', 'Offline save failed: ${error.message}');
      if (ref.mounted) {
        state = state.copyWith(
          errorMessage: error.message,
          backoffRemainingSec:
              error.isBackoff ? error.backoffRemainingSec.clamp(30, 600) : 0,
          backoffMessage: error.isBackoff ? error.message : null,
        );
      }
      return false;
    } on Object catch (error) {
      _streamCache.remove(track.url);
      VynlLocalLog.record('online', 'Offline save error: $error');
      if (ref.mounted) {
        state = state.copyWith(
          errorMessage: 'Could not save this song offline right now.',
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

  String? _extractTrackId(String url) {
    final uri = Uri.tryParse(url);
    final v = uri?.queryParameters['v'];
    if (v != null && v.isNotEmpty) return v;
    if (uri != null && uri.pathSegments.isNotEmpty) {
      return uri.pathSegments.last;
    }
    return null;
  }

  void clearErrorMessage() {
    if (state.errorMessage != null) {
      state = state.copyWith(errorMessage: null);
    }
  }

  bool isTrackLiked(String trackId) {
    final cleanId = trackId.startsWith('yt_') ? trackId.substring(3) : trackId;
    return state.likedTracksById.containsKey(cleanId);
  }

  Future<void> toggleLikeTrack(OnlineTrack track) async {
    final liked = !state.likedTracksById.containsKey(track.id);
    await ref
        .read(onlineLibraryRepositoryProvider)
        .setTrackLiked(track, liked: liked);
    if (!ref.mounted) {
      return;
    }
    final next = Map<String, OnlineTrack>.of(state.likedTracksById);
    if (liked) {
      next[track.id] = track;
    } else {
      next.remove(track.id);
    }
    state = state.copyWith(likedTracksById: next);
  }

  bool isPlaylistSaved(String idOrUrl) {
    return state.savedPlaylists.any(
      (p) => p.id == idOrUrl || (p.sourceUrl != null && p.sourceUrl == idOrUrl),
    );
  }

  Future<void> toggleSaveOnlinePlaylist(OnlinePlaylist playlist) async {
    final repo = ref.read(onlineLibraryRepositoryProvider);
    final existing = state.savedPlaylists
        .where(
          (p) =>
              p.id == 'pl_${playlist.id}' ||
              (p.sourceUrl != null && p.sourceUrl == playlist.url),
        )
        .firstOrNull;
    if (existing != null) {
      await repo.deletePlaylist(existing.id);
    } else {
      await repo.upsertPlaylist(
        id: 'pl_${playlist.id}',
        title: playlist.title,
        sourceUrl: playlist.url,
        uploader: playlist.uploader,
        thumbnailUrl: playlist.thumbnailUrl,
        tracks: playlist.tracks,
      );
    }
    await _reloadSavedPlaylists();
  }

  Future<String> createOnlinePlaylist(
    String title, {
    List<OnlineTrack> tracks = const <OnlineTrack>[],
  }) async {
    final id = 'custom_${DateTime.now().microsecondsSinceEpoch}';
    await ref.read(onlineLibraryRepositoryProvider).upsertPlaylist(
          id: id,
          title: title,
          tracks: tracks,
        );
    await _reloadSavedPlaylists();
    return id;
  }

  Future<void> addTrackToOnlinePlaylist(
    String playlistId,
    OnlineTrack track,
  ) async {
    await ref
        .read(onlineLibraryRepositoryProvider)
        .addTrackToPlaylist(playlistId, track);
    await _reloadSavedPlaylists();
  }

  Future<void> removeTrackFromOnlinePlaylist(
    String playlistId,
    String trackId,
  ) async {
    await ref
        .read(onlineLibraryRepositoryProvider)
        .removeTrackFromPlaylist(playlistId, trackId);
    await _reloadSavedPlaylists();
  }

  Future<void> updateOnlinePlaylist({
    required String playlistId,
    String? title,
    String? customArtworkPath,
    bool clearCustomArtwork = false,
  }) async {
    await ref.read(onlineLibraryRepositoryProvider).updatePlaylistDetails(
          playlistId: playlistId,
          title: title,
          customArtworkPath: customArtworkPath,
          clearCustomArtwork: clearCustomArtwork,
        );
    await _reloadSavedPlaylists();
  }

  Future<void> deleteOnlinePlaylist(String playlistId) async {
    await ref.read(onlineLibraryRepositoryProvider).deletePlaylist(playlistId);
    await _reloadSavedPlaylists();
  }

  Future<OnlineArtist?> loadArtist(String artistUrl) async {
    if (!_canUseNetwork) {
      return null;
    }
    try {
      return await ref.read(onlineAudioBridgeProvider).getArtist(artistUrl);
    } on OnlineExtractorException catch (error) {
      VynlLocalLog.record('online', 'Artist load failed: ${error.message}');
      if (ref.mounted && error.isBackoff) {
        state = state.copyWith(
          backoffRemainingSec: error.backoffRemainingSec.clamp(30, 600),
          backoffMessage: error.message,
        );
      }
      return null;
    }
  }

  /// Saves selected artist tracks into app-private offline storage and creates
  /// or updates an editable artist-named playlist in Library → Online.
  Future<int> saveArtistSelectionOffline({
    required OnlineArtist artist,
    required List<OnlineTrack> selectedTracks,
  }) async {
    if (selectedTracks.isEmpty) {
      return 0;
    }
    final playlistId = 'artist_${artist.id}';
    final savedTracks = <OnlineTrack>[];
    for (final track in selectedTracks) {
      final ok = await downloadOnlineTrack(track);
      if (ok || state.completedDownloadsById.containsKey(track.id)) {
        savedTracks.add(track);
      }
    }
    if (savedTracks.isNotEmpty) {
      await ref.read(onlineLibraryRepositoryProvider).upsertPlaylist(
            id: playlistId,
            title: artist.name,
            sourceUrl: artist.url,
            uploader: artist.name,
            thumbnailUrl: artist.thumbnailUrl ?? savedTracks.first.thumbnailUrl,
            isArtistPlaylist: true,
            tracks: savedTracks,
            mergeTracks: true,
          );
      await _reloadSavedPlaylists();
    }
    return savedTracks.length;
  }

  Future<void> _reloadSavedPlaylists() async {
    final loaded =
        await ref.read(onlineLibraryRepositoryProvider).loadSavedPlaylists();
    if (ref.mounted) {
      state = state.copyWith(savedPlaylists: loaded);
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
