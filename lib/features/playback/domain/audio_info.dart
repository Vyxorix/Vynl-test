import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Genuine technical audio metadata extracted lazily from the local file.
@immutable
class AudioTechnicalInfo {
  const AudioTechnicalInfo({
    this.mimeType,
    this.bitrateBps,
    this.sampleRateHz,
    this.bitsPerSample,
    this.channelCount,
    this.fileSizeBytes,
    this.filePath,
  });

  final String? mimeType;
  final int? bitrateBps;
  final int? sampleRateHz;
  final int? bitsPerSample;
  final int? channelCount;
  final int? fileSizeBytes;
  final String? filePath;

  String? get codecLabel {
    final path = filePath?.toLowerCase() ?? '';
    final mime = mimeType?.toLowerCase() ?? '';
    if (mime.contains('flac') || path.endsWith('.flac')) {
      return 'FLAC';
    }
    if (mime.contains('opus') || path.endsWith('.opus')) {
      return 'OPUS';
    }
    if (mime.contains('vorbis') ||
        mime.contains('ogg') ||
        path.endsWith('.ogg')) {
      return 'OGG';
    }
    if (mime.contains('wav') || mime.contains('pcm') || path.endsWith('.wav')) {
      return 'WAV';
    }
    if (mime.contains('alac') || path.endsWith('.alac')) {
      return 'ALAC';
    }
    if (mime.contains('mp4') || mime.contains('aac') || path.endsWith('.m4a')) {
      return 'AAC';
    }
    if (mime.contains('mpeg') || path.endsWith('.mp3')) {
      return 'MP3';
    }
    if (path.contains('.')) {
      return path.split('.').last.toUpperCase();
    }
    return null;
  }

  /// Compact badge text shown under the Full Player artist when real tags exist.
  String? get compactBadge {
    final parts = <String>[];
    final codec = codecLabel;
    if (codec != null && codec.isNotEmpty) {
      parts.add(codec);
    }
    final bits = bitsPerSample;
    if (bits != null && bits > 0) {
      parts.add('$bits-bit');
    }
    final sr = sampleRateHz;
    if (sr != null && sr > 0) {
      final khz = sr / 1000.0;
      final label = khz == khz.roundToDouble()
          ? '${khz.round()} kHz'
          : '${khz.toStringAsFixed(1)} kHz';
      parts.add(label);
    } else {
      final br = bitrateBps;
      if (br != null && br > 0) {
        parts.add('${(br / 1000).round()} kbps');
      }
    }
    return parts.isEmpty ? null : parts.join(' · ');
  }

  String? get formattedBitrate {
    final br = bitrateBps;
    if (br == null || br <= 0) {
      return null;
    }
    return '${(br / 1000).round()} kbps';
  }

  String? get formattedChannels {
    return switch (channelCount) {
      1 => 'Mono (1 ch)',
      2 => 'Stereo (2 ch)',
      final int n when n > 2 => '$n channels',
      _ => null,
    };
  }

  static AudioTechnicalInfo? fromMap(Map<Object?, Object?>? raw) {
    if (raw == null) {
      return null;
    }
    return AudioTechnicalInfo(
      mimeType: raw['mimeType'] as String?,
      bitrateBps: (raw['bitrateBps'] as num?)?.toInt(),
      sampleRateHz: (raw['sampleRateHz'] as num?)?.toInt(),
      bitsPerSample: (raw['bitsPerSample'] as num?)?.toInt(),
      channelCount: (raw['channelCount'] as num?)?.toInt(),
      fileSizeBytes: (raw['fileSizeBytes'] as num?)?.toInt(),
      filePath: raw['filePath'] as String?,
    );
  }
}

const MethodChannel _audioInfoChannel =
    MethodChannel('com.vyxorix.vynl/local_audio');

/// Fetches and caches real technical audio info on demand per track.
final audioTechnicalInfoProvider = FutureProvider.family<AudioTechnicalInfo?,
    ({String id, String? contentUri, String? filePath})>(
  (ref, key) async {
    try {
      final map = await _audioInfoChannel.invokeMapMethod<Object?, Object?>(
        'getAudioInfo',
        <String, Object?>{
          'contentUri': key.contentUri,
          'filePath': key.filePath,
        },
      );
      return AudioTechnicalInfo.fromMap(map);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  },
);
