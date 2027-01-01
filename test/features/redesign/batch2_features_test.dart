import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vynl/core/diagnostics/local_log.dart';
import 'package:vynl/features/effects/data/autoeq_parser.dart';
import 'package:vynl/features/library/data/library_database.dart';
import 'package:vynl/features/library/data/track_annotations_repository.dart';
import 'package:vynl/features/library/domain/library_models.dart';
import 'package:vynl/features/playlists/domain/custom_smart_rules.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  test('AutoEq parser parses EqualizerAPO and GraphicEQ profiles', () {
    const apo = '''
Preamp: -4.5 dB
Filter 1: ON PK Fc 62 Hz Gain 3.5 dB Q 1.41
Filter 2: ON PK Fc 1000 Hz Gain -2.0 dB Q 2.0
''';
    final parsedApo = parseAutoEqText(apo, fallbackName: 'HD600');
    expect(parsedApo, isNotNull);
    expect(parsedApo!.preampDb, closeTo(-4.5, 0.001));
    expect(parsedApo.bandGainsDb[1], closeTo(3.5, 0.001)); // 62 Hz
    expect(parsedApo.bandGainsDb[5], closeTo(-2.0, 0.001)); // 1000 Hz

    const graphic = 'GraphicEQ: 31 2.0; 1000 -1.5; 16000 1.0';
    final parsedGraphic = parseAutoEqText(graphic);
    expect(parsedGraphic, isNotNull);
    expect(parsedGraphic!.bandGainsDb[0], closeTo(2.0, 0.001));
    expect(parsedGraphic.bandGainsDb[9], closeTo(1.0, 0.001));
  });

  test('SQLite v8 annotations and CustomSmartRule filter tracks accurately',
      () async {
    final db = await LibraryDatabase.openInMemory();
    addTearDown(db.close);
    final repo = TrackAnnotationsRepository(db);

    await repo.upsert(
      trackSourceKey: 'k1',
      rating: 5,
      notes: 'Great mastering',
      tags: '#late-night #jazz',
    );
    final loaded = await repo.getForTrack('k1');
    expect(loaded.rating, 5);
    expect(loaded.tags, contains('#jazz'));
    final all = await repo.loadAll();

    const t1 = LibraryTrack(
      sourceKey: 'k1',
      contentUri: 'content://1',
      filePath: '/music/night.flac',
      folderPath: '/music',
      title: 'Night',
      artist: 'A',
      album: 'B',
      genre: 'Jazz',
      duration: Duration(minutes: 7),
      dateAddedMs: 0,
      dateModifiedMs: 0,
      fileSizeBytes: 1000,
    );
    const t2 = LibraryTrack(
      sourceKey: 'k2',
      contentUri: 'content://2',
      filePath: '/music/pop.mp3',
      folderPath: '/music',
      title: 'Pop',
      artist: 'C',
      album: 'D',
      genre: 'Pop',
      duration: Duration(minutes: 3),
      dateAddedMs: 0,
      dateModifiedMs: 0,
      fileSizeBytes: 500,
    );

    const rule = CustomSmartRule(
      id: 'r1',
      name: 'Hi-Res Jazz',
      minRating: 4,
      genreContains: 'jazz',
      tagContains: 'late-night',
      format: 'lossless',
      minDurationMin: 6,
    );
    final matched = rule.evaluate(const <LibraryTrack>[t1, t2], all);
    expect(matched.map((t) => t.sourceKey), <String>['k1']);
  });

  test('VynlLocalLog keeps bounded local ring buffer', () {
    VynlLocalLog.clear();
    for (var i = 0; i < 120; i++) {
      VynlLocalLog.record('TEST', 'Event $i');
    }
    expect(VynlLocalLog.entries.length, 100);
    expect(VynlLocalLog.entries.last, contains('Event 119'));
    VynlLocalLog.clear();
    expect(VynlLocalLog.entries, isEmpty);
  });
}
