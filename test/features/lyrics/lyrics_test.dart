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
import 'package:vynl/features/downloads/domain/download_models.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/application/library_sync_service.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/data/local_library_repository.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/lyrics/application/lyrics_controller.dart';
import 'package:vynl/features/lyrics/domain/lyrics_models.dart';
import 'package:vynl/features/lyrics/presentation/lyrics_screen.dart';
import 'package:vynl/features/lyrics/presentation/metadata_editor_sheet.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/domain/playback_models.dart';

import '../../helpers/fake_audio_engine.dart';

const TrackSummary _sampleTrack = TrackSummary(
  id: 'track-lrc-1',
  title: 'Warm Paper',
  artist: 'Analog Trio',
  album: 'Side One',
  duration: Duration(minutes: 3, seconds: 10),
  contentUri: 'content://media/external/audio/media/10',
  filePath: '/music/warm_paper.flac',
);

final class _FakeLyricsService implements LyricsLookupService {
  _FakeLyricsService({
    this.result = const LyricsLookupResult(
      status: LyricsLookupStatus.notFound,
    ),
  });

  LyricsLookupResult result;
  int lookupCalls = 0;

  @override
  Future<LyricsLookupResult> lookupExact({
    required String title,
    required String artist,
    required String album,
    required Duration duration,
  }) async {
    lookupCalls++;
    return result;
  }

  @override
  Future<LyricsLookupResult> search(String query) async {
    lookupCalls++;
    return result;
  }
}

final class _FakeLrcPicker implements LrcFilePicker {
  _FakeLrcPicker({this.nextFile});

  PickedLrcFile? nextFile;

  @override
  Future<PickedLrcFile?> pickLrcFile() async => nextFile;
}

final class _FakeStorageBridge implements DeviceStorageBridge {
  NetworkConnectionType networkType = NetworkConnectionType.wifi;

  @override
  Future<int> clearArtworkCache() async => 0;

  @override
  Future<int> clearPartialDownloads() async => 0;

  @override
  Future<String?> computeFileSha256(String filePath) async => null;

  @override
  Future<bool> deleteManagedFile({
    required String filePath,
    required List<String> allowedRoots,
  }) async =>
      false;

  @override
  Future<NetworkConnectionType> getNetworkStatus() async => networkType;

  @override
  Future<StorageUsageSnapshot> getStorageInfo({String? downloadDir}) async =>
      const StorageUsageSnapshot();
}

final class _StubScanner implements LocalAudioScanner {
  List<RawAudioInventoryItem> inventory = const <RawAudioInventoryItem>[];
  List<ExtractedAudioMetadata> extracted = const <ExtractedAudioMetadata>[];

  @override
  Future<MediaPermissionStatus> checkPermission() async {
    return MediaPermissionStatus.granted;
  }

  @override
  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<RawAudioInventoryItem> items,
  ) async =>
      extracted;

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
      inventory;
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

  test('LrcParser parses timestamps, offsets, multi-tags, and translations',
      () {
    const raw = '''
[ar:Analog Trio]
[ti:Warm Paper]
[offset:+250]
[00:05.00]First line
[00:05.00]Linea uno
[00:10.50][00:25.250]Chorus line
[00:15]Simple tag
''';
    expect(LrcParser.containsTimestamps(raw), isTrue);
    expect(LrcParser.extractOffsetMs(raw), 250);

    final lines = LrcParser.parseSynced(raw);
    expect(lines.length, 4);
    expect(lines[0].text, 'First line');
    expect(lines[0].translation, 'Linea uno');
    expect(lines[1].timestamp, const Duration(seconds: 10, milliseconds: 500));
    expect(lines[2].text, 'Simple tag');
    expect(lines[3].timestamp, const Duration(seconds: 25, milliseconds: 250));

    // Positive offset advances displayed lyric earlier relative to position.
    expect(
      LrcParser.findActiveLineIndex(
        lines,
        const Duration(seconds: 10, milliseconds: 200),
      ),
      0,
    );
    expect(
      LrcParser.findActiveLineIndex(
        lines,
        const Duration(seconds: 10, milliseconds: 200),
        offsetMs: 400,
      ),
      1,
    );
    expect(formatLyricOffset(500), '+0.5s');
    expect(formatLyricOffset(-1000), '-1.0s');
    expect(formatLyricOffset(0), '0.0s');

    // Separate translation LRC matches exact timestamp cleanly.
    final separate = LrcParser.parseSynced(
      '[00:05.00]Hello\n[00:10.00]World',
      translationLrc: '[00:10.00]Mundo',
    );
    expect(separate[0].translation, isNull);
    expect(separate[1].translation, 'Mundo');
    expect(LrcParser.stripTimestamps('[00:05.00]Hello'), 'Hello');
  });

  test(
      'LyricsController enforces opt-in, caches offline, protects user edits, '
      'persists offsets, and imports genuine translations', () async {
    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db = await LibraryDatabase.openInMemory();
    final service = _FakeLyricsService(
      result: const LyricsLookupResult(
        status: LyricsLookupStatus.found,
        candidates: <LyricsLookupCandidate>[
          LyricsLookupCandidate(
            sourceName: 'LRCLIB',
            sourceId: '991',
            trackName: 'Warm Paper',
            artistName: 'Analog Trio',
            syncedLrc: '[00:04.00]Line A\n[00:08.00]Line B',
            plainLyrics: 'Line A\nLine B',
          ),
        ],
      ),
    );
    final picker = _FakeLrcPicker(
      nextFile: const PickedLrcFile(
        name: 'custom.lrc',
        content: '[00:02.00]Custom user line',
      ),
    );
    final bridge = _FakeStorageBridge();

    final container = ProviderContainer(
      overrides: [
        localKeyValueStoreProvider.overrideWithValue(store),
        libraryDatabaseProvider.overrideWithValue(db),
        lyricsLookupServiceProvider.overrideWithValue(service),
        lrcFilePickerProvider.overrideWithValue(picker),
        deviceStorageBridgeProvider.overrideWithValue(bridge),
        localAudioScannerProvider.overrideWithValue(_StubScanner()),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });

    final notifier = container.read(lyricsControllerProvider.notifier);
    await container
        .read(downloadsControllerProvider.notifier)
        .refreshEnvironment();

    // Opt-in OFF by default: lookup returns disabled with zero HTTP calls.
    final disabledRes = await notifier.fetchOnlineForTrack(_sampleTrack);
    expect(disabledRes.status, LyricsLookupStatus.disabled);
    expect(service.lookupCalls, 0);

    // Enable online lyrics and fetch from LRCLIB -> cached locally.
    await notifier.setOnlineLyricsEnabled(true);
    final foundRes = await notifier.fetchOnlineForTrack(_sampleTrack);
    expect(foundRes.status, LyricsLookupStatus.found);
    expect(service.lookupCalls, 1);
    final cachedDoc = container.read(lyricsControllerProvider).document;
    expect(cachedDoc?.sourceName, 'LRCLIB');
    expect(cachedDoc?.hasSynced, isTrue);

    // Offline mode serves cached lyrics cleanly without calling LRCLIB again.
    await container
        .read(downloadsControllerProvider.notifier)
        .setOfflineMode(true);
    final offlineCached = await notifier.fetchOnlineForTrack(_sampleTrack);
    expect(offlineCached.status, LyricsLookupStatus.found);
    expect(service.lookupCalls, 1);

    // Forced lookup while offline returns offline.
    final offlineForced = await notifier.fetchOnlineForTrack(
      _sampleTrack,
      forceRefresh: true,
    );
    expect(offlineForced.status, LyricsLookupStatus.offline);
    expect(service.lookupCalls, 1);

    // Per-track offset persists and clamps.
    await notifier.setOffset(_sampleTrack.id, 50000);
    expect(
      container.read(lyricsControllerProvider).document?.offsetMs,
      LyricsController.maxOffsetMs,
    );
    await notifier.setOffset(_sampleTrack.id, -1500);
    expect(
      (await container
              .read(lyricsRepositoryProvider)
              .getByTrackKey(_sampleTrack.id))
          ?.offsetMs,
      -1500,
    );

    // Manual LRC import sets isUserEdited = true and prevents auto overwrite.
    expect(await notifier.importLrcFile(_sampleTrack.id), isTrue);
    expect(
      container.read(lyricsControllerProvider).document?.isUserEdited,
      isTrue,
    );
    await container
        .read(downloadsControllerProvider.notifier)
        .setOfflineMode(false);
    await notifier.fetchOnlineForTrack(_sampleTrack, forceRefresh: true);
    expect(
      container.read(lyricsControllerProvider).document?.syncedLrc,
      '[00:02.00]Custom user line',
    );

    // Import genuine translation file.
    picker.nextFile = const PickedLrcFile(
      name: 'es.lrc',
      content: '[00:02.00]Linea del usuario',
    );
    expect(await notifier.importTranslationFile(_sampleTrack.id), isTrue);
    final withTrans = container.read(lyricsControllerProvider).document;
    expect(withTrans?.hasTranslation, isTrue);
    expect(withTrans?.parsedLines.first.translation, 'Linea del usuario');
  });

  test('rescans preserve user-edited track metadata fields', () async {
    final db = await LibraryDatabase.openInMemory();
    addTearDown(db.close);
    final repo = LocalLibraryRepository(db);
    final scanner = _StubScanner()
      ..inventory = const <RawAudioInventoryItem>[
        RawAudioInventoryItem(
          mediaStoreId: 1,
          contentUri: 'content://media/external/audio/media/1',
          filePath: '/music/track.flac',
          folderPath: '/music',
          title: 'Original Title',
          artist: 'Original Artist',
          album: 'Original Album',
          durationMs: 180000,
          dateAddedMs: 1000,
          dateModifiedMs: 1000,
          fileSizeBytes: 5000,
        ),
      ];
    final sync = LibrarySyncService(
      scanner: scanner,
      repository: repo,
      fileExists: (_) => true,
    );

    await sync.sync(nowMs: 1000);
    final initial = (await repo.queryTracks(const LibraryQueryFilter())).single;

    // User edits title & artist (album remains untouched).
    await repo.updateTrackMetadata(
      sourceKey: initial.sourceKey,
      title: 'My Custom Title',
      artist: 'My Artist',
      editedFields: const <String>{'title', 'artist'},
    );

    // Force full rescan with changed file tags on disk.
    scanner.inventory = const <RawAudioInventoryItem>[
      RawAudioInventoryItem(
        mediaStoreId: 1,
        contentUri: 'content://media/external/audio/media/1',
        filePath: '/music/track.flac',
        folderPath: '/music',
        title: 'File Tag Title',
        artist: 'File Tag Artist',
        album: 'Updated Album',
        durationMs: 180000,
        dateAddedMs: 1000,
        dateModifiedMs: 2000,
        fileSizeBytes: 6000,
      ),
    ];
    await sync.sync(forceFullRescan: true, nowMs: 2000);

    final after = (await repo.queryTracks(const LibraryQueryFilter())).single;
    expect(after.title, 'My Custom Title');
    expect(after.artist, 'My Artist');
    expect(after.album, 'Updated Album');
  });

  testWidgets(
      'FullLyricsScreen displays attribution, synced lines, offset, '
      'and MetadataEditorSheet protects edited fields', (tester) async {
    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db = await LibraryDatabase.openInMemory();
    final engine = FakeAudioEngine();
    final service = _FakeLyricsService(
      result: const LyricsLookupResult(
        status: LyricsLookupStatus.found,
        candidates: <LyricsLookupCandidate>[
          LyricsLookupCandidate(
            sourceName: 'LRCLIB',
            trackName: 'Suggested Title',
            artistName: 'Suggested Artist',
            albumName: 'Suggested Album',
            syncedLrc: '[00:01.00]First line\n[00:05.00]Second line',
          ),
        ],
      ),
    );
    addTearDown(engine.dispose);
    addTearDown(db.close);

    final container = ProviderContainer(
      overrides: [
        localKeyValueStoreProvider.overrideWithValue(store),
        libraryDatabaseProvider.overrideWithValue(db),
        audioEngineProvider.overrideWithValue(engine),
        lyricsLookupServiceProvider.overrideWithValue(service),
        deviceStorageBridgeProvider.overrideWithValue(_FakeStorageBridge()),
        localAudioScannerProvider.overrideWithValue(_StubScanner()),
      ],
    );
    addTearDown(container.dispose);

    await container.read(lyricsControllerProvider.notifier).saveManualLyrics(
          trackSourceKey: _sampleTrack.id,
          rawText: '[00:01.00]First line\n[00:01.00]Translated first',
          sourceName: 'LRCLIB',
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: VynlTheme.dark(),
          home: const FullLyricsScreen(track: _sampleTrack),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Source: LRCLIB'), findsOneWidget);
    expect(find.text('First line'), findsOneWidget);
    expect(find.byTooltip('Show translation'), findsOneWidget);

    await tester.tap(find.byTooltip('Show translation'));
    await tester.pumpAndSettle();
    expect(find.text('Translated first'), findsOneWidget);

    await tester.tap(find.byTooltip('Advance lyrics by 0.5 seconds'));
    await tester.pumpAndSettle();
    expect(find.text('Offset +0.5s'), findsOneWidget);

    // Verify MetadataEditorSheet leaves user-edited fields unchecked by default.
    await container
        .read(downloadsControllerProvider.notifier)
        .refreshEnvironment();
    await container
        .read(lyricsControllerProvider.notifier)
        .setOnlineLyricsEnabled(true);
    await container.read(localLibraryRepositoryProvider).applySyncDelta(
      inserts: const <LibraryTrack>[
        LibraryTrack(
          sourceKey: 'track-lrc-1',
          contentUri: 'content://media/external/audio/media/10',
          filePath: '/music/warm_paper.flac',
          folderPath: '/music',
          title: 'User Title',
          artist: 'Analog Trio',
          album: 'Side One',
          duration: Duration(minutes: 3, seconds: 10),
          dateAddedMs: 1000,
          dateModifiedMs: 1000,
          fileSizeBytes: 5000,
        ),
      ],
      updates: const <LibraryTrack>[],
      removals: const <String>[],
      scanTimeMs: 1000,
    );
    await container.read(localLibraryRepositoryProvider).updateTrackMetadata(
      sourceKey: 'track-lrc-1',
      title: 'User Title',
      editedFields: const <String>{'title'},
    );
    await container
        .read(libraryControllerProvider.notifier)
        .refreshFromDatabase();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: VynlTheme.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showMetadataEditorSheet(context, track: _sampleTrack),
                child: const Text('Open Editor'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Editor'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Find matches on LRCLIB'));
    await tester.tap(find.text('Find matches on LRCLIB'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Review'));
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();

    final titleCheckbox = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, 'Title (edited by you)'),
    );
    expect(titleCheckbox.value, isFalse);
  });
}
