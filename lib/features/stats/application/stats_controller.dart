import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/playlists/application/playlists_controller.dart';
import 'package:vynl/features/stats/data/stats_repository.dart';
import 'package:vynl/features/stats/domain/stats_models.dart';

final statsRepositoryProvider = Provider<StatsRepository>((ref) {
  return StatsRepository(ref.watch(libraryDatabaseProvider));
});

final statsControllerProvider =
    NotifierProvider<StatsController, StatsState>(StatsController.new);

/// Immutable view state for the local profile, privacy mode, and statistics.
@immutable
class StatsState {
  const StatsState({
    this.profile = const LocalProfile(),
    this.privateSessionEnabled = false,
    this.selectedRange = StatsTimeRange.thisMonth,
    this.allEvents = const <ListeningEvent>[],
    this.snapshot = const StatsSnapshot(),
    this.isLoading = false,
  });

  final LocalProfile profile;
  final bool privateSessionEnabled;
  final StatsTimeRange selectedRange;
  final List<ListeningEvent> allEvents;
  final StatsSnapshot snapshot;
  final bool isLoading;

  StatsState copyWith({
    LocalProfile? profile,
    bool? privateSessionEnabled,
    StatsTimeRange? selectedRange,
    List<ListeningEvent>? allEvents,
    StatsSnapshot? snapshot,
    bool? isLoading,
  }) {
    return StatsState(
      profile: profile ?? this.profile,
      privateSessionEnabled:
          privateSessionEnabled ?? this.privateSessionEnabled,
      selectedRange: selectedRange ?? this.selectedRange,
      allEvents: allEvents ?? this.allEvents,
      snapshot: snapshot ?? this.snapshot,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

/// Manages strictly on-device listener profile, private sessions, and real
/// playback-event statistics.
class StatsController extends Notifier<StatsState> {
  @override
  StatsState build() {
    final store = ref.watch(localKeyValueStoreProvider);
    final profile = LocalProfile.decode(
      store.getString(StorageKeys.localProfile),
    );
    final privateSession =
        store.getBool(StorageKeys.privateSessionEnabled) ?? false;
    return StatsState(
      profile: profile,
      privateSessionEnabled: privateSession,
    );
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true);
    final events = await ref.read(statsRepositoryProvider).listAllEvents();
    if (!ref.mounted) {
      return;
    }
    final snapshot = StatsAggregator.compute(
      allEvents: events,
      range: state.selectedRange,
    );
    state = state.copyWith(
      allEvents: events,
      snapshot: snapshot,
      isLoading: false,
    );
  }

  void setRange(StatsTimeRange range) {
    if (state.selectedRange == range) {
      return;
    }
    final snapshot = StatsAggregator.compute(
      allEvents: state.allEvents,
      range: range,
    );
    state = state.copyWith(selectedRange: range, snapshot: snapshot);
  }

  Future<void> setPrivateSessionEnabled(bool enabled) async {
    await ref
        .read(localKeyValueStoreProvider)
        .setBool(StorageKeys.privateSessionEnabled, enabled);
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(privateSessionEnabled: enabled);
  }

  Future<void> recordEvent(ListeningEvent event) async {
    if (state.privateSessionEnabled || event.listenedMs < 1000) {
      return;
    }
    await ref.read(statsRepositoryProvider).insertEvent(event);
    if (!ref.mounted) {
      return;
    }
    final updated = <ListeningEvent>[event, ...state.allEvents];
    final snapshot = StatsAggregator.compute(
      allEvents: updated,
      range: state.selectedRange,
    );
    state = state.copyWith(allEvents: updated, snapshot: snapshot);
  }

  Future<void> updateProfile(LocalProfile nextProfile) async {
    final cleaned = nextProfile.copyWith(
      displayName: nextProfile.displayName.trim().isNotEmpty
          ? nextProfile.displayName.trim()
          : 'Local Listener',
      username: nextProfile.username.trim(),
    );
    await ref
        .read(localKeyValueStoreProvider)
        .setString(StorageKeys.localProfile, cleaned.encode());
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(profile: cleaned);
  }

  Future<bool> pickAvatar() async {
    final path =
        await ref.read(localAudioScannerProvider).pickPlaylistArtwork();
    if (path == null || path.isEmpty) {
      return false;
    }
    await updateProfile(state.profile.copyWith(avatarPath: path));
    return true;
  }

  Future<void> removeAvatar() async {
    await updateProfile(state.profile.copyWith(avatarPath: null));
  }

  Future<void> resetStatistics() async {
    await ref.read(statsRepositoryProvider).clearAllStatistics();
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      allEvents: const <ListeningEvent>[],
      snapshot: StatsAggregator.compute(
        allEvents: const <ListeningEvent>[],
        range: state.selectedRange,
      ),
    );
    await ref.read(playlistsControllerProvider.notifier).refresh();
  }
}
