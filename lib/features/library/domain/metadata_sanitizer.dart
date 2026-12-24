import 'package:path/path.dart' as p;
import 'package:vynl/features/library/domain/library_models.dart';

/// Normalizes missing, malformed, and placeholder audio metadata safely.
abstract final class MetadataSanitizer {
  static const String fallbackTitle = 'Untitled Track';
  static const String fallbackArtist = 'Unknown Artist';
  static const String fallbackAlbum = 'Unknown Album';

  static LibraryTrack buildTrack({
    required RawAudioInventoryItem inventory,
    ExtractedAudioMetadata? extracted,
    bool isLiked = false,
  }) {
    final normalizedFilePath = normalizePath(inventory.filePath);
    final normalizedFolder = normalizeFolderPath(inventory.folderPath);

    final title = _pickTitle(
      primary: extracted?.title,
      secondary: inventory.title,
      filePath: normalizedFilePath,
    );
    final artist = _pickTag(
      primary: extracted?.artist,
      secondary: inventory.artist,
      fallback: fallbackArtist,
    );
    final album = _pickTag(
      primary: extracted?.album,
      secondary: inventory.album,
      fallback: fallbackAlbum,
    );
    final genre = _pickOptionalTag(
      primary: extracted?.genre,
      secondary: inventory.genre,
    );
    final durationMs = _pickDurationMs(
      extracted?.durationMs,
      inventory.durationMs,
    );
    final trackNumber = _pickTrackNumber(
      extracted?.trackNumber,
      inventory.trackNumber,
    );
    final artworkPath = _cleanOptionalPath(extracted?.artworkPath);

    return LibraryTrack(
      sourceKey: normalizedFilePath,
      mediaStoreId: inventory.mediaStoreId,
      contentUri: inventory.contentUri,
      filePath: normalizedFilePath,
      folderPath: normalizedFolder,
      title: title,
      artist: artist,
      album: album,
      duration: Duration(milliseconds: durationMs),
      trackNumber: trackNumber,
      genre: genre,
      artworkPath: artworkPath,
      dateAddedMs: inventory.dateAddedMs > 0 ? inventory.dateAddedMs : 0,
      dateModifiedMs:
          inventory.dateModifiedMs > 0 ? inventory.dateModifiedMs : 0,
      fileSizeBytes: inventory.fileSizeBytes > 0 ? inventory.fileSizeBytes : 0,
      isLiked: isLiked,
    );
  }

  static String normalizePath(String rawPath) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    return trimmed;
  }

  static String normalizeFolderPath(String rawFolder) {
    var trimmed = rawFolder.trim();
    if (trimmed.isEmpty) {
      return '/';
    }
    while (trimmed.length > 1 && trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static String folderDisplayName(String folderPath) {
    final normalized = normalizeFolderPath(folderPath);
    if (normalized == '/') {
      return 'Root';
    }
    return p.basename(normalized);
  }

  static bool isPathExcluded(
    String folderPath,
    Set<String> excludedFolders,
  ) {
    if (excludedFolders.isEmpty) {
      return false;
    }
    final normalized = normalizeFolderPath(folderPath);
    for (final excludedRaw in excludedFolders) {
      final excluded = normalizeFolderPath(excludedRaw);
      if (excluded == '/') {
        return true;
      }
      if (normalized == excluded || normalized.startsWith('$excluded/')) {
        return true;
      }
    }
    return false;
  }

  static String albumGroupKey(String album, String artist) {
    return '${album.trim().toLowerCase()}::${artist.trim().toLowerCase()}';
  }

  static String _pickTitle({
    required String? primary,
    required String? secondary,
    required String filePath,
  }) {
    final cleanPrimary = _cleanRawTag(primary);
    if (cleanPrimary != null) {
      return cleanPrimary;
    }
    final cleanSecondary = _cleanRawTag(secondary);
    if (cleanSecondary != null) {
      return cleanSecondary;
    }

    if (filePath.isNotEmpty) {
      final base = p.basenameWithoutExtension(filePath).trim();
      final sanitized = _stripControlChars(base).trim();
      if (sanitized.isNotEmpty) {
        return sanitized;
      }
    }
    return fallbackTitle;
  }

  static String _pickTag({
    required String? primary,
    required String? secondary,
    required String fallback,
  }) {
    final cleanPrimary = _cleanRawTag(primary);
    if (cleanPrimary != null) {
      return cleanPrimary;
    }
    final cleanSecondary = _cleanRawTag(secondary);
    if (cleanSecondary != null) {
      return cleanSecondary;
    }
    return fallback;
  }

  static String? _pickOptionalTag({
    required String? primary,
    required String? secondary,
  }) {
    return _cleanRawTag(primary) ?? _cleanRawTag(secondary);
  }

  static int _pickDurationMs(int? primary, int? secondary) {
    if (primary != null && primary > 0) {
      return primary;
    }
    if (secondary != null && secondary > 0) {
      return secondary;
    }
    return 0;
  }

  static int? _pickTrackNumber(int? primary, int? secondary) {
    final candidate = (primary != null && primary > 0) ? primary : secondary;
    if (candidate == null || candidate <= 0) {
      return null;
    }
    final normalized = candidate >= 1000 ? candidate % 1000 : candidate;
    return normalized > 0 ? normalized : null;
  }

  static String? _cleanRawTag(String? raw) {
    if (raw == null) {
      return null;
    }
    final stripped = _stripControlChars(raw).trim();
    if (stripped.isEmpty) {
      return null;
    }
    final lower = stripped.toLowerCase();
    if (lower == '<unknown>' ||
        lower == 'unknown' ||
        lower == 'null' ||
        lower == 'n/a') {
      return null;
    }
    return stripped;
  }

  static String? _cleanOptionalPath(String? raw) {
    if (raw == null) {
      return null;
    }
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String _stripControlChars(String input) {
    final buffer = StringBuffer();
    for (final codeUnit in input.codeUnits) {
      if (codeUnit >= 0x20 && codeUnit != 0x7F && codeUnit != 0xFFFD) {
        buffer.writeCharCode(codeUnit);
      }
    }
    return buffer.toString();
  }
}
