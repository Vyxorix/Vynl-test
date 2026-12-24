import 'package:flutter/foundation.dart';

/// A single timestamped lyric line, with optional genuinely provided translation.
@immutable
class LyricLine {
  const LyricLine({
    required this.timestamp,
    required this.text,
    this.translation,
  });

  final Duration timestamp;
  final String text;
  final String? translation;
}

/// Persisted lyrics record cached locally for offline playback.
@immutable
class LyricsDocument {
  const LyricsDocument({
    required this.trackSourceKey,
    required this.sourceName,
    required this.fetchedAtMs,
    required this.updatedAtMs,
    this.sourceId,
    this.syncedLrc,
    this.plainLyrics,
    this.translationLrc,
    this.translationLabel,
    this.isInstrumental = false,
    this.isUserEdited = false,
    this.offsetMs = 0,
  });

  final String trackSourceKey;
  final String sourceName;
  final String? sourceId;
  final String? syncedLrc;
  final String? plainLyrics;
  final String? translationLrc;
  final String? translationLabel;
  final bool isInstrumental;
  final bool isUserEdited;
  final int offsetMs;
  final int fetchedAtMs;
  final int updatedAtMs;

  List<LyricLine> get parsedLines => LrcParser.parseSynced(
        syncedLrc ?? '',
        translationLrc: translationLrc,
      );

  bool get hasSynced => (syncedLrc ?? '').trim().isNotEmpty;

  bool get hasPlain => (plainLyrics ?? '').trim().isNotEmpty;

  bool get hasTranslation {
    if ((translationLrc ?? '').trim().isNotEmpty) {
      return true;
    }
    return parsedLines.any(
      (line) => line.translation != null && line.translation!.trim().isNotEmpty,
    );
  }

  bool get isEmpty => !isInstrumental && !hasSynced && !hasPlain;

  static const Object _unset = Object();

  LyricsDocument copyWith({
    String? sourceName,
    Object? sourceId = _unset,
    Object? syncedLrc = _unset,
    Object? plainLyrics = _unset,
    Object? translationLrc = _unset,
    Object? translationLabel = _unset,
    bool? isInstrumental,
    bool? isUserEdited,
    int? offsetMs,
    int? fetchedAtMs,
    int? updatedAtMs,
  }) {
    return LyricsDocument(
      trackSourceKey: trackSourceKey,
      sourceName: sourceName ?? this.sourceName,
      sourceId: identical(sourceId, _unset)
          ? this.sourceId
          : sourceId as String?,
      syncedLrc: identical(syncedLrc, _unset)
          ? this.syncedLrc
          : syncedLrc as String?,
      plainLyrics: identical(plainLyrics, _unset)
          ? this.plainLyrics
          : plainLyrics as String?,
      translationLrc: identical(translationLrc, _unset)
          ? this.translationLrc
          : translationLrc as String?,
      translationLabel: identical(translationLabel, _unset)
          ? this.translationLabel
          : translationLabel as String?,
      isInstrumental: isInstrumental ?? this.isInstrumental,
      isUserEdited: isUserEdited ?? this.isUserEdited,
      offsetMs: offsetMs ?? this.offsetMs,
      fetchedAtMs: fetchedAtMs ?? this.fetchedAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }
}

/// Result candidate returned by an external lyrics service such as LRCLIB.
@immutable
class LyricsLookupCandidate {
  const LyricsLookupCandidate({
    required this.sourceName,
    required this.trackName,
    required this.artistName,
    this.sourceId,
    this.albumName = '',
    this.duration = Duration.zero,
    this.syncedLrc,
    this.plainLyrics,
    this.isInstrumental = false,
  });

  final String sourceName;
  final String? sourceId;
  final String trackName;
  final String artistName;
  final String albumName;
  final Duration duration;
  final String? syncedLrc;
  final String? plainLyrics;
  final bool isInstrumental;

  bool get hasSynced => (syncedLrc ?? '').trim().isNotEmpty;

  bool get hasPlain => (plainLyrics ?? '').trim().isNotEmpty;
}

/// Outcome category of a lyrics lookup attempt.
enum LyricsLookupStatus {
  found,
  notFound,
  offline,
  disabled,
  rateLimited,
  error,
}

/// Response returned by a [LyricsLookupService] query.
@immutable
class LyricsLookupResult {
  const LyricsLookupResult({
    required this.status,
    this.candidates = const <LyricsLookupCandidate>[],
    this.errorMessage,
    this.retryAfter,
  });

  final LyricsLookupStatus status;
  final List<LyricsLookupCandidate> candidates;
  final String? errorMessage;
  final Duration? retryAfter;
}

/// File payload returned when the user picks a local `.lrc` or `.txt` file.
@immutable
class PickedLrcFile {
  const PickedLrcFile({
    required this.name,
    required this.content,
  });

  final String name;
  final String content;
}

/// Service interface for documented online lyrics lookup providers.
abstract interface class LyricsLookupService {
  Future<LyricsLookupResult> lookupExact({
    required String title,
    required String artist,
    required String album,
    required Duration duration,
  });

  Future<LyricsLookupResult> search(String query);
}

/// Platform boundary for picking user-owned `.lrc` / `.txt` files.
abstract interface class LrcFilePicker {
  Future<PickedLrcFile?> pickLrcFile();
}

/// Pure-Dart parser and synchronizer for LRC files.
abstract final class LrcParser {
  static final RegExp _timestampPattern = RegExp(
    r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]',
  );
  static final RegExp _offsetTagPattern = RegExp(
    r'^\[offset:\s*([+-]?\d+)\s*\]$',
    caseSensitive: false,
  );
  static final RegExp _metaTagPattern = RegExp(
    r'^\[(?:ar|ti|al|au|by|re|ve|length|id):\s*.*\]$',
    caseSensitive: false,
  );

  /// Returns `true` when [raw] contains at least one valid LRC timestamp tag.
  static bool containsTimestamps(String raw) => _timestampPattern.hasMatch(raw);

  /// Extracts an optional `[offset:+/-ms]` value declared inside an LRC file.
  static int? extractOffsetMs(String raw) {
    for (final line in raw.split(RegExp(r'\r?\n'))) {
      final match = _offsetTagPattern.firstMatch(line.trim());
      if (match != null) {
        return int.tryParse(match.group(1) ?? '');
      }
    }
    return null;
  }

  /// Parses synchronized LRC text into sorted [LyricLine] entries.
  ///
  /// Genuine translations are attached only when:
  /// - A separate [translationLrc] provides a matching timestamp, or
  /// - Two consecutive lines share the exact same timestamp inside [raw].
  static List<LyricLine> parseSynced(
    String raw, {
    String? translationLrc,
  }) {
    if (raw.trim().isEmpty) {
      return const <LyricLine>[];
    }

    final translationByMs = <int, String>{};
    if (translationLrc != null && translationLrc.trim().isNotEmpty) {
      for (final entry in _parseRawEntries(translationLrc)) {
        if (entry.text.isNotEmpty) {
          translationByMs.putIfAbsent(
            entry.timestamp.inMilliseconds,
            () => entry.text,
          );
        }
      }
    }

    final rawEntries = _parseRawEntries(raw);
    if (rawEntries.isEmpty) {
      return const <LyricLine>[];
    }

    final lines = <LyricLine>[];
    for (var i = 0; i < rawEntries.length; i++) {
      final current = rawEntries[i];
      String? translation = translationByMs[current.timestamp.inMilliseconds];
      if (translation == null &&
          i + 1 < rawEntries.length &&
          rawEntries[i + 1].timestamp == current.timestamp &&
          current.text.isNotEmpty &&
          rawEntries[i + 1].text.isNotEmpty) {
        translation = rawEntries[i + 1].text;
        i++;
      }
      lines.add(
        LyricLine(
          timestamp: current.timestamp,
          text: current.text,
          translation: translation,
        ),
      );
    }
    return lines;
  }

  /// Strips timestamp and header tags from LRC text to produce plain lines.
  static String stripTimestamps(String raw) {
    final output = <String>[];
    for (final rawLine in raw.split(RegExp(r'\r?\n'))) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) {
        output.add('');
        continue;
      }
      if (_metaTagPattern.hasMatch(trimmed) ||
          _offsetTagPattern.hasMatch(trimmed)) {
        continue;
      }
      final cleaned = trimmed.replaceAll(_timestampPattern, '').trim();
      output.add(cleaned);
    }
    return output.join('\n').trim();
  }

  /// Finds the active lyric line index for [position] adjusted by [offsetMs].
  ///
  /// Positive [offsetMs] shifts lyrics earlier relative to playback position;
  /// negative [offsetMs] delays them.
  static int findActiveLineIndex(
    List<LyricLine> lines,
    Duration position, {
    int offsetMs = 0,
  }) {
    if (lines.isEmpty) {
      return -1;
    }
    final adjustedMs = position.inMilliseconds + offsetMs;
    var low = 0;
    var high = lines.length - 1;
    var result = -1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (lines[mid].timestamp.inMilliseconds <= adjustedMs) {
        result = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return result;
  }

  static List<_RawLrcEntry> _parseRawEntries(String raw) {
    final entries = <_RawLrcEntry>[];
    var order = 0;
    for (final rawLine in raw.split(RegExp(r'\r?\n'))) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty ||
          _metaTagPattern.hasMatch(trimmed) ||
          _offsetTagPattern.hasMatch(trimmed)) {
        continue;
      }
      final matches = _timestampPattern.allMatches(trimmed).toList();
      if (matches.isEmpty) {
        continue;
      }
      final text = trimmed.replaceAll(_timestampPattern, '').trim();
      for (final match in matches) {
        final minutes = int.parse(match.group(1)!);
        final seconds = int.parse(match.group(2)!);
        final fracRaw = match.group(3);
        var millis = 0;
        if (fracRaw != null && fracRaw.isNotEmpty) {
          if (fracRaw.length == 1) {
            millis = int.parse(fracRaw) * 100;
          } else if (fracRaw.length == 2) {
            millis = int.parse(fracRaw) * 10;
          } else {
            millis = int.parse(fracRaw.substring(0, 3));
          }
        }
        entries.add(
          _RawLrcEntry(
            timestamp: Duration(
              minutes: minutes,
              seconds: seconds,
              milliseconds: millis,
            ),
            text: text,
            order: order++,
          ),
        );
      }
    }
    entries.sort((a, b) {
      final cmp = a.timestamp.compareTo(b.timestamp);
      return cmp != 0 ? cmp : a.order.compareTo(b.order);
    });
    return entries;
  }
}

final class _RawLrcEntry {
  const _RawLrcEntry({
    required this.timestamp,
    required this.text,
    required this.order,
  });

  final Duration timestamp;
  final String text;
  final int order;
}

/// Formats a lyric sync offset in seconds (e.g. `+0.5s`, `-1.0s`, `0.0s`).
String formatLyricOffset(int offsetMs) {
  if (offsetMs == 0) {
    return '0.0s';
  }
  final seconds = offsetMs / 1000.0;
  final prefix = offsetMs > 0 ? '+' : '';
  return '$prefix${seconds.toStringAsFixed(1)}s';
}
