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
  final store = await SharedPreferencesKeyValueStore.create(
    allowList: StorageKeys.allowList,
  );
  final libraryDatabase = await LibraryDatabase.openDefault();
  final audioEngine = await JustAudioEngine.create();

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
