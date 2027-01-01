import 'package:path/path.dart' as p;
import 'package:vynl/features/library/domain/library_models.dart';

/// Pure-Dart encoder/decoder for standard `#EXTM3U` / `.m3u8` playlists.
abstract final class M3uCodec {
  static String encode(List<LibraryTrack> tracks) {
    final buffer = StringBuffer('#EXTM3U\n');
    for (final track in tracks) {
      final seconds = track.duration.inSeconds;
      final label = track.artist.isNotEmpty
          ? '${track.artist} - ${track.title}'
          : track.title;
      buffer.writeln('#EXTINF:$seconds,$label');
      buffer.writeln(track.filePath);
    }
    return buffer.toString();
  }

  /// Parses playlist entries (ignoring comments/directives) and matches them
  /// to indexed local tracks by exact path, suffix, or normalized filename.
  static List<LibraryTrack> decodeAndMatch(
    String rawContent,
    List<LibraryTrack> libraryTracks,
  ) {
    final byExact = <String, LibraryTrack>{};
    final byBasename = <String, LibraryTrack>{};
    for (final track in libraryTracks) {
      final norm = _normPath(track.filePath);
      byExact[norm] = track;
      byBasename.putIfAbsent(p.basename(norm), () => track);
    }

    final matched = <LibraryTrack>[];
    final seen = <String>{};
    for (final rawLine in rawContent.split(RegExp(r'\r?\n'))) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) {
        continue;
      }
      final norm = _normPath(trimmed);
      final hit = byExact[norm] ?? byBasename[p.basename(norm)];
      if (hit != null && seen.add(hit.sourceKey)) {
        matched.add(hit);
      }
    }
    return matched;
  }

  static String _normPath(String raw) {
    return raw.replaceAll('\\', '/').trim().toLowerCase();
  }
}
