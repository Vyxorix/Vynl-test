import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/online/application/online_controller.dart';
import 'package:vynl/features/sources/application/unified_search_service.dart';
import 'package:vynl/features/sources/data/local_music_source_provider.dart';
import 'package:vynl/features/sources/domain/music_source.dart';

final localMusicSourceProvider = Provider<LocalMusicSourceProvider>((ref) {
  final repository = ref.watch(localLibraryRepositoryProvider);
  return LocalMusicSourceProvider(repository);
});

final unifiedSearchServiceProvider = Provider<UnifiedSearchService>((ref) {
  return const UnifiedSearchService();
});

final sourceRegistryProvider =
    NotifierProvider<SourceRegistryController, SourceRegistryState>(
  SourceRegistryController.new,
);

/// Snapshot of registered providers, user toggles, and search scope selection.
@immutable
class SourceRegistryState {
  const SourceRegistryState({
    this.providers = const <MusicSourceProvider>[],
    this.disabledSourceIds = const <String>{},
    this.selectedSearchSourceIds = const <String>{},
    this.errorMessagesBySource = const <String, String>{},
  });

  final List<MusicSourceProvider> providers;
  final Set<String> disabledSourceIds;
  final Set<String> selectedSearchSourceIds;
  final Map<String, String> errorMessagesBySource;

  bool isSourceEnabled(MusicSourceDescriptor descriptor) {
    if (descriptor.kind == MusicSourceKind.local) {
      return descriptor.isEnabled;
    }
    return descriptor.isEnabled && !disabledSourceIds.contains(descriptor.id);
  }

  MusicSourceAvailability availabilityFor(
    MusicSourceProvider provider, {
    required bool offlineMode,
    required NetworkConnectionType networkType,
  }) {
    final descriptor = provider.descriptor;
    if (!isSourceEnabled(descriptor)) {
      return MusicSourceAvailability.disabled;
    }
    if (descriptor.capabilities.requiresNetwork &&
        (offlineMode || networkType == NetworkConnectionType.none)) {
      return MusicSourceAvailability.offline;
    }
    if (errorMessagesBySource.containsKey(descriptor.id)) {
      return MusicSourceAvailability.error;
    }
    return MusicSourceAvailability.available;
  }

  SourceRegistryState copyWith({
    List<MusicSourceProvider>? providers,
    Set<String>? disabledSourceIds,
    Set<String>? selectedSearchSourceIds,
    Map<String, String>? errorMessagesBySource,
  }) {
    return SourceRegistryState(
      providers: providers ?? this.providers,
      disabledSourceIds: disabledSourceIds ?? this.disabledSourceIds,
      selectedSearchSourceIds:
          selectedSearchSourceIds ?? this.selectedSearchSourceIds,
      errorMessagesBySource:
          errorMessagesBySource ?? this.errorMessagesBySource,
    );
  }
}

/// Manages runtime provider registration, removal, enable toggles, and search
/// scope while keeping local device music as a protected first-class source.
class SourceRegistryController extends Notifier<SourceRegistryState> {
  final List<MusicSourceProvider> _externalProviders = <MusicSourceProvider>[];

  @override
  SourceRegistryState build() {
    final store = ref.watch(localKeyValueStoreProvider);
    final local = ref.watch(localMusicSourceProvider);
    final online = ref.watch(onlineMusicSourceProvider);
    final disabled = _decodeStringSet(
      store.getString(StorageKeys.disabledSourceIds),
    );
    final selected = _decodeStringSet(
      store.getString(StorageKeys.selectedSearchSourceIds),
    );
    return SourceRegistryState(
      providers: <MusicSourceProvider>[local, online, ..._externalProviders],
      disabledSourceIds: disabled,
      selectedSearchSourceIds: selected,
    );
  }

  /// Registers or replaces a non-local provider by descriptor ID.
  /// Returns `false` if attempting to override the protected local source.
  bool registerProvider(MusicSourceProvider provider) {
    if (provider.descriptor.kind == MusicSourceKind.local ||
        provider.descriptor.id == LocalMusicSourceProvider.sourceId) {
      return false;
    }
    _externalProviders.removeWhere(
      (existing) => existing.descriptor.id == provider.descriptor.id,
    );
    _externalProviders.add(provider);
    final local = ref.read(localMusicSourceProvider);
    final online = ref.read(onlineMusicSourceProvider);
    state = state.copyWith(
      providers: <MusicSourceProvider>[local, online, ..._externalProviders],
    );
    return true;
  }

  /// Removes a registered non-local provider and cleans up persisted filters.
  /// Returns `false` if the provider is not removable or not found.
  Future<bool> unregisterProvider(String sourceId) async {
    if (sourceId == LocalMusicSourceProvider.sourceId) {
      return false;
    }
    final before = _externalProviders.length;
    _externalProviders.removeWhere((p) => p.descriptor.id == sourceId);
    if (_externalProviders.length == before) {
      return false;
    }

    final nextDisabled = Set<String>.from(state.disabledSourceIds)
      ..remove(sourceId);
    final nextSelected = Set<String>.from(state.selectedSearchSourceIds)
      ..remove(sourceId);
    final nextErrors = Map<String, String>.from(state.errorMessagesBySource)
      ..remove(sourceId);
    final local = ref.read(localMusicSourceProvider);
    final online = ref.read(onlineMusicSourceProvider);
    state = state.copyWith(
      providers: <MusicSourceProvider>[local, online, ..._externalProviders],
      disabledSourceIds: nextDisabled,
      selectedSearchSourceIds: nextSelected,
      errorMessagesBySource: nextErrors,
    );
    await _persistSets(
      disabledSourceIds: nextDisabled,
      selectedSearchSourceIds: nextSelected,
    );
    return true;
  }

  /// Enables or disables a non-local provider. Local music remains enabled.
  Future<bool> setProviderEnabled(
    String sourceId, {
    required bool enabled,
  }) async {
    if (sourceId == LocalMusicSourceProvider.sourceId) {
      return false;
    }
    final nextDisabled = Set<String>.from(state.disabledSourceIds);
    if (enabled) {
      nextDisabled.remove(sourceId);
    } else {
      nextDisabled.add(sourceId);
    }
    state = state.copyWith(disabledSourceIds: nextDisabled);
    await _persistSets(
      disabledSourceIds: nextDisabled,
      selectedSearchSourceIds: state.selectedSearchSourceIds,
    );
    return true;
  }

  /// Toggles whether a source participates in unified search. An empty
  /// selection means all enabled sources are searched.
  Future<void> toggleSearchSourceFilter(String sourceId) async {
    final next = Set<String>.from(state.selectedSearchSourceIds);
    if (next.contains(sourceId)) {
      next.remove(sourceId);
    } else {
      next.add(sourceId);
    }
    state = state.copyWith(selectedSearchSourceIds: next);
    await _persistSets(
      disabledSourceIds: state.disabledSourceIds,
      selectedSearchSourceIds: next,
    );
  }

  Future<void> clearSearchSourceFilter() async {
    if (state.selectedSearchSourceIds.isEmpty) {
      return;
    }
    state = state.copyWith(selectedSearchSourceIds: const <String>{});
    await _persistSets(
      disabledSourceIds: state.disabledSourceIds,
      selectedSearchSourceIds: const <String>{},
    );
  }

  void recordSearchOutcomes(List<ProviderSearchOutcome> outcomes) {
    final nextErrors = Map<String, String>.from(state.errorMessagesBySource);
    var changed = false;
    for (final outcome in outcomes) {
      if (outcome.isFailure) {
        final msg = outcome.errorMessage ?? 'Source unavailable.';
        if (nextErrors[outcome.sourceId] != msg) {
          nextErrors[outcome.sourceId] = msg;
          changed = true;
        }
      } else if (outcome.status == ProviderSearchStatus.ok &&
          nextErrors.remove(outcome.sourceId) != null) {
        changed = true;
      }
    }
    if (changed) {
      state = state.copyWith(errorMessagesBySource: nextErrors);
    }
  }

  Future<void> _persistSets({
    required Set<String> disabledSourceIds,
    required Set<String> selectedSearchSourceIds,
  }) async {
    final store = ref.read(localKeyValueStoreProvider);
    await store.setString(
      StorageKeys.disabledSourceIds,
      jsonEncode(disabledSourceIds.toList(growable: false)),
    );
    await store.setString(
      StorageKeys.selectedSearchSourceIds,
      jsonEncode(selectedSearchSourceIds.toList(growable: false)),
    );
  }

  static Set<String> _decodeStringSet(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const <String>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List<Object?>) {
        return decoded.whereType<String>().toSet();
      }
    } on FormatException {
      // Ignore malformed stored payloads safely.
    }
    return const <String>{};
  }
}

/// Enabled sources honoring both user toggles and Offline mode.
final enabledMusicSourcesProvider = Provider<List<MusicSourceProvider>>((ref) {
  final registry = ref.watch(sourceRegistryProvider);
  final offlineMode = ref.watch(
    downloadsControllerProvider.select((s) => s.offlineMode),
  );
  return registry.providers
      .where(
        (provider) =>
            registry.isSourceEnabled(provider.descriptor) &&
            (!offlineMode || !provider.descriptor.capabilities.requiresNetwork),
      )
      .toList(growable: false);
});

/// Sources targeted by unified search after applying optional user filter.
final activeSearchSourcesProvider = Provider<List<MusicSourceProvider>>((ref) {
  final enabled = ref.watch(enabledMusicSourcesProvider);
  final selectedIds = ref.watch(
    sourceRegistryProvider.select((s) => s.selectedSearchSourceIds),
  );
  if (selectedIds.isEmpty) {
    return enabled;
  }
  final filtered = enabled
      .where((provider) => selectedIds.contains(provider.descriptor.id))
      .toList(growable: false);
  return filtered.isEmpty ? enabled : filtered;
});
