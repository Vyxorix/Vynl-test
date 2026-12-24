import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/app/vynl_app.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';
import 'package:vynl/features/playback/data/just_audio_engine.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Open lightweight key-value prefs and SQLite in parallel for fast startup.
  // AudioService initializes lazily after the first frame.
  final results = await Future.wait<Object>(<Future<Object>>[
    SharedPreferencesKeyValueStore.create(allowList: StorageKeys.allowList),
    LibraryDatabase.openDefault(),
  ]);
  final store = results[0] as SharedPreferencesKeyValueStore;
  final libraryDatabase = results[1] as LibraryDatabase;
  final audioEngine = JustAudioEngine();

  runApp(
    ProviderScope(
      overrides: [
        localKeyValueStoreProvider.overrideWithValue(store),
        libraryDatabaseProvider.overrideWithValue(libraryDatabase),
        audioEngineProvider.overrideWithValue(audioEngine),
      ],
      retry: (retryCount, error) => null,
      child: const VynlApp(),
    ),
  );
}
