import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vynl/core/storage/local_key_value_store.dart';
import 'package:vynl/core/storage/storage_keys.dart';
import 'package:vynl/features/library/data/track_annotations_repository.dart';
import 'package:vynl/features/library/domain/library_models.dart';

/// User-authored local smart playlist rule (strictly offline & deterministic).
@immutable
class CustomSmartRule {
  const CustomSmartRule({
    required this.id,
    required this.name,
    this.minRating = 0,
    this.genreContains = '',
    this.tagContains = '',
    this.format = 'any',
    this.minDurationMin = 0,
    this.limit = 100,
  });

  final String id;
  final String name;
  final int minRating;
  final String genreContains;
  final String tagContains;
  final String format; // any | lossless | mp3 | opus | m4a
  final int minDurationMin;
  final int limit;

  List<LibraryTrack> evaluate(
    List<LibraryTrack> tracks,
    Map<String, TrackAnnotation> annotations,
  ) {
    final genreQ = genreContains.trim().toLowerCase();
    final tagQ = tagContains.trim().toLowerCase();
    final results = <LibraryTrack>[];
    for (final track in tracks) {
      final ann = annotations[track.sourceKey];
      if (minRating > 0 && (ann?.rating ?? 0) < minRating) {
        continue;
      }
      if (genreQ.isNotEmpty &&
          !(track.genre ?? '').toLowerCase().contains(genreQ)) {
        continue;
      }
      if (tagQ.isNotEmpty &&
          !(ann?.tags ?? '').toLowerCase().contains(tagQ)) {
        continue;
      }
      if (minDurationMin > 0 && track.duration.inMinutes < minDurationMin) {
        continue;
      }
      final lowerPath = track.filePath.toLowerCase();
      final matchesFormat = switch (format) {
        'lossless' => lowerPath.endsWith('.flac') ||
            lowerPath.endsWith('.wav') ||
            lowerPath.endsWith('.alac') ||
            lowerPath.endsWith('.aiff'),
        'mp3' => lowerPath.endsWith('.mp3'),
        'opus' => lowerPath.endsWith('.opus') || lowerPath.endsWith('.ogg'),
        'm4a' => lowerPath.endsWith('.m4a') || lowerPath.endsWith('.aac'),
        _ => true,
      };
      if (!matchesFormat) {
        continue;
      }
      results.add(track);
      if (results.length >= limit) {
        break;
      }
    }
    return results;
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'minRating': minRating,
        'genreContains': genreContains,
        'tagContains': tagContains,
        'format': format,
        'minDurationMin': minDurationMin,
        'limit': limit,
      };

  static CustomSmartRule? fromJson(Object? raw) {
    if (raw is! Map<Object?, Object?>) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || name is! String || id.isEmpty || name.isEmpty) {
      return null;
    }
    return CustomSmartRule(
      id: id,
      name: name,
      minRating: ((raw['minRating'] as int?) ?? 0).clamp(0, 5),
      genreContains: (raw['genreContains'] as String?) ?? '',
      tagContains: (raw['tagContains'] as String?) ?? '',
      format: (raw['format'] as String?) ?? 'any',
      minDurationMin: ((raw['minDurationMin'] as int?) ?? 0).clamp(0, 120),
      limit: ((raw['limit'] as int?) ?? 100).clamp(1, 500),
    );
  }
}

final customSmartRulesProvider =
    NotifierProvider<CustomSmartRulesController, List<CustomSmartRule>>(
  CustomSmartRulesController.new,
);

/// Persists user-created smart playlist rules in local preferences.
class CustomSmartRulesController extends Notifier<List<CustomSmartRule>> {
  @override
  List<CustomSmartRule> build() {
    final raw = ref.watch(localKeyValueStoreProvider).getString(
          StorageKeys.customSmartPlaylists,
        );
    if (raw == null || raw.isEmpty) return const <CustomSmartRule>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<Object?>) return const <CustomSmartRule>[];
      return decoded
          .map(CustomSmartRule.fromJson)
          .whereType<CustomSmartRule>()
          .toList(growable: false);
    } on FormatException {
      return const <CustomSmartRule>[];
    }
  }

  Future<void> addRule(CustomSmartRule rule) async {
    final next = <CustomSmartRule>[rule, ...state];
    await _persist(next);
  }

  Future<void> deleteRule(String id) async {
    final next = state.where((r) => r.id != id).toList(growable: false);
    await _persist(next);
  }

  Future<void> _persist(List<CustomSmartRule> next) async {
    await ref.read(localKeyValueStoreProvider).setString(
          StorageKeys.customSmartPlaylists,
          jsonEncode(next.map((r) => r.toJson()).toList(growable: false)),
        );
    if (ref.mounted) {
      state = next;
    }
  }
}
