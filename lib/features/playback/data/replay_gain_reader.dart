import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

/// User-selected loudness normalization mode using embedded ReplayGain tags.
enum ReplayGainMode {
  off(label: 'Off', storageValue: 'off'),
  track(label: 'Track', storageValue: 'track'),
  album(label: 'Album', storageValue: 'album');

  const ReplayGainMode({
    required this.label,
    required this.storageValue,
  });

  final String label;
  final String storageValue;

  static ReplayGainMode fromStorage(String? raw) {
    return switch (raw) {
      'track' => ReplayGainMode.track,
      'album' => ReplayGainMode.album,
      _ => ReplayGainMode.off,
    };
  }
}

/// Real ReplayGain values extracted locally from audio file metadata tags.
@immutable
class ReplayGainInfo {
  const ReplayGainInfo({
    this.trackGainDb,
    this.trackPeak,
    this.albumGainDb,
    this.albumPeak,
  });

  final double? trackGainDb;
  final double? trackPeak;
  final double? albumGainDb;
  final double? albumPeak;

  bool get isEmpty => trackGainDb == null && albumGainDb == null;

  /// Computes a safe linear volume multiplier clamped to `[0.1, 1.0]` with
  /// peak limiting so output never clips above `1.0`.
  double computeVolume(ReplayGainMode mode) {
    if (mode == ReplayGainMode.off) {
      return 1.0;
    }
    final (double? gainDb, double? peak) = switch (mode) {
      ReplayGainMode.track => (
          trackGainDb ?? albumGainDb,
          trackPeak ?? albumPeak,
        ),
      ReplayGainMode.album => (
          albumGainDb ?? trackGainDb,
          albumPeak ?? trackPeak,
        ),
      ReplayGainMode.off => (null, null),
    };
    return computeReplayGainVolume(gainDb: gainDb, peak: peak);
  }
}

/// Pure helper converting ReplayGain dB + optional peak into safe `[0.1, 1.0]`.
double computeReplayGainVolume({
  double? gainDb,
  double? peak,
}) {
  if (gainDb == null || !gainDb.isFinite) {
    return 1.0;
  }
  final clampedDb = gainDb.clamp(-24.0, 12.0);
  var linear = math.pow(10.0, clampedDb / 20.0).toDouble();
  if (peak != null && peak.isFinite && peak > 0) {
    final maxNoClip = 1.0 / peak;
    if (linear > maxNoClip) {
      linear = maxNoClip;
    }
  }
  return linear.clamp(0.1, 1.0);
}

final Map<String, ReplayGainInfo> _rgCache = <String, ReplayGainInfo>{};

/// Reads real embedded ReplayGain tags from local FLAC, OGG/Opus, or MP3 files
/// without third-party dependencies or network requests.
Future<ReplayGainInfo> readReplayGainFromFile(String? filePath) async {
  if (filePath == null || filePath.trim().isEmpty) {
    return const ReplayGainInfo();
  }
  final cached = _rgCache[filePath];
  if (cached != null) {
    return cached;
  }
  try {
    final file = File(filePath);
    if (!await file.exists()) {
      return const ReplayGainInfo();
    }
    // Read header window only (up to 256 KB) to avoid loading audio frames.
    const maxHeaderBytes = 256 * 1024;
    final builder = BytesBuilder(copy: false);
    await for (final chunk in file.openRead(0, maxHeaderBytes)) {
      builder.add(chunk);
    }
    final bytes = builder.takeBytes();
    final info = parseReplayGainBytes(bytes);
    if (_rgCache.length >= 128) {
      _rgCache.remove(_rgCache.keys.first);
    }
    _rgCache[filePath] = info;
    return info;
  } on Object {
    return const ReplayGainInfo();
  }
}

/// Pure parser usable by unit tests across FLAC, OGG/Opus, and ID3v2 MP3 tags.
ReplayGainInfo parseReplayGainBytes(Uint8List bytes) {
  if (bytes.length < 12) {
    return const ReplayGainInfo();
  }
  final tags = <String, String>{};
  if (bytes[0] == 0x66 &&
      bytes[1] == 0x4C &&
      bytes[2] == 0x61 &&
      bytes[3] == 0x43) {
    _parseFlacVorbisComments(bytes, tags);
  } else if (bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) {
    _parseId3v2ReplayGain(bytes, tags);
  } else if (bytes[0] == 0x4F &&
      bytes[1] == 0x67 &&
      bytes[2] == 0x67 &&
      bytes[3] == 0x53) {
    _parseOggVorbisComments(bytes, tags);
  }
  if (tags.isEmpty) {
    return const ReplayGainInfo();
  }
  return ReplayGainInfo(
    trackGainDb: _parseDb(tags['REPLAYGAIN_TRACK_GAIN']),
    trackPeak: _parseDouble(tags['REPLAYGAIN_TRACK_PEAK']),
    albumGainDb: _parseDb(tags['REPLAYGAIN_ALBUM_GAIN']),
    albumPeak: _parseDouble(tags['REPLAYGAIN_ALBUM_PEAK']),
  );
}

void _parseFlacVorbisComments(Uint8List bytes, Map<String, String> out) {
  var offset = 4;
  while (offset + 4 <= bytes.length) {
    final header = bytes[offset];
    final isLast = (header & 0x80) != 0;
    final type = header & 0x7F;
    final length = (bytes[offset + 1] << 16) |
        (bytes[offset + 2] << 8) |
        bytes[offset + 3];
    offset += 4;
    if (offset + length > bytes.length) {
      break;
    }
    if (type == 4) {
      _readVorbisCommentBlock(bytes, offset, length, out);
      break;
    }
    offset += length;
    if (isLast) {
      break;
    }
  }
}

void _parseOggVorbisComments(Uint8List bytes, Map<String, String> out) {
  // Locate "OpusTags" or Vorbis comment packet signature "\x03vorbis".
  final opusSig = <int>[0x4F, 0x70, 0x75, 0x73, 0x54, 0x61, 0x67, 0x73];
  final vorbisSig = <int>[0x03, 0x76, 0x6F, 0x72, 0x62, 0x69, 0x73];
  final opusIdx = _indexOf(bytes, opusSig);
  if (opusIdx >= 0) {
    final start = opusIdx + opusSig.length;
    _readVorbisCommentBlock(bytes, start, bytes.length - start, out);
    return;
  }
  final vorbisIdx = _indexOf(bytes, vorbisSig);
  if (vorbisIdx >= 0) {
    final start = vorbisIdx + vorbisSig.length;
    _readVorbisCommentBlock(bytes, start, bytes.length - start, out);
  }
}

void _readVorbisCommentBlock(
  Uint8List bytes,
  int start,
  int length,
  Map<String, String> out,
) {
  final end = math.min(bytes.length, start + length);
  var pos = start;
  if (pos + 4 > end) return;
  final vendorLen = _readUint32LE(bytes, pos);
  pos += 4 + vendorLen;
  if (pos + 4 > end) return;
  final commentCount = _readUint32LE(bytes, pos);
  pos += 4;
  for (var i = 0; i < commentCount && i < 256; i++) {
    if (pos + 4 > end) break;
    final len = _readUint32LE(bytes, pos);
    pos += 4;
    if (len < 0 || pos + len > end) break;
    final entry = utf8.decode(
      bytes.sublist(pos, pos + len),
      allowMalformed: true,
    );
    pos += len;
    final eq = entry.indexOf('=');
    if (eq > 0) {
      final key = entry.substring(0, eq).trim().toUpperCase();
      if (key.startsWith('REPLAYGAIN_')) {
        out[key] = entry.substring(eq + 1).trim();
      }
    }
  }
}

void _parseId3v2ReplayGain(Uint8List bytes, Map<String, String> out) {
  final versionMajor = bytes[3];
  if (versionMajor != 3 && versionMajor != 4) {
    return;
  }
  final flags = bytes[5];
  final tagSize = _readSynchsafeInt(bytes, 6);
  final end = math.min(bytes.length, 10 + tagSize);
  var pos = 10;
  if ((flags & 0x40) != 0 && pos + 4 <= end) {
    final extSize = versionMajor == 4
        ? _readSynchsafeInt(bytes, pos)
        : _readUint32BE(bytes, pos);
    pos += versionMajor == 4 ? extSize : extSize + 4;
  }
  while (pos + 10 <= end) {
    final frameId = latin1.decode(bytes.sublist(pos, pos + 4));
    if (frameId == '\x00\x00\x00\x00') {
      break;
    }
    final frameSize = versionMajor == 4
        ? _readSynchsafeInt(bytes, pos + 4)
        : _readUint32BE(bytes, pos + 4);
    pos += 10;
    if (frameSize <= 0 || pos + frameSize > end) {
      break;
    }
    if (frameId == 'TXXX' && frameSize > 2) {
      final encoding = bytes[pos];
      final payload = bytes.sublist(pos + 1, pos + frameSize);
      final decoded = _decodeId3TextPair(encoding, payload);
      if (decoded != null) {
        final key = decoded.$1.trim().toUpperCase();
        if (key.startsWith('REPLAYGAIN_')) {
          out[key] = decoded.$2.trim();
        }
      }
    }
    pos += frameSize;
  }
}

(String, String)? _decodeId3TextPair(int encoding, Uint8List payload) {
  try {
    if (encoding == 1 || encoding == 2) {
      // UTF-16: find double-null separator on 2-byte boundary.
      var sep = -1;
      for (var i = 0; i + 1 < payload.length; i += 2) {
        if (payload[i] == 0 && payload[i + 1] == 0) {
          sep = i;
          break;
        }
      }
      if (sep < 0) return null;
      return (
        _decodeUtf16(payload.sublist(0, sep), bigEndian: encoding == 2),
        _decodeUtf16(payload.sublist(sep + 2), bigEndian: encoding == 2),
      );
    }
    final sep = payload.indexOf(0);
    if (sep < 0) return null;
    final keyBytes = payload.sublist(0, sep);
    final valBytes = payload.sublist(sep + 1);
    if (encoding == 3) {
      return (
        utf8.decode(keyBytes, allowMalformed: true),
        utf8.decode(valBytes, allowMalformed: true),
      );
    }
    return (latin1.decode(keyBytes), latin1.decode(valBytes));
  } on Object {
    return null;
  }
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

int _readUint32LE(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

int _readUint32BE(Uint8List b, int o) =>
    (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

int _readSynchsafeInt(Uint8List b, int o) =>
    ((b[o] & 0x7F) << 21) |
    ((b[o + 1] & 0x7F) << 14) |
    ((b[o + 2] & 0x7F) << 7) |
    (b[o + 3] & 0x7F);

double? _parseDb(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final cleaned = raw.replaceAll(RegExp(r'\s*dB$', caseSensitive: false), '');
  return double.tryParse(cleaned.trim());
}

double? _parseDouble(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  return double.tryParse(raw.trim());
}
