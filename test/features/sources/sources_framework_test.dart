import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/core/theme/vynl_theme.dart';
import 'package:vynl/features/downloads/application/downloads_controller.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/sources/application/sources_providers.dart';
import 'package:vynl/features/sources/application/unified_search_service.dart';
import 'package:vynl/features/sources/data/local_music_source_provider.dart';
import 'package:vynl/features/sources/domain/music_source.dart';
import 'package:vynl/features/sources/presentation/sources_screen.dart';

final class _FakeSourceProvider implements MusicSourceProvider {
  _FakeSourceProvider({
    required this.descriptor,
    this.tracks = const <MusicSourceTrack>[],
    this.albums = const <MusicSourceAlbum>[],
    this.artists = const <MusicSourceArtist>[],
    this.errorToThrow,
    this.delay = Duration.zero,
  });

  @override
  final MusicSourceDescriptor descriptor;
  final List<MusicSourceTrack> tracks;
  final List<MusicSourceAlbum> albums;
  final List<MusicSourceArtist> artists;
  final Object? errorToThrow;
  final Duration delay;

  @override
  Future<List<MusicSourceTrack>> loadTracks() async => tracks;

  @override
  Future<List<MusicSourceTrack>> search(String query) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    final q = query.toLowerCase();
    return tracks
        .where((t) => t.title.toLowerCase().contains(q))
        .toList(growable: false);
  }

  @override
  Future<List<MusicSourceAlbum>> searchAlbums(String query) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    final q = query.toLowerCase();
    return albums
        .where((a) => a.title.toLowerCase().contains(q))
        .toList(growable: false);
  }

  @override
  Future<List<MusicSourceArtist>> searchArtists(String query) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    final q = query.toLowerCase();
    return artists
        .where((a) => a.name.toLowerCase().contains(q))
        .toList(growable: false);
  }
}

final class _NoopScanner implements LocalAudioScanner {
  @override
  Future<MediaPermissionStatus> checkPermission() async {
    return MediaPermissionStatus.granted;
  }

  @override
  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<RawAudioInventoryItem> items,
  ) async =>
      const <ExtractedAudioMetadata>[];

  @override
  Future<bool> openAppSettings() async => false;

  @override
  Future<String?> pickPlaylistArtwork() async => null;

  @override
  Future<void> requestNotificationPermission() async {}

  @override
  Future<MediaPermissionStatus> requestPermission() async {
    return MediaPermissionStatus.granted;
  }

  @override
  Future<List<RawAudioInventoryItem>> scanInventory({
    int minDurationMs = 5000,
  }) async =>
      const <RawAudioInventoryItem>[];
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('SourceEntityId encodes special characters without collisions', () {
    const first = SourceEntityId(sourceId: 'src:a', itemId: 'track/1::b');
    const second = SourceEntityId(sourceId: 'src', itemId: 'a::track/1::b');
    expect(first.key, isNot(second.key));
    expect(SourceEntityId.tryParse(first.key), first);
    expect(SourceEntityId.tryParse(second.key), second);

    const unicode = SourceEntityId(sourceId: 'cloud_α', itemId: '曲:01');
    expect(SourceEntityId.tryParse(unicode.key), unicode);
    expect(SourceEntityId.tryParse('invalid-without-sep'), isNull);
  });

  test('declares all 8 capabilities cleanly on LocalMusicSourceProvider',
      () async {
    final db = await LibraryDatabase.openInMemory();
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [
        libraryDatabaseProvider.overrideWithValue(db),
        localAudioScannerProvider.overrideWithValue(_NoopScanner()),
      ],
    );
    addTearDown(container.dispose);

    final local = container.read(localMusicSourceProvider);
    final caps = local.descriptor.capabilities;
    expect(caps.supportsSearch, isTrue);
    expect(caps.supportsStreaming, isFalse);
    expect(caps.supportsMetadata, isTrue);
    expect(caps.supportsArtwork, isTrue);
    expect(caps.supportsDownloads, isFalse);
    expect(caps.supportsPlaylists, isTrue);
    expect(caps.supportsAlbums, isTrue);
    expect(caps.supportsArtistInfo, isTrue);
    expect(caps.activeLabels, containsAll(<String>['Search', 'Albums']));
  });

  test(
      'supports provider registration, removal, protected local source, '
      'enable toggles, and search filtering', () async {
    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db = await LibraryDatabase.openInMemory();
    addTearDown(db.close);

    final container = ProviderContainer(
      overrides: [
        localKeyValueStoreProvider.overrideWithValue(store),
        libraryDatabaseProvider.overrideWithValue(db),
        localAudioScannerProvider.overrideWithValue(_NoopScanner()),
      ],
    );
    addTearDown(container.dispose);

    final registry = container.read(sourceRegistryProvider.notifier);

    // Local source cannot be overridden or removed or disabled.
    expect(
      registry.registerProvider(
        _FakeSourceProvider(
          descriptor: const MusicSourceDescriptor(
            id: LocalMusicSourceProvider.sourceId,
            displayName: 'Impostor',
            kind: MusicSourceKind.userExternal,
            isEnabled: true,
          ),
        ),
      ),
      isFalse,
    );
    expect(
      await registry.unregisterProvider(LocalMusicSourceProvider.sourceId),
      isFalse,
    );
    expect(
      await registry.setProviderEnabled(
        LocalMusicSourceProvider.sourceId,
        enabled: false,
      ),
      isFalse,
    );

    final external = _FakeSourceProvider(
      descriptor: const MusicSourceDescriptor(
        id: 'ext_archive',
        displayName: 'Archive Server',
        kind: MusicSourceKind.userExternal,
        isEnabled: true,
        capabilities: MusicSourceCapabilities(
          supportsStreaming: true,
          supportsAlbums: true,
          supportsArtistInfo: true,
          requiresNetwork: true,
        ),
      ),
    );
    expect(registry.registerProvider(external), isTrue);
    expect(container.read(sourceRegistryProvider).providers.length, 3);

    // Offline mode hides requiresNetwork providers cleanly.
    await container
        .read(downloadsControllerProvider.notifier)
        .setOfflineMode(true);
    expect(container.read(enabledMusicSourcesProvider).length, 1);
    await container
        .read(downloadsControllerProvider.notifier)
        .setOfflineMode(false);
    expect(container.read(enabledMusicSourcesProvider).length, 3);

    // Search source filter isolates selected provider.
    await registry.toggleSearchSourceFilter('ext_archive');
    expect(
      container
          .read(activeSearchSourcesProvider)
          .map((p) => p.descriptor.id)
          .toList(),
      <String>['ext_archive'],
    );

    // Disabling external provider removes it from enabled and search sets.
    expect(
      await registry.setProviderEnabled('ext_archive', enabled: false),
      isTrue,
    );
    expect(container.read(enabledMusicSourcesProvider).length, 2);

    // Unregistering cleans up provider and persisted filters.
    expect(await registry.unregisterProvider('ext_archive'), isTrue);
    expect(container.read(sourceRegistryProvider).providers.length, 2);
    expect(
      container.read(sourceRegistryProvider).disabledSourceIds,
      isEmpty,
    );
    expect(
      container.read(sourceRegistryProvider).selectedSearchSourceIds,
      isEmpty,
    );
  });

  test(
      'unified search aggregates tracks/albums/artists, flags cross-source '
      'duplicates, and isolates provider errors and timeouts', () async {
    const sharedTitle = 'Midnight Press';
    final sourceA = _FakeSourceProvider(
      descriptor: const MusicSourceDescriptor(
        id: 'src_a',
        displayName: 'Source A',
        kind: MusicSourceKind.local,
        isEnabled: true,
        capabilities: MusicSourceCapabilities(
          supportsAlbums: true,
          supportsArtistInfo: true,
        ),
      ),
      tracks: const <MusicSourceTrack>[
        MusicSourceTrack(
          sourceId: 'src_a',
          trackId: 't:1',
          title: sharedTitle,
          artist: 'Analog Trio',
          album: 'First Cut',
          duration: Duration(minutes: 3, seconds: 20),
          sourceLabel: 'Source A',
        ),
      ],
      albums: const <MusicSourceAlbum>[
        MusicSourceAlbum(
          sourceId: 'src_a',
          albumId: 'alb_1',
          title: 'Midnight Sessions',
          artist: 'Analog Trio',
          sourceLabel: 'Source A',
          trackCount: 8,
        ),
      ],
      artists: const <MusicSourceArtist>[
        MusicSourceArtist(
          sourceId: 'src_a',
          artistId: 'art_1',
          name: 'Midnight Collective',
          sourceLabel: 'Source A',
          trackCount: 4,
        ),
      ],
    );

    final sourceB = _FakeSourceProvider(
      descriptor: const MusicSourceDescriptor(
        id: 'src_b',
        displayName: 'Source B',
        kind: MusicSourceKind.userExternal,
        isEnabled: true,
        capabilities: MusicSourceCapabilities(
          supportsStreaming: true,
          requiresNetwork: true,
        ),
      ),
      tracks: const <MusicSourceTrack>[
        MusicSourceTrack(
          sourceId: 'src_b',
          trackId: 't:1',
          title: sharedTitle,
          artist: 'Analog Trio',
          album: 'First Cut',
          duration: Duration(minutes: 3, seconds: 21),
          sourceLabel: 'Source B',
        ),
      ],
    );

    final failingSource = _FakeSourceProvider(
      descriptor: const MusicSourceDescriptor(
        id: 'src_fail',
        displayName: 'Failing Source',
        kind: MusicSourceKind.userExternal,
        isEnabled: true,
      ),
      errorToThrow: Exception('Server unavailable'),
    );

    final slowSource = _FakeSourceProvider(
      descriptor: const MusicSourceDescriptor(
        id: 'src_slow',
        displayName: 'Slow Source',
        kind: MusicSourceKind.userExternal,
        isEnabled: true,
      ),
      delay: const Duration(milliseconds: 250),
    );

    const service = UnifiedSearchService(
      perProviderTimeout: Duration(milliseconds: 60),
    );
    final result = await service.search(
      query: 'Midnight',
      providers: <MusicSourceProvider>[
        sourceA,
        sourceB,
        failingSource,
        slowSource,
      ],
      offlineMode: false,
    );

    // Both source entries preserved with distinct entity IDs and duplicate flag.
    expect(result.tracks.length, 2);
    expect(
      result.tracks[0].track.entityId,
      isNot(result.tracks[1].track.entityId),
    );
    expect(result.tracks.every((m) => m.hasDuplicateAcrossSources), isTrue);
    expect(result.albums.single.title, 'Midnight Sessions');
    expect(result.artists.single.name, 'Midnight Collective');

    // Error & timeout isolated cleanly without losing healthy results.
    final failures = result.failures;
    expect(failures.length, 2);
    expect(
      failures.any(
        (f) =>
            f.sourceId == 'src_fail' &&
            f.status == ProviderSearchStatus.error &&
            f.errorMessage == 'Server unavailable',
      ),
      isTrue,
    );
    expect(
      failures.any(
        (f) =>
            f.sourceId == 'src_slow' &&
            f.status == ProviderSearchStatus.timeout,
      ),
      isTrue,
    );

    // Offline mode skips requiresNetwork source cleanly.
    final offlineResult = await service.search(
      query: 'Midnight',
      providers: <MusicSourceProvider>[sourceA, sourceB],
      offlineMode: true,
    );
    expect(offlineResult.tracks.length, 1);
    expect(
      offlineResult.tracks.single.hasDuplicateAcrossSources,
      isFalse,
    );
    expect(
      offlineResult.outcomes.firstWhere((o) => o.sourceId == 'src_b').status,
      ProviderSearchStatus.skippedOffline,
    );
  });

  testWidgets('SourcesScreen shows availability, capabilities, and toggles',
      (tester) async {
    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db = await LibraryDatabase.openInMemory();
    addTearDown(db.close);

    final container = ProviderContainer(
      overrides: [
        localKeyValueStoreProvider.overrideWithValue(store),
        libraryDatabaseProvider.overrideWithValue(db),
        localAudioScannerProvider.overrideWithValue(_NoopScanner()),
      ],
    );
    addTearDown(container.dispose);

    container.read(sourceRegistryProvider.notifier).registerProvider(
          _FakeSourceProvider(
            descriptor: const MusicSourceDescriptor(
              id: 'ext_demo',
              displayName: 'Personal Server',
              description: 'Self-hosted audio server',
              kind: MusicSourceKind.userExternal,
              isEnabled: true,
              capabilities: MusicSourceCapabilities(
                supportsStreaming: true,
                requiresNetwork: true,
              ),
            ),
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: VynlTheme.dark(),
          home: const SourcesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Music sources'), findsOneWidget);
    expect(find.text('Local library'), findsOneWidget);
    expect(find.text('YouTube Music'), findsOneWidget);
    expect(find.text('Personal Server'), findsOneWidget);
    expect(find.text('Streaming'), findsWidgets);

    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(find.text('Disabled'), findsOneWidget);
  });
}
