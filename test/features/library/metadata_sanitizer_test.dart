import 'package:flutter_test/flutter_test.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/library/domain/metadata_sanitizer.dart';

void main() {
  group('MetadataSanitizer', () {
    test('falls back safely on missing, placeholder, and malformed tags', () {
      const inventory = RawAudioInventoryItem(
        mediaStoreId: 42,
        contentUri: 'content://media/external/audio/media/42',
        filePath: '/storage/emulated/0/Music/03_Midnight_Tape.flac',
        folderPath: '/storage/emulated/0/Music/',
        title: '<unknown>',
        artist: '  ',
        album: 'unknown',
        durationMs: -100,
        trackNumber: 2007,
        genre: '\u0000\uFFFD',
        dateAddedMs: -1,
        dateModifiedMs: 1700000000000,
        fileSizeBytes: 1024,
      );

      const extracted = ExtractedAudioMetadata(
        filePath: '/storage/emulated/0/Music/03_Midnight_Tape.flac',
        title: '   ',
        artist: '<unknown>',
        album: null,
        durationMs: 0,
        trackNumber: 0,
        genre: 'null',
        artworkPath: '   ',
      );

      final track = MetadataSanitizer.buildTrack(
        inventory: inventory,
        extracted: extracted,
      );

      expect(track.title, '03_Midnight_Tape');
      expect(track.artist, MetadataSanitizer.fallbackArtist);
      expect(track.album, MetadataSanitizer.fallbackAlbum);
      expect(track.duration, Duration.zero);
      expect(track.trackNumber, 7);
      expect(track.genre, isNull);
      expect(track.artworkPath, isNull);
      expect(track.folderPath, '/storage/emulated/0/Music');
      expect(track.dateAddedMs, 0);
    });

    test('prefers clean extracted tags and handles path exclusions', () {
      const inventory = RawAudioInventoryItem(
        mediaStoreId: 9,
        contentUri: 'content://media/external/audio/media/9',
        filePath: '/storage/emulated/0/Music/LP/track.mp3',
        folderPath: '/storage/emulated/0/Music/LP',
        title: 'Raw MediaStore Title',
        artist: 'Raw Artist',
        album: 'Raw Album',
        durationMs: 185000,
        trackNumber: 1002,
        genre: null,
        dateAddedMs: 1000,
        dateModifiedMs: 2000,
        fileSizeBytes: 4096,
      );

      const extracted = ExtractedAudioMetadata(
        filePath: '/storage/emulated/0/Music/LP/track.mp3',
        title: 'Extracted Title',
        artist: 'Extracted Artist',
        album: 'Extracted Album',
        durationMs: 186500,
        trackNumber: 4,
        genre: 'Jazz',
        artworkPath: '/cache/art_9.jpg',
      );

      final track = MetadataSanitizer.buildTrack(
        inventory: inventory,
        extracted: extracted,
        isLiked: true,
      );

      expect(track.title, 'Extracted Title');
      expect(track.artist, 'Extracted Artist');
      expect(track.album, 'Extracted Album');
      expect(track.duration, const Duration(milliseconds: 186500));
      expect(track.trackNumber, 4);
      expect(track.genre, 'Jazz');
      expect(track.artworkPath, '/cache/art_9.jpg');
      expect(track.isLiked, isTrue);

      const excluded = <String>{'/storage/emulated/0/Recordings'};
      expect(
        MetadataSanitizer.isPathExcluded(
          '/storage/emulated/0/Recordings',
          excluded,
        ),
        isTrue,
      );
      expect(
        MetadataSanitizer.isPathExcluded(
          '/storage/emulated/0/Recordings/2026',
          excluded,
        ),
        isTrue,
      );
      expect(
        MetadataSanitizer.isPathExcluded(
          '/storage/emulated/0/Recordings2',
          excluded,
        ),
        isFalse,
      );
    });
  });
}
