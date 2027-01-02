import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/core/localization/vynl_localizations.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/core/theme/vynl_theme.dart';
import 'package:vynl/features/backup/data/backup_repository.dart';
import 'package:vynl/features/backup/domain/backup_models.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/security/application/app_lock_controller.dart';
import 'package:vynl/features/security/domain/app_lock_models.dart';
import 'package:vynl/features/security/presentation/app_lock_gate.dart';
import 'package:vynl/features/settings/presentation/licenses_screen.dart';
import 'package:vynl/features/settings/presentation/privacy_screen.dart';
import 'package:vynl/features/settings/presentation/settings_screen.dart';

import '../../helpers/fake_audio_engine.dart';

final class _FakeBiometricBridge implements BiometricAuthBridge {
  _FakeBiometricBridge({this.available = false, this.succeed = false});

  bool available;
  bool succeed;

  @override
  Future<bool> authenticateBiometric({String reason = 'Unlock Vynl'}) async {
    return available && succeed;
  }

  @override
  Future<bool> canUseBiometric() async => available;
}

final class _NoopScanner implements LocalAudioScanner {
  @override
  Future<MediaPermissionStatus> checkPermission() async {
    return MediaPermissionStatus.granted;
  }

  @override
  Future<List<ExtractedAudioMetadata>> extractMetadataBatch(
    List<RawAudioInventoryItem> items,
  ) async {
    return const <ExtractedAudioMetadata>[];
  }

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
  }) async {
    return const <RawAudioInventoryItem>[];
  }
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

  test(
      'BackupCryptoService performs real AES-256-GCM round-trip and rejects '
      'wrong passphrase or tampering', () async {
    final crypto = BackupCryptoService(iterations: 2000);
    const secret = '{"vynlBackup":1,"encrypted":false,"hello":"world"}';

    final envelope = await crypto.encrypt(
      plainJson: secret,
      passphrase: 'correct-horse-battery',
    );
    expect(BackupCryptoService.isEncryptedEnvelope(envelope), isTrue);
    expect(envelope.contains('hello'), isFalse);

    final decrypted = await crypto.decrypt(
      envelopeJson: envelope,
      passphrase: 'correct-horse-battery',
    );
    expect(decrypted, secret);

    await expectLater(
      crypto.decrypt(envelopeJson: envelope, passphrase: 'wrong-password'),
      throwsA(isA<BackupDecryptionException>()),
    );

    final map = jsonDecode(envelope) as Map<String, Object?>;
    final bytes = base64Decode(map['ciphertext']! as String);
    bytes[0] = bytes[0] ^ 0xFF;
    map['ciphertext'] = base64Encode(bytes);
    await expectLater(
      crypto.decrypt(
        envelopeJson: jsonEncode(map),
        passphrase: 'correct-horse-battery',
      ),
      throwsA(isA<BackupDecryptionException>()),
    );

    expect(
      () => VynlBackupPayload.decode('{not json'),
      throwsA(isA<BackupFormatException>()),
    );
  });

  test('BackupRepository exports and restores data without leaking PIN secrets',
      () async {
    final store1 = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db1 = await LibraryDatabase.openInMemory();
    addTearDown(db1.close);

    await store1.setString(StorageKeys.themePreference, 'amoled');
    await store1.setString(StorageKeys.localeCode, 'ar');
    await store1.setBool(StorageKeys.offlineMode, true);
    await store1.setString(StorageKeys.appLockPinHash, 'SECRET_HASH');
    await store1.setString(StorageKeys.appLockPinSalt, 'SECRET_SALT');
    await store1.setBool(StorageKeys.appLockEnabled, true);

    final raw1 = await db1.database;
    await raw1.insert('excluded_folders', <String, Object?>{
      'folder_path': '/podcasts',
      'added_at_ms': 1000,
    });
    final folderId = await raw1.insert('playlist_folders', <String, Object?>{
      'name': 'Favorites',
      'created_at_ms': 1000,
    });
    final playlistId = await raw1.insert('playlists', <String, Object?>{
      'name': 'Late Night',
      'description': 'Calm',
      'folder_id': folderId,
      'is_pinned': 1,
      'created_at_ms': 1000,
      'updated_at_ms': 2000,
    });
    await raw1.insert('playlist_entries', <String, Object?>{
      'playlist_id': playlistId,
      'track_source_key': 'track-1',
      'position_index': 0,
      'added_at_ms': 1000,
    });
    await raw1.insert('lyrics', <String, Object?>{
      'track_source_key': 'track-1',
      'source_name': 'Manual',
      'plain_lyrics': 'Hello world',
      'is_user_edited': 1,
      'fetched_at_ms': 1000,
      'updated_at_ms': 1000,
    });
    await raw1.insert('listening_events', <String, Object?>{
      'session_id': 's1',
      'track_source_key': 'track-1',
      'title': 'Song',
      'artist': 'Artist',
      'listened_ms': 120000,
      'started_at_ms': 1000,
      'ended_at_ms': 121000,
    });

    final repo1 = BackupRepository(database: db1, store: store1);
    final payload = await repo1.exportPayload();
    expect(
      payload.preferences.containsKey(StorageKeys.appLockPinHash),
      isFalse,
    );
    expect(
      payload.preferences.containsKey(StorageKeys.appLockPinSalt),
      isFalse,
    );
    expect(
      payload.preferences.containsKey(StorageKeys.appLockEnabled),
      isFalse,
    );
    expect(payload.preferences[StorageKeys.themePreference], 'amoled');

    final decoded = VynlBackupPayload.decode(payload.encodePretty());

    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final store2 = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db2 = await LibraryDatabase.openInMemory();
    addTearDown(db2.close);

    final repo2 = BackupRepository(database: db2, store: store2);
    final summary = await repo2.restorePayload(decoded, encrypted: false);
    expect(summary.playlistCount, 1);
    expect(summary.lyricsCount, 1);
    expect(summary.eventCount, 1);
    expect(summary.excludedFolderCount, 1);
    expect(store2.getString(StorageKeys.themePreference), 'amoled');
    expect(store2.getString(StorageKeys.localeCode), 'ar');
    expect(store2.getBool(StorageKeys.offlineMode), isTrue);
    expect(store2.getString(StorageKeys.appLockPinHash), isNull);

    final raw2 = await db2.database;
    final restoredPlaylists = await raw2.query('playlists');
    expect(restoredPlaylists.single['name'], 'Late Night');
    expect(restoredPlaylists.single['folder_id'], isNotNull);
    expect(await raw2.query('playlist_entries'), hasLength(1));
  });

  test('AppLockController hashes PIN with PBKDF2 and handles biometric gate',
      () async {
    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final biometric = _FakeBiometricBridge(available: true, succeed: true);
    final container = ProviderContainer(
      overrides: [
        localKeyValueStoreProvider.overrideWithValue(store),
        pinHasherProvider.overrideWithValue(PinHasher(iterations: 2000)),
        biometricAuthBridgeProvider.overrideWithValue(biometric),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(appLockControllerProvider.notifier);
    await controller.refreshBiometricAvailability();
    await controller.enableWithPin('2468');
    expect(store.getString(StorageKeys.appLockPinHash), isNot('2468'));
    expect(container.read(appLockControllerProvider).isLocked, isFalse);

    controller.lockNow();
    expect(container.read(appLockControllerProvider).isLocked, isTrue);

    expect(await controller.unlockWithPin('0000'), isFalse);
    expect(container.read(appLockControllerProvider).isLocked, isTrue);

    expect(await controller.unlockWithPin('2468'), isTrue);
    expect(container.read(appLockControllerProvider).isLocked, isFalse);

    await controller.setUseBiometric(true);
    controller.lockNow();
    expect(await controller.unlockWithBiometric(), isTrue);
    expect(container.read(appLockControllerProvider).isLocked, isFalse);

    await controller.disable();
    expect(container.read(appLockControllerProvider).enabled, isFalse);
  });

  testWidgets(
      'SettingsScreen searches, scales at 2.0x, and renders RTL cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db = await LibraryDatabase.openInMemory();
    final engine = FakeAudioEngine();
    addTearDown(engine.dispose);
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          localAudioScannerProvider.overrideWithValue(_NoopScanner()),
          audioEngineProvider.overrideWithValue(engine),
          biometricAuthBridgeProvider.overrideWithValue(
            _FakeBiometricBridge(available: false),
          ),
        ],
        child: MaterialApp(
          theme: VynlTheme.light(),
          locale: const Locale('ar'),
          supportedLocales: VynlLocalizations.supportedLocales,
          localizationsDelegates: [
            VynlLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const MediaQuery(
            data: MediaQueryData(
              size: Size(412, 915),
              textScaler: TextScaler.linear(2.0),
              disableAnimations: true,
            ),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: SettingsScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('الإعدادات'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'privacy');
    await tester.pumpAndSettle();
    expect(find.text('Privacy & permissions'), findsOneWidget);
    expect(find.text('Warm Paper daylight canvas'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzzz-missing');
    await tester.pumpAndSettle();
    expect(find.text('لا توجد إعدادات مطابقة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PrivacyScreen, LicensesScreen, and AppLockGate render cleanly',
      (tester) async {
    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    await store.setString(StorageKeys.appLockPinHash, 'abc');
    await store.setString(StorageKeys.appLockPinSalt, 'def');
    await store.setBool(StorageKeys.appLockEnabled, true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          pinHasherProvider.overrideWithValue(PinHasher(iterations: 1000)),
          biometricAuthBridgeProvider.overrideWithValue(
            _FakeBiometricBridge(available: false),
          ),
        ],
        child: MaterialApp(
          theme: VynlTheme.dark(),
          home: const AppLockGate(child: Text('Unlocked Body')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unlock Vynl'), findsOneWidget);
    expect(find.text('Unlocked Body'), findsNothing);

    final unlockSize = tester.getSize(
      find.widgetWithText(FilledButton, 'Unlock'),
    );
    expect(unlockSize.height, greaterThanOrEqualTo(48.0));

    await tester.pumpWidget(
      MaterialApp(theme: VynlTheme.light(), home: const PrivacyScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Online music & saving offline'), findsOneWidget);
    expect(find.text('Lyrics lookup'), findsOneWidget);
    expect(find.textContaining('Fingerprint or face unlock'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(theme: VynlTheme.light(), home: const LicensesScreen()),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Licensed under GNU GPL v3.0 (GPL-3.0-only).'),
      findsOneWidget,
    );
    expect(find.text('NewPipeExtractor'), findsOneWidget);
    expect(find.text('View compiled package licenses'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
