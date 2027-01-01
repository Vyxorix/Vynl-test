import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';

/// Optional curated accent color override (defaults to dynamic artwork tint).
enum VynlAccentPreset {
  dynamicArt(id: 'dynamic', label: 'Dynamic', color: null),
  copper(id: 'copper', label: 'Copper', color: Color(0xFFE4734A)),
  sage(id: 'sage', label: 'Sage', color: Color(0xFF6DA68A)),
  cobalt(id: 'cobalt', label: 'Cobalt', color: Color(0xFF5D8CE0)),
  slate(id: 'slate', label: 'Slate', color: Color(0xFF8C97A8)),
  rose(id: 'rose', label: 'Rose', color: Color(0xFFD67A8E)),
  mono(id: 'mono', label: 'Mono', color: Color(0xFFE6E6EA));

  const VynlAccentPreset({
    required this.id,
    required this.label,
    required this.color,
  });

  final String id;
  final String label;
  final Color? color;

  static VynlAccentPreset fromId(String? raw) {
    for (final preset in values) {
      if (preset.id == raw) {
        return preset;
      }
    }
    return VynlAccentPreset.dynamicArt;
  }
}

/// Visual performance and library scan threshold preferences.
@immutable
class VisualAndScanPrefs {
  const VisualAndScanPrefs({
    this.disableBlur = false,
    this.accentPreset = VynlAccentPreset.dynamicArt,
    this.minTrackDurationMs = 5000,
  });

  final bool disableBlur;
  final VynlAccentPreset accentPreset;
  final int minTrackDurationMs;

  static const List<int> durationPresetsMs = <int>[
    0,
    5000,
    15000,
    30000,
    60000,
  ];

  VisualAndScanPrefs copyWith({
    bool? disableBlur,
    VynlAccentPreset? accentPreset,
    int? minTrackDurationMs,
  }) {
    return VisualAndScanPrefs(
      disableBlur: disableBlur ?? this.disableBlur,
      accentPreset: accentPreset ?? this.accentPreset,
      minTrackDurationMs: minTrackDurationMs ?? this.minTrackDurationMs,
    );
  }
}

final visualAndScanPrefsProvider =
    NotifierProvider<VisualAndScanPrefsController, VisualAndScanPrefs>(
  VisualAndScanPrefsController.new,
);

/// Manages blur/glow reduction, accent override, and min track scan length.
class VisualAndScanPrefsController extends Notifier<VisualAndScanPrefs> {
  @override
  VisualAndScanPrefs build() {
    final store = ref.watch(localKeyValueStoreProvider);
    return VisualAndScanPrefs(
      disableBlur: store.getBool(StorageKeys.disableBlur) ?? false,
      accentPreset: VynlAccentPreset.fromId(
        store.getString(StorageKeys.customAccentId),
      ),
      minTrackDurationMs: store.getInt(StorageKeys.minTrackDurationMs) ?? 5000,
    );
  }

  Future<void> setDisableBlur(bool value) async {
    await ref
        .read(localKeyValueStoreProvider)
        .setBool(StorageKeys.disableBlur, value);
    if (ref.mounted) {
      state = state.copyWith(disableBlur: value);
    }
  }

  Future<void> setAccentPreset(VynlAccentPreset preset) async {
    await ref
        .read(localKeyValueStoreProvider)
        .setString(StorageKeys.customAccentId, preset.id);
    if (ref.mounted) {
      state = state.copyWith(accentPreset: preset);
    }
  }

  Future<void> setMinTrackDurationMs(int ms) async {
    final safe = ms.clamp(0, 600000);
    await ref
        .read(localKeyValueStoreProvider)
        .setInt(StorageKeys.minTrackDurationMs, safe);
    if (ref.mounted) {
      state = state.copyWith(minTrackDurationMs: safe);
    }
  }
}
