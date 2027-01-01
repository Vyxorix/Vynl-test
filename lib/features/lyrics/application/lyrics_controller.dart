import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/lyrics/data/android_lrc_file_picker.dart';
import 'package:vynl/features/lyrics/data/local_lyrics_reader.dart';
import 'package:vynl/features/lyrics/data/lrclib_client.dart';
import 'package:vynl/features/lyrics/data/lyrics_repository.dart';
import 'package:vynl/features/lyrics/domain/lyrics_models.dart';
import 'package:vynl/features/online/domain/online_models.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

final lyricsRepositoryProvider = Provider<LyricsRepository>((ref) {
  return LyricsRepository(ref.watch(libraryDatabaseProvider));
});

final lyricsLookupServiceProvider = Provider<LyricsLookupService>((ref) {
  return LrclibClient();
});

final lrcFilePickerProvider = Provider<LrcFilePicker>((ref) {
  return const AndroidLrcFilePicker();
});

final lyricsControllerProvider =
    NotifierProvider<LyricsController, LyricsState>(LyricsController.new);

/// Immutable view state for opt-in online lyrics lookup, cache, and editing.
@immutable
class LyricsState {
  const LyricsState({
    this.onlineLyricsEnabled = false,
    this.isLoading = false,
    this.showTranslation = false,
    this.activeTrackKey,
    this.document,
    this.candidates = const <LyricsLookupCandidate>[],
    this.statusMessage,
  });

  final bool onlineLyricsEnabled;
  final bool isLoading;
  final bool showTranslation;
  final String? activeTrackKey;
  final LyricsDocument? document;
  final List<LyricsLookupCandidate> candidates;
  final String? statusMessage;

  static const Object _unset = Object();

  LyricsState copyWith({
    bool? onlineLyricsEnabled,
    bool? isLoading,
    bool? showTranslation,
    Object? activeTrackKey = _unset,
    Object? document = _unset,
    List<LyricsLookupCandidate>? candidates,
    Object? statusMessage = _unset,
  }) {
    return LyricsState(
      onlineLyricsEnabled: onlineLyricsEnabled ?? this.onlineLyricsEnabled,
      isLoading: isLoading ?? this.isLoading,
      showTranslation: showTranslation ?? this.showTranslation,
      activeTrackKey: identical(activeTrackKey, _unset)
          ? this.activeTrackKey
          : activeTrackKey as String?,
      document: identical(document, _unset)
          ? this.document
          : document as LyricsDocument?,
      candidates: candidates ?? this.candidates,
      statusMessage: identical(statusMessage, _unset)
          ? this.statusMessage
          : statusMessage as String?,
    );
  }
}

/// Manages local cached lyrics, manual LRC import/edit, per-track timing
/// offsets, optional genuine translations, and strict opt-in LRCLIB lookups.
class LyricsController extends Notifier<LyricsState> {
  static const int minOffsetMs = -30000;
  static const int maxOffsetMs = 30000;

  @override
  LyricsState build() {
    final store = ref.watch(localKeyValueStoreProvider);
    final enabled = store.getBool(StorageKeys.onlineLyricsEnabled) ?? false;
    return LyricsState(onlineLyricsEnabled: enabled);
  }

  Future<void> setOnlineLyricsEnabled(bool enabled) async {
    await ref
        .read(localKeyValueStoreProvider)
        .setBool(StorageKeys.onlineLyricsEnabled, enabled);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(onlineLyricsEnabled: enabled, statusMessage: null);
  }

  void setShowTranslation(bool show) {
    state = state.copyWith(showTranslation: show);
  }

  /// Quietly fetches and SQLite-caches lyrics in the background right when a
  /// song starts playing so lyrics open instantaneously later.
  Future<void> prefetchForTrack(TrackSummary track) async {
    final isOnlineTrack =
        OnlineSourceConstants.isOnlineTrackUrl(track.streamUri);
    if (!isOnlineTrack && !state.onlineLyricsEnabled) {
      return;
    }
    final downloads = ref.read(downloadsControllerProvider);
    if (downloads.offlineMode ||
        downloads.networkType == NetworkConnectionType.none) {
      return;
    }
    final repo = ref.read(lyricsRepositoryProvider);
    final cached = await repo.getByTrackKey(track.id);
    if (cached != null && !cached.isEmpty) {
      return;
    }
    try {
      final service = ref.read(lyricsLookupServiceProvider);
      var result = await service.lookupExact(
        title: track.title,
        artist: track.artist,
        album: track.album,
        duration: track.duration,
      );
      if (result.status == LyricsLookupStatus.notFound) {
        result = await service.search('${track.artist} ${track.title}'.trim());
      }
      if (!ref.mounted ||
          result.status != LyricsLookupStatus.found ||
          result.candidates.isEmpty) {
        return;
      }
      final best = result.candidates.first;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final doc = LyricsDocument(
        trackSourceKey: track.id,
        sourceName: best.sourceName,
        sourceId: best.sourceId,
        syncedLrc: best.syncedLrc,
        plainLyrics: best.plainLyrics,
        isInstrumental: best.isInstrumental,
        isUserEdited: false,
        offsetMs: LrcParser.extractOffsetMs(best.syncedLrc ?? '') ?? 0,
        fetchedAtMs: nowMs,
        updatedAtMs: nowMs,
      );
      await repo.upsert(doc);
      if (ref.mounted && state.activeTrackKey == track.id) {
        state = state.copyWith(
          document: doc,
          candidates: result.candidates,
          statusMessage: null,
        );
      }
    } on Object {
      // Background prefetch must never disrupt audio playback.
    }
  }

  /// Loads locally cached, sidecar `.lrc`, or embedded lyrics. For online
  /// tracks (while Offline Mode is off), automatically fetches and caches
  /// lyrics directly without asking for a local file.
  Future<void> loadCachedForTrack(
    String trackSourceKey, {
    String? filePath,
    TrackSummary? track,
  }) async {
    state = state.copyWith(
      activeTrackKey: trackSourceKey,
      isLoading: true,
      showTranslation: false,
      candidates: const <LyricsLookupCandidate>[],
      statusMessage: null,
    );
    var doc =
        await ref.read(lyricsRepositoryProvider).getByTrackKey(trackSourceKey);
    if (doc == null || doc.isEmpty) {
      doc = await readLocalLyricsForTrack(
        trackSourceKey: trackSourceKey,
        filePath: filePath,
      );
    }
    if (!ref.mounted || state.activeTrackKey != trackSourceKey) {
      return;
    }
    state = state.copyWith(
      isLoading: false,
      document: doc,
    );
    if ((doc == null || doc.isEmpty) &&
        track != null &&
        OnlineSourceConstants.isOnlineTrackUrl(track.streamUri)) {
      final downloads = ref.read(downloadsControllerProvider);
      if (!downloads.offlineMode &&
          downloads.networkType != NetworkConnectionType.none) {
        await fetchOnlineForTrack(track, allowForOnlineTrack: true);
      }
    }
  }

  /// Searches lyrics for [track] when explicitly enabled in Settings, or
  /// automatically for online streaming tracks while Offline Mode is off.
  ///
  /// Never overwrites user-edited lyrics without explicit selection via
  /// [applyCandidate].
  Future<LyricsLookupResult> fetchOnlineForTrack(
    TrackSummary track, {
    bool forceRefresh = false,
    bool allowForOnlineTrack = false,
  }) async {
    final isOnlineTrack =
        OnlineSourceConstants.isOnlineTrackUrl(track.streamUri);
    final repo = ref.read(lyricsRepositoryProvider);
    final cached = await repo.getByTrackKey(track.id);
    if (!forceRefresh && cached != null && !cached.isEmpty) {
      if (ref.mounted) {
        state = state.copyWith(
          activeTrackKey: track.id,
          document: cached,
          statusMessage: null,
        );
      }
      return const LyricsLookupResult(status: LyricsLookupStatus.found);
    }

    if (!state.onlineLyricsEnabled && !allowForOnlineTrack && !isOnlineTrack) {
      if (ref.mounted) {
        state = state.copyWith(
          statusMessage: 'Turn on Online lyrics in Settings to look up lyrics.',
        );
      }
      return const LyricsLookupResult(status: LyricsLookupStatus.disabled);
    }

    final downloads = ref.read(downloadsControllerProvider);
    if (downloads.offlineMode ||
        downloads.networkType == NetworkConnectionType.none) {
      if (ref.mounted) {
        state = state.copyWith(
          statusMessage: 'Offline — showing saved lyrics only.',
        );
      }
      return const LyricsLookupResult(status: LyricsLookupStatus.offline);
    }

    state = state.copyWith(
      activeTrackKey: track.id,
      isLoading: true,
      statusMessage: null,
    );
    final service = ref.read(lyricsLookupServiceProvider);
    var result = await service.lookupExact(
      title: track.title,
      artist: track.artist,
      album: track.album,
      duration: track.duration,
    );
    if (result.status == LyricsLookupStatus.notFound) {
      result = await service.search('${track.artist} ${track.title}'.trim());
    }

    if (!ref.mounted || state.activeTrackKey != track.id) {
      return result;
    }

    if (result.status == LyricsLookupStatus.found &&
        result.candidates.isNotEmpty) {
      final best = result.candidates.first;
      if (cached == null || !cached.isUserEdited) {
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final doc = LyricsDocument(
          trackSourceKey: track.id,
          sourceName: best.sourceName,
          sourceId: best.sourceId,
          syncedLrc: best.syncedLrc,
          plainLyrics: best.plainLyrics,
          isInstrumental: best.isInstrumental,
          isUserEdited: false,
          offsetMs: cached?.offsetMs ??
              LrcParser.extractOffsetMs(
                best.syncedLrc ?? '',
              ) ??
              0,
          fetchedAtMs: nowMs,
          updatedAtMs: nowMs,
        );
        await repo.upsert(doc);
        if (!ref.mounted) {
          return result;
        }
        state = state.copyWith(
          isLoading: false,
          document: doc,
          candidates: result.candidates,
          statusMessage: null,
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          candidates: result.candidates,
          statusMessage:
              'Your edited lyrics are kept. Pick a result to replace them.',
        );
      }
      return result;
    }

    state = state.copyWith(
      isLoading: false,
      statusMessage: switch (result.status) {
        LyricsLookupStatus.notFound => 'No lyrics found for this song.',
        LyricsLookupStatus.rateLimited =>
          result.errorMessage ?? 'Rate limit reached. Try again later.',
        LyricsLookupStatus.offline => 'No network connection.',
        _ => result.errorMessage ?? 'Could not fetch lyrics.',
      },
    );
    return result;
  }

  /// Queries LRCLIB manually for lyrics or metadata enrichment candidates.
  Future<LyricsLookupResult> searchCandidates(String query) async {
    if (!state.onlineLyricsEnabled) {
      return const LyricsLookupResult(
        status: LyricsLookupStatus.disabled,
        errorMessage: 'Turn on Online lyrics in Settings to look up lyrics.',
      );
    }
    final downloads = ref.read(downloadsControllerProvider);
    if (downloads.offlineMode ||
        downloads.networkType == NetworkConnectionType.none) {
      return const LyricsLookupResult(
        status: LyricsLookupStatus.offline,
        errorMessage: 'No network connection.',
      );
    }
    state = state.copyWith(isLoading: true, statusMessage: null);
    final result = await ref.read(lyricsLookupServiceProvider).search(query);
    if (!ref.mounted) {
      return result;
    }
    state = state.copyWith(
      isLoading: false,
      candidates: result.candidates,
      statusMessage: result.status == LyricsLookupStatus.found
          ? null
          : result.errorMessage ?? 'No matching lyrics found.',
    );
    return result;
  }

  /// Applies a user-selected LRCLIB candidate cleanly.
  Future<void> applyCandidate(
    String trackSourceKey,
    LyricsLookupCandidate candidate,
  ) async {
    final repo = ref.read(lyricsRepositoryProvider);
    final existing = await repo.getByTrackKey(trackSourceKey);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final doc = LyricsDocument(
      trackSourceKey: trackSourceKey,
      sourceName: candidate.sourceName,
      sourceId: candidate.sourceId,
      syncedLrc: candidate.syncedLrc,
      plainLyrics: candidate.plainLyrics,
      isInstrumental: candidate.isInstrumental,
      isUserEdited: false,
      offsetMs: existing?.offsetMs ??
          LrcParser.extractOffsetMs(candidate.syncedLrc ?? '') ??
          0,
      fetchedAtMs: nowMs,
      updatedAtMs: nowMs,
    );
    await repo.upsert(doc);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      activeTrackKey: trackSourceKey,
      document: doc,
      showTranslation: false,
      statusMessage: null,
    );
  }

  /// Saves manual or imported lyrics and marks them `isUserEdited = true`.
  Future<void> saveManualLyrics({
    required String trackSourceKey,
    required String rawText,
    String? translationLrc,
    String? translationLabel,
    String sourceName = 'Edited manually',
  }) async {
    final trimmed = rawText.trim();
    final isSynced = LrcParser.containsTimestamps(trimmed);
    final repo = ref.read(lyricsRepositoryProvider);
    final existing = await repo.getByTrackKey(trackSourceKey);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final extractedOffset =
        isSynced ? LrcParser.extractOffsetMs(trimmed) : null;

    final doc = LyricsDocument(
      trackSourceKey: trackSourceKey,
      sourceName: sourceName,
      syncedLrc: isSynced ? trimmed : null,
      plainLyrics: isSynced ? LrcParser.stripTimestamps(trimmed) : trimmed,
      translationLrc: translationLrc ?? existing?.translationLrc,
      translationLabel: translationLabel ?? existing?.translationLabel,
      isInstrumental: false,
      isUserEdited: true,
      offsetMs: extractedOffset ?? existing?.offsetMs ?? 0,
      fetchedAtMs: existing?.fetchedAtMs ?? nowMs,
      updatedAtMs: nowMs,
    );
    await repo.upsert(doc);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      activeTrackKey: trackSourceKey,
      document: doc,
      statusMessage: null,
    );
  }

  Future<bool> importLrcFile(String trackSourceKey) async {
    final picked = await ref.read(lrcFilePickerProvider).pickLrcFile();
    if (picked == null) {
      return false;
    }
    await saveManualLyrics(
      trackSourceKey: trackSourceKey,
      rawText: picked.content,
      sourceName: 'Imported (${picked.name})',
    );
    return true;
  }

  Future<bool> importTranslationFile(String trackSourceKey) async {
    final current = state.document;
    if (current == null || current.trackSourceKey != trackSourceKey) {
      return false;
    }
    final picked = await ref.read(lrcFilePickerProvider).pickLrcFile();
    if (picked == null) {
      return false;
    }
    final updated = current.copyWith(
      translationLrc: picked.content.trim(),
      translationLabel: picked.name,
      isUserEdited: true,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await ref.read(lyricsRepositoryProvider).upsert(updated);
    if (!ref.mounted) {
      return true;
    }
    state = state.copyWith(
      document: updated,
      showTranslation: true,
      statusMessage: null,
    );
    return true;
  }

  Future<void> adjustOffset(String trackSourceKey, int deltaMs) async {
    final current = state.document;
    if (current == null || current.trackSourceKey != trackSourceKey) {
      return;
    }
    await setOffset(trackSourceKey, current.offsetMs + deltaMs);
  }

  Future<void> setOffset(String trackSourceKey, int offsetMs) async {
    final current = state.document;
    if (current == null || current.trackSourceKey != trackSourceKey) {
      return;
    }
    final clamped = offsetMs.clamp(minOffsetMs, maxOffsetMs);
    await ref.read(lyricsRepositoryProvider).updateOffset(
          trackSourceKey,
          clamped,
        );
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      document: current.copyWith(
        offsetMs: clamped,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> clearLyrics(String trackSourceKey) async {
    await ref.read(lyricsRepositoryProvider).deleteByTrackKey(trackSourceKey);
    if (!ref.mounted) {
      return;
    }
    if (state.activeTrackKey == trackSourceKey) {
      state = state.copyWith(
        document: null,
        showTranslation: false,
        statusMessage: null,
      );
    }
  }
}
