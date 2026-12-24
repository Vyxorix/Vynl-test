import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:vynl/features/sources/domain/music_source.dart';

/// Outcome of querying one registered provider during unified search.
enum ProviderSearchStatus {
  ok,
  error,
  timeout,
  skippedOffline,
  skippedUnsupported,
}

/// Per-provider diagnostic summary produced by [UnifiedSearchService].
@immutable
class ProviderSearchOutcome {
  const ProviderSearchOutcome({
    required this.sourceId,
    required this.displayName,
    required this.status,
    required this.matchCount,
    this.errorMessage,
    this.elapsed = Duration.zero,
  });

  final String sourceId;
  final String displayName;
  final ProviderSearchStatus status;
  final int matchCount;
  final String? errorMessage;
  final Duration elapsed;

  bool get isFailure =>
      status == ProviderSearchStatus.error ||
      status == ProviderSearchStatus.timeout;
}

/// Track match annotated with cross-source duplicate awareness while preserving
/// each source's own [SourceEntityId].
@immutable
class SearchTrackMatch {
  const SearchTrackMatch({
    required this.track,
    required this.hasDuplicateAcrossSources,
  });

  final MusicSourceTrack track;
  final bool hasDuplicateAcrossSources;
}

/// Aggregated result returned by [UnifiedSearchService.search].
@immutable
class UnifiedSearchResult {
  const UnifiedSearchResult({
    this.tracks = const <SearchTrackMatch>[],
    this.albums = const <MusicSourceAlbum>[],
    this.artists = const <MusicSourceArtist>[],
    this.outcomes = const <ProviderSearchOutcome>[],
  });

  final List<SearchTrackMatch> tracks;
  final List<MusicSourceAlbum> albums;
  final List<MusicSourceArtist> artists;
  final List<ProviderSearchOutcome> outcomes;

  bool get isEmpty => tracks.isEmpty && albums.isEmpty && artists.isEmpty;

  int get totalMatches => tracks.length + albums.length + artists.length;

  List<ProviderSearchOutcome> get failures =>
      outcomes.where((o) => o.isFailure).toList(growable: false);
}

/// Runs concurrent, fault-isolated searches across enabled music providers.
final class UnifiedSearchService {
  const UnifiedSearchService({
    this.perProviderTimeout = const Duration(seconds: 6),
  });

  final Duration perProviderTimeout;

  Future<UnifiedSearchResult> search({
    required String query,
    required List<MusicSourceProvider> providers,
    required bool offlineMode,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty || providers.isEmpty) {
      return const UnifiedSearchResult();
    }

    final batchResults = await Future.wait<_ProviderBatchResult>(
      providers.map(
        (provider) => _queryProvider(
          provider: provider,
          query: trimmed,
          offlineMode: offlineMode,
        ),
      ),
    );

    final rawTracks = <MusicSourceTrack>[];
    final seenTrackIds = <SourceEntityId>{};
    final albums = <MusicSourceAlbum>[];
    final seenAlbumIds = <SourceEntityId>{};
    final artists = <MusicSourceArtist>[];
    final seenArtistIds = <SourceEntityId>{};
    final outcomes = <ProviderSearchOutcome>[];

    for (final batch in batchResults) {
      outcomes.add(batch.outcome);
      for (final track in batch.tracks) {
        if (seenTrackIds.add(track.entityId)) {
          rawTracks.add(track);
        }
      }
      for (final album in batch.albums) {
        if (seenAlbumIds.add(album.entityId)) {
          albums.add(album);
        }
      }
      for (final artist in batch.artists) {
        if (seenArtistIds.add(artist.entityId)) {
          artists.add(artist);
        }
      }
    }

    // Track which normalized songs appear across more than one distinct source
    // (within a 2-second duration tolerance) without removing or merging any
    // source-specific entry.
    final tracksByGroup = <String, List<MusicSourceTrack>>{};
    for (final track in rawTracks) {
      tracksByGroup
          .putIfAbsent(track.duplicateGroupKey, () => <MusicSourceTrack>[])
          .add(track);
    }

    final annotatedTracks = rawTracks.map((track) {
      final peers = tracksByGroup[track.duplicateGroupKey]!;
      final hasDuplicate = peers.any(
        (peer) =>
            peer.sourceId != track.sourceId &&
            (peer.duration.inSeconds - track.duration.inSeconds).abs() <= 2,
      );
      return SearchTrackMatch(
        track: track,
        hasDuplicateAcrossSources: hasDuplicate,
      );
    }).toList(growable: false);

    return UnifiedSearchResult(
      tracks: annotatedTracks,
      albums: albums,
      artists: artists,
      outcomes: outcomes,
    );
  }

  Future<_ProviderBatchResult> _queryProvider({
    required MusicSourceProvider provider,
    required String query,
    required bool offlineMode,
  }) async {
    final descriptor = provider.descriptor;
    if (!descriptor.capabilities.supportsSearch) {
      return _ProviderBatchResult(
        outcome: ProviderSearchOutcome(
          sourceId: descriptor.id,
          displayName: descriptor.displayName,
          status: ProviderSearchStatus.skippedUnsupported,
          matchCount: 0,
        ),
      );
    }
    if (offlineMode && descriptor.capabilities.requiresNetwork) {
      return _ProviderBatchResult(
        outcome: ProviderSearchOutcome(
          sourceId: descriptor.id,
          displayName: descriptor.displayName,
          status: ProviderSearchStatus.skippedOffline,
          matchCount: 0,
        ),
      );
    }

    final stopwatch = Stopwatch()..start();
    try {
      final trackFuture = provider.search(query);
      final albumFuture = descriptor.capabilities.supportsAlbums
          ? provider.searchAlbums(query)
          : Future<List<MusicSourceAlbum>>.value(const <MusicSourceAlbum>[]);
      final artistFuture = descriptor.capabilities.supportsArtistInfo
          ? provider.searchArtists(query)
          : Future<List<MusicSourceArtist>>.value(
              const <MusicSourceArtist>[],
            );

      final allFuture = Future.wait<Object>(<Future<Object>>[
        trackFuture,
        albumFuture,
        artistFuture,
      ]);
      // Prevent unhandled async errors if a timed-out provider fails later.
      unawaited(allFuture.then<void>((_) {}, onError: (_) {}));
      final results = await allFuture.timeout(perProviderTimeout);
      stopwatch.stop();

      final tracks = results[0] as List<MusicSourceTrack>;
      final albums = results[1] as List<MusicSourceAlbum>;
      final artists = results[2] as List<MusicSourceArtist>;
      return _ProviderBatchResult(
        tracks: tracks,
        albums: albums,
        artists: artists,
        outcome: ProviderSearchOutcome(
          sourceId: descriptor.id,
          displayName: descriptor.displayName,
          status: ProviderSearchStatus.ok,
          matchCount: tracks.length + albums.length + artists.length,
          elapsed: stopwatch.elapsed,
        ),
      );
    } on TimeoutException {
      stopwatch.stop();
      return _ProviderBatchResult(
        outcome: ProviderSearchOutcome(
          sourceId: descriptor.id,
          displayName: descriptor.displayName,
          status: ProviderSearchStatus.timeout,
          matchCount: 0,
          errorMessage: 'Search timed out.',
          elapsed: stopwatch.elapsed,
        ),
      );
    } catch (error) {
      stopwatch.stop();
      return _ProviderBatchResult(
        outcome: ProviderSearchOutcome(
          sourceId: descriptor.id,
          displayName: descriptor.displayName,
          status: ProviderSearchStatus.error,
          matchCount: 0,
          errorMessage: _compactErrorMessage(error),
          elapsed: stopwatch.elapsed,
        ),
      );
    }
  }

  static String _compactErrorMessage(Object error) {
    final raw = error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
    if (raw.trim().isEmpty) {
      return 'Could not reach source.';
    }
    return raw.length > 96 ? '${raw.substring(0, 93)}...' : raw;
  }
}

final class _ProviderBatchResult {
  const _ProviderBatchResult({
    required this.outcome,
    this.tracks = const <MusicSourceTrack>[],
    this.albums = const <MusicSourceAlbum>[],
    this.artists = const <MusicSourceArtist>[],
  });

  final ProviderSearchOutcome outcome;
  final List<MusicSourceTrack> tracks;
  final List<MusicSourceAlbum> albums;
  final List<MusicSourceArtist> artists;
}
