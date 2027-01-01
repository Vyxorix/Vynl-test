import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/core/theme/vynl_theme.dart';
import 'package:vynl/features/effects/application/audio_effects_controller.dart';
import 'package:vynl/features/effects/domain/audio_effects_models.dart';
import 'package:vynl/features/effects/presentation/equalizer_screen.dart';
import 'package:vynl/features/library/application/library_controller.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/playback/application/playback_controller.dart';

import '../../helpers/fake_audio_engine.dart';

final class _FakeAudioEffectsBridge implements AudioEffectsBridge {
  _FakeAudioEffectsBridge({
    this.capabilities = const AudioEffectsCapabilities(),
  });

  AudioEffectsCapabilities capabilities;
  final StreamController<List<double>> _barsController =
      StreamController<List<double>>.broadcast();
  bool hasVisualizerPermission = false;
  bool visualizerEnabled = false;
  int applyCalls = 0;
  int attachCalls = 0;
  List<double> lastAppliedBands = const <double>[];
  double lastPreampDb = 0.0;
  bool lastEnabled = false;

  @override
  Stream<List<double>> get visualizerBars => _barsController.stream;

  @override
  Future<AudioEffectsCapabilities> applySettings({
    required bool enabled,
    required double preampDb,
    double balance = 0.0,
    required List<double> bandGainsDb,
    required double bassBoost,
    required double virtualizer,
  }) async {
    applyCalls++;
    lastEnabled = enabled;
    lastPreampDb = preampDb;
    lastAppliedBands = List<double>.of(bandGainsDb);
    return capabilities;
  }

  @override
  Future<AudioEffectsCapabilities> attachSession(int sessionId) async {
    attachCalls++;
    capabilities = AudioEffectsCapabilities(
      sessionAttached: sessionId > 0,
      eqSupported: capabilities.eqSupported,
      eqBackend: capabilities.eqBackend,
      preampSupported: capabilities.preampSupported,
      balanceSupported: capabilities.balanceSupported,
      bassBoostSupported: capabilities.bassBoostSupported,
      virtualizerSupported: capabilities.virtualizerSupported,
      bandCount: capabilities.bandCount,
      centerFrequenciesHz: capabilities.centerFrequenciesHz,
      minGainDb: capabilities.minGainDb,
      maxGainDb: capabilities.maxGainDb,
      visualizerPermissionGranted: hasVisualizerPermission,
      visualizerSupported: sessionId > 0,
      activeDevice: capabilities.activeDevice,
    );
    return capabilities;
  }

  @override
  Future<bool> checkVisualizerPermission() async => hasVisualizerPermission;

  @override
  Future<AudioEffectsCapabilities> getCapabilities() async => capabilities;

  @override
  Future<AudioOutputDevice> refreshOutputDevice() async =>
      capabilities.activeDevice;

  @override
  Future<bool> requestVisualizerPermission() async => hasVisualizerPermission;

  @override
  Future<bool> setVisualizerEnabled(bool enabled) async {
    if (enabled &&
        (!hasVisualizerPermission || !capabilities.sessionAttached)) {
      visualizerEnabled = false;
      return false;
    }
    visualizerEnabled = enabled;
    return enabled;
  }

  void dispose() {
    unawaited(_barsController.close());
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

  test('formats frequencies, resamples bands, and round-trips config JSON', () {
    expect(formatFrequencyHz(31), '31 Hz');
    expect(formatFrequencyHz(1000), '1 kHz');
    expect(formatFrequencyHz(2500), '2.5 kHz');
    expect(formatFrequencyHz(16000), '16 kHz');

    const profile = AudioEffectsProfile(
      enabled: true,
      activePresetId: 'bass_boost',
      bandGainsDb: <double>[6, 4, 2, 0, -2, -2, 0, 2, 4, 6],
      preampDb: -1.5,
      bassBoost: 0.4,
      virtualizer: 0.25,
    );
    expect(profile.resampleForBandCount(10).length, 10);
    expect(profile.resampleForBandCount(5).length, 5);
    expect(profile.resampleForBandCount(1).single, 2.0);

    const config = AudioEffectsConfig(
      globalProfile: profile,
      perDeviceEnabled: true,
      profilesByDevice: <String, AudioEffectsProfile>{
        'bluetooth': profile,
      },
      customPresets: <EqualizerPreset>[
        EqualizerPreset(
          id: 'custom_1',
          name: 'Studio',
          preampDb: -0.5,
          bandGainsDb: <double>[1, 1, 0, 0, 0, 0, 1, 1, 2, 2],
        ),
      ],
      visualizerEnabled: true,
    );
    final decoded = AudioEffectsConfig.decode(config.encode());
    expect(decoded.perDeviceEnabled, isTrue);
    expect(decoded.customPresets.single.name, 'Studio');
    expect(decoded.profileForDevice('bluetooth').preampDb, -1.5);
    expect(decoded.allPresets.length, kBuiltInEqPresets.length + 1);
  });

  test(
      'AudioEffectsController persists presets, isolates per-device profiles, '
      'resamples legacy 5-band EQ, and gates visualizer permission', () async {
    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final engine = FakeAudioEngine();
    final bridge = _FakeAudioEffectsBridge(
      capabilities: const AudioEffectsCapabilities(
        sessionAttached: true,
        eqSupported: true,
        eqBackend: 'legacy_equalizer',
        preampSupported: false,
        bassBoostSupported: true,
        virtualizerSupported: false,
        bandCount: 5,
        centerFrequenciesHz: <int>[60, 230, 910, 3600, 14000],
        activeDevice: AudioOutputDevice(
          id: 'bluetooth',
          label: 'Bluetooth audio',
        ),
      ),
    );
    addTearDown(() {
      engine.dispose();
      bridge.dispose();
    });

    final container = ProviderContainer(
      overrides: [
        localKeyValueStoreProvider.overrideWithValue(store),
        audioEngineProvider.overrideWithValue(engine),
        audioEffectsBridgeProvider.overrideWithValue(bridge),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(audioEffectsControllerProvider.notifier);
    await notifier.refreshEnvironment();
    await notifier.setEnabled(true);

    // Selecting 10-band preset resamples cleanly to hardware 5 bands.
    final bassPreset =
        kBuiltInEqPresets.firstWhere((p) => p.id == 'bass_boost');
    await notifier.selectPreset(bassPreset);
    expect(bridge.lastEnabled, isTrue);
    expect(bridge.lastAppliedBands.length, 5);
    expect(bridge.lastPreampDb, bassPreset.preampDb);

    // Custom preset CRUD.
    expect(await notifier.saveCustomPreset('Commute'), isTrue);
    final custom =
        container.read(audioEffectsControllerProvider).config.customPresets;
    expect(custom.single.name, 'Commute');
    await notifier.deleteCustomPreset(custom.single.id);
    expect(
      container.read(audioEffectsControllerProvider).config.customPresets,
      isEmpty,
    );

    // Per-device override persists separately from global profile.
    await notifier.setPerDeviceEnabled(true);
    await notifier.setBassBoost(0.75);
    expect(
      container.read(audioEffectsControllerProvider).activeProfile.bassBoost,
      0.75,
    );
    expect(
      container
          .read(audioEffectsControllerProvider)
          .config
          .globalProfile
          .bassBoost,
      0.0,
    );

    // Denied visualizer permission turns visualizer cleanly back off.
    bridge.hasVisualizerPermission = false;
    await notifier.setVisualizerEnabled(true);
    expect(
      container.read(audioEffectsControllerProvider).config.visualizerEnabled,
      isFalse,
    );
    expect(
      container.read(audioEffectsControllerProvider).visualizerActive,
      isFalse,
    );

    // Granted permission activates visualizer while visible and stops on exit.
    bridge.hasVisualizerPermission = true;
    await notifier.setVisualizerEnabled(true);
    expect(
      container.read(audioEffectsControllerProvider).visualizerActive,
      isTrue,
    );
    await notifier.syncVisualizerForScreen(visible: false);
    expect(
      container.read(audioEffectsControllerProvider).visualizerActive,
      isFalse,
    );
  });

  testWidgets('EqualizerScreen communicates unsupported device limits honestly',
      (tester) async {
    final store = await SharedPreferencesKeyValueStore.create(
      allowList: StorageKeys.allowList,
    );
    final db = await LibraryDatabase.openInMemory();
    final engine = FakeAudioEngine();
    final bridge = _FakeAudioEffectsBridge(
      capabilities: const AudioEffectsCapabilities(
        sessionAttached: true,
        eqSupported: false,
        eqBackend: 'none',
        preampSupported: false,
        bassBoostSupported: false,
        virtualizerSupported: false,
      ),
    );
    addTearDown(() {
      engine.dispose();
      bridge.dispose();
    });
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localKeyValueStoreProvider.overrideWithValue(store),
          libraryDatabaseProvider.overrideWithValue(db),
          audioEngineProvider.overrideWithValue(engine),
          audioEffectsBridgeProvider.overrideWithValue(bridge),
        ],
        child: MaterialApp(
          theme: VynlTheme.dark(),
          home: const EqualizerScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Equalizer & effects'), findsOneWidget);
    expect(find.textContaining('EQ unavailable'), findsOneWidget);
    expect(
      find.text('Preamp requires Android 9+ DynamicsProcessing.'),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(
      find.text('Virtualizer'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Not supported'), findsNWidgets(2));
  });
}
