import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:vynl/features/lyrics/domain/lyrics_models.dart';

/// Reads sidecar `.lrc` files or embedded lyrics tags directly from local
/// audio files (ID3v2 `USLT`, FLAC/OGG/Opus `LYRICS`, MP4/M4A `©lyr`).
/// Zero network access and zero third-party packages.
Future<LyricsDocument?> readLocalLyricsForTrack({
  required String trackSourceKey,
  required String? filePath,
}) async {
  if (filePath == null || filePath.trim().isEmpty) {
    return null;
  }
  final now = DateTime.now().millisecondsSinceEpoch;
  try {
    final audioFile = File(filePath);
    if (!await audioFile.exists()) {
      return null;
    }

    // 1. Prefer sidecar `<stem>.lrc` sitting right next to the audio file.
    final stem = p.withoutExtension(filePath);
    for (final candidatePath in <String>['$stem.lrc', '$stem.LRC']) {
      final sidecar = File(candidatePath);
      if (await sidecar.exists()) {
        final raw = await sidecar.readAsString();
        if (raw.trim().isNotEmpty) {
          final isSynced = RegExp(r'\[\d{1,2}:\d{2}').hasMatch(raw);
          return LyricsDocument(
            trackSourceKey: trackSourceKey,
            sourceName: 'Sidecar .lrc',
            syncedLrc: isSynced ? raw : null,
            plainLyrics: isSynced ? null : raw,
            fetchedAtMs: now,
            updatedAtMs: now,
          );
        }
      }
    }

    // 2. Read header window (up to 512 KB) to inspect embedded tags safely.
    const maxBytes = 512 * 1024;
    final builder = BytesBuilder(copy: false);
    await for (final chunk in audioFile.openRead(0, maxBytes)) {
      builder.add(chunk);
    }
    final text = extractEmbeddedLyricsBytes(builder.takeBytes());
    if (text == null || text.trim().isEmpty) {
      return null;
    }
    final isSynced = RegExp(r'\[\d{1,2}:\d{2}').hasMatch(text);
    return LyricsDocument(
      trackSourceKey: trackSourceKey,
      sourceName: 'Embedded tag',
      syncedLrc: isSynced ? text : null,
      plainLyrics: isSynced ? null : text,
      fetchedAtMs: now,
      updatedAtMs: now,
    );
  } on Object {
    return null;
  }
}

/// Pure parser usable by unit tests for FLAC, OGG/Opus, ID3v2, and MP4/M4A.
String? extractEmbeddedLyricsBytes(Uint8List bytes) {
  if (bytes.length < 12) {
    return null;
  }
  if (bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) {
    return _extractId3v2Uslt(bytes);
  }
  if (bytes[0] == 0x66 &&
      bytes[1] == 0x4C &&
      bytes[2] == 0x61 &&
      bytes[3] == 0x43) {
    return _extractFlacLyrics(bytes);
  }
  if (bytes[0] == 0x4F &&
      bytes[1] == 0x67 &&
      bytes[2] == 0x67 &&
      bytes[3] == 0x53) {
    return _extractOggLyrics(bytes);
  }
  // MP4/M4A `ftyp` or `moov` signature.
  if (bytes.length >= 16 &&
      bytes[4] == 0x66 &&
      bytes[5] == 0x74 &&
      bytes[6] == 0x79 &&
      bytes[7] == 0x70) {
    return _extractMp4Lyrics(bytes);
  }
  return null;
}

String? _extractId3v2Uslt(Uint8List bytes) {
  final major = bytes[3];
  if (major != 3 && major != 4) {
    return null;
  }
  final flags = bytes[5];
  final tagSize = _synchsafe(bytes, 6);
  final end = math.min(bytes.length, 10 + tagSize);
  var pos = 10;
  if ((flags & 0x40) != 0 && pos + 4 <= end) {
    final extSize = major == 4 ? _synchsafe(bytes, pos) : _u32BE(bytes, pos);
    pos += major == 4 ? extSize : extSize + 4;
  }
  while (pos + 10 <= end) {
    final id = latin1.decode(bytes.sublist(pos, pos + 4));
    if (id == '\x00\x00\x00\x00') break;
    final size =
        major == 4 ? _synchsafe(bytes, pos + 4) : _u32BE(bytes, pos + 4);
    pos += 10;
    if (size <= 0 || pos + size > end) break;
    if (id == 'USLT' && size > 5) {
      final encoding = bytes[pos];
      // Skip 1-byte encoding + 3-byte ISO language code.
      final payload = bytes.sublist(pos + 4, pos + size);
      final text = _afterDescriptor(encoding, payload);
      if (text != null && text.trim().isNotEmpty) {
        return text;
      }
    }
    pos += size;
  }
  return null;
}

String? _afterDescriptor(int encoding, Uint8List payload) {
  if (encoding == 1 || encoding == 2) {
    for (var i = 0; i + 1 < payload.length; i += 2) {
      if (payload[i] == 0 && payload[i + 1] == 0) {
        return _decodeUtf16(payload.sublist(i + 2), bigEndian: encoding == 2);
      }
    }
    return null;
  }
  final sep = payload.indexOf(0);
  if (sep < 0) return null;
  final body = payload.sublist(sep + 1);
  return encoding == 3
      ? utf8.decode(body, allowMalformed: true)
      : latin1.decode(body);
}

String? _extractFlacLyrics(Uint8List bytes) {
  var offset = 4;
  while (offset + 4 <= bytes.length) {
    final header = bytes[offset];
    final isLast = (header & 0x80) != 0;
    final type = header & 0x7F;
    final length = (bytes[offset + 1] << 16) |
        (bytes[offset + 2] << 8) |
        bytes[offset + 3];
    offset += 4;
    if (offset + length > bytes.length) break;
    if (type == 4) {
      return _readVorbisLyrics(bytes, offset, length);
    }
    offset += length;
    if (isLast) break;
  }
  return null;
}

String? _extractOggLyrics(Uint8List bytes) {
  const opusSig = <int>[0x4F, 0x70, 0x75, 0x73, 0x54, 0x61, 0x67, 0x73];
  const vorbisSig = <int>[0x03, 0x76, 0x6F, 0x72, 0x62, 0x69, 0x73];
  final opusIdx = _indexOf(bytes, opusSig);
  if (opusIdx >= 0) {
    final start = opusIdx + opusSig.length;
    return _readVorbisLyrics(bytes, start, bytes.length - start);
  }
  final vorbisIdx = _indexOf(bytes, vorbisSig);
  if (vorbisIdx >= 0) {
    final start = vorbisIdx + vorbisSig.length;
    return _readVorbisLyrics(bytes, start, bytes.length - start);
  }
  return null;
}

String? _readVorbisLyrics(Uint8List bytes, int start, int length) {
  final end = math.min(bytes.length, start + length);
  var pos = start;
  if (pos + 4 > end) return null;
  pos += 4 + _u32LE(bytes, pos);
  if (pos + 4 > end) return null;
  final count = _u32LE(bytes, pos);
  pos += 4;
  String? fallback;
  for (var i = 0; i < count && i < 256; i++) {
    if (pos + 4 > end) break;
    final len = _u32LE(bytes, pos);
    pos += 4;
    if (len < 0 || pos + len > end) break;
    final entry = utf8.decode(
      bytes.sublist(pos, pos + len),
      allowMalformed: true,
    );
    pos += len;
    final eq = entry.indexOf('=');
    if (eq <= 0) continue;
    final key = entry.substring(0, eq).trim().toUpperCase();
    final value = entry.substring(eq + 1);
    if (key == 'LYRICS' && value.trim().isNotEmpty) {
      return value;
    }
    if (key == 'UNSYNCEDLYRICS' && value.trim().isNotEmpty) {
      fallback ??= value;
    }
  }
  return fallback;
}

String? _extractMp4Lyrics(Uint8List bytes) {
  // Locate ©lyr (0xA9, 'l', 'y', 'r') -> nested `data` atom (text UTF-8).
  const marker = <int>[0xA9, 0x6C, 0x79, 0x72];
  final idx = _indexOf(bytes, marker);
  if (idx < 4) return null;
  final atomStart = idx - 4;
  final atomSize = _u32BE(bytes, atomStart);
  final atomEnd = math.min(bytes.length, atomStart + atomSize);
  var pos = idx + 4;
  while (pos + 16 <= atomEnd) {
    final size = _u32BE(bytes, pos);
    final type = latin1.decode(bytes.sublist(pos + 4, pos + 8));
    if (size < 16 || pos + size > atomEnd) break;
    if (type == 'data') {
      final text = utf8.decode(
        bytes.sublist(pos + 16, pos + size),
        allowMalformed: true,
      );
      if (text.trim().isNotEmpty) return text;
    }
    pos += size;
  }
  return null;
}

String _decodeUtf16(Uint8List bytes, {required bool bigEndian}) {
  var start = 0;
  var be = bigEndian;
  if (bytes.length >= 2) {
    if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
      be = true;
      start = 2;
    } else if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
      be = false;
      start = 2;
    }
  }
  final codes = <int>[];
  for (var i = start; i + 1 < bytes.length; i += 2) {
    final unit = be
        ? (bytes[i] << 8) | bytes[i + 1]
        : bytes[i] | (bytes[i + 1] << 8);
    if (unit == 0) break;
    codes.add(unit);
  }
  return String.fromCharCodes(codes);
}

int _indexOf(Uint8List haystack, List<int> needle) {
  final maxStart = haystack.length - needle.length;
  for (var i = 0; i <= maxStart; i++) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return i;
  }
  return -1;
}

int _u32LE(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

int _u32BE(Uint8List b, int o) =>
    (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

int _synchsafe(Uint8List b, int o) =>
    ((b[o] & 0x7F) << 21) |
    ((b[o + 1] & 0x7F) << 14) |
    ((b[o + 2] & 0x7F) << 7) |
    (b[o + 3] & 0x7F);
