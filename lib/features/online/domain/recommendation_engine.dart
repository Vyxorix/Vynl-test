import 'package:vynl/features/online/domain/online_models.dart';

/// Broad script/language bucket detected strictly on-device from track title
/// and artist metadata (zero network calls).
enum TrackLanguageBucket {
  english,
  hindiIndic,
  arabicUrdu,
  cyrillic,
  cjk,
  korean,
  spanishLatin,
  frenchLatin,
  unknown,
}

/// Pure-Dart language detection and scoring engine for quiet recommendations
/// and seamless auto-play next selection.
abstract final class RecommendationEngine {
  static const Set<String> _romanHindiHints = <String>{
    'tum',
    'meri',
    'mera',
    'tere',
    'teri',
    'pyaar',
    'pyar',
    'ishq',
    'dil',
    'jaan',
    'yaar',
    'zindagi',
    'mohabbat',
    'nahi',
    'kaise',
    'kuch',
    'tujhe',
    'hum',
    'aankhon',
    'khuda',
    'rabba',
    'sajna',
    'mahiyah',
    'soniye',
    'bollywood',
    'punjabi',
    'ghazal',
    'qawwali',
    'nash',
  };

  static const Set<String> _spanishHints = <String>{
    'amor',
    'corazon',
    'noche',
    'vida',
    'siempre',
    'contigo',
    'beso',
    'mujer',
    'baila',
    'solo',
    'reggaeton',
    'corrido',
    'cumbia',
  };

  static const Set<String> _frenchHints = <String>{
    'amour',
    'coeur',
    'nuit',
    'toujours',
    'avec',
    'monde',
    'bonjour',
    'pourquoi',
    'chanson',
    'vie',
    'jamais',
  };

  static const Set<String> _englishHints = <String>{
    'the',
    'you',
    'love',
    'night',
    'heart',
    'life',
    'time',
    'my',
    'your',
    'me',
    'we',
    'dont',
    'never',
    'always',
    'with',
    'down',
    'away',
    'back',
    'stay',
    'eyes',
    'baby',
    'feat',
    'remix',
    'slowed',
    'acoustic',
  };

  /// Detects a coarse language/script bucket from [title] and [artist].
  static TrackLanguageBucket detectLanguage({
    required String title,
    required String artist,
  }) {
    final text = '$title $artist';
    if (text.trim().isEmpty) {
      return TrackLanguageBucket.unknown;
    }

    var latin = 0;
    var indic = 0;
    var arabic = 0;
    var cyrillic = 0;
    var cjk = 0;
    var hangul = 0;

    for (final rune in text.runes) {
      if ((rune >= 0x0900 && rune <= 0x0DFF)) {
        indic++;
      } else if ((rune >= 0x0600 && rune <= 0x06FF) ||
          (rune >= 0x0750 && rune <= 0x077F) ||
          (rune >= 0xFB50 && rune <= 0xFDFF) ||
          (rune >= 0xFE70 && rune <= 0xFEFF)) {
        arabic++;
      } else if (rune >= 0x0400 && rune <= 0x04FF) {
        cyrillic++;
      } else if ((rune >= 0x3040 && rune <= 0x30FF) ||
          (rune >= 0x4E00 && rune <= 0x9FFF)) {
        cjk++;
      } else if (rune >= 0xAC00 && rune <= 0xD7AF) {
        hangul++;
      } else if ((rune >= 0x0041 && rune <= 0x005A) ||
          (rune >= 0x0061 && rune <= 0x007A) ||
          (rune >= 0x00C0 && rune <= 0x024F)) {
        latin++;
      }
    }

    final maxNonLatin = <int>[indic, arabic, cyrillic, cjk, hangul].reduce(
      (a, b) => a > b ? a : b,
    );
    if (maxNonLatin >= 2) {
      if (indic == maxNonLatin) return TrackLanguageBucket.hindiIndic;
      if (arabic == maxNonLatin) return TrackLanguageBucket.arabicUrdu;
      if (cyrillic == maxNonLatin) return TrackLanguageBucket.cyrillic;
      if (hangul == maxNonLatin) return TrackLanguageBucket.korean;
      if (cjk == maxNonLatin) return TrackLanguageBucket.cjk;
    }

    if (latin == 0) {
      return TrackLanguageBucket.unknown;
    }

    final tokens = text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.length >= 2)
        .toList(growable: false);

    var hiScore = 0;
    var esScore = 0;
    var frScore = 0;
    var enScore = 0;
    for (final token in tokens) {
      if (_romanHindiHints.contains(token)) hiScore++;
      if (_spanishHints.contains(token)) esScore++;
      if (_frenchHints.contains(token)) frScore++;
      if (_englishHints.contains(token)) enScore++;
    }

    if (hiScore >= 1 && hiScore >= esScore && hiScore >= frScore) {
      return TrackLanguageBucket.hindiIndic;
    }
    if (esScore >= 2 && esScore >= frScore && esScore > enScore) {
      return TrackLanguageBucket.spanishLatin;
    }
    if (frScore >= 2 && frScore > enScore) {
      return TrackLanguageBucket.frenchLatin;
    }
    return TrackLanguageBucket.english;
  }

  /// Picks the strongest next online track when the queue ends, matching the
  /// current track's language/script, artist affinity, and taste signals while
  /// avoiding repeats and short non-song clips.
  static OnlineTrack? pickAutoPlayNext({
    required String currentId,
    required String currentTitle,
    required String currentArtist,
    required List<OnlineTrack> relatedCandidates,
    required List<OnlineTrack> fallbackCandidates,
    Set<String> recentTrackIds = const <String>{},
    Set<String> likedArtists = const <String>{},
    Set<String> skippedTrackIds = const <String>{},
  }) {
    final targetLang = detectLanguage(
      title: currentTitle,
      artist: currentArtist,
    );
    final normalizedArtist = currentArtist.trim().toLowerCase();
    final likedLower = likedArtists
        .map((a) => a.trim().toLowerCase())
        .where((a) => a.isNotEmpty)
        .toSet();

    final seen = <String>{};
    final pool = <(OnlineTrack, int)>[];
    for (var i = 0; i < relatedCandidates.length; i++) {
      final track = relatedCandidates[i];
      if (track.id == currentId || !seen.add(track.id)) continue;
      final relBonus = (18 - i).clamp(2, 18);
      pool.add((track, relBonus));
    }
    for (final track in fallbackCandidates) {
      if (track.id == currentId || !seen.add(track.id)) continue;
      pool.add((track, 0));
    }
    if (pool.isEmpty) {
      return null;
    }

    var filtered = pool
        .where((entry) => !recentTrackIds.contains(entry.$1.id))
        .toList(growable: false);
    if (filtered.isEmpty) {
      filtered = pool;
    }

    OnlineTrack? best;
    var bestScore = -1 << 20;

    for (final (track, relatedBonus) in filtered) {
      var score = relatedBonus;
      final candLang = detectLanguage(
        title: track.title,
        artist: track.artist,
      );
      if (targetLang != TrackLanguageBucket.unknown) {
        if (candLang == targetLang) {
          score += 45;
        } else if (candLang != TrackLanguageBucket.unknown) {
          score -= 35;
        }
      }

      final candArtist = track.artist.trim().toLowerCase();
      if (normalizedArtist.isNotEmpty &&
          candArtist.isNotEmpty &&
          (candArtist == normalizedArtist ||
              candArtist.contains(normalizedArtist) ||
              normalizedArtist.contains(candArtist))) {
        score += 22;
      } else if (likedLower.any((a) => candArtist.contains(a))) {
        score += 18;
      }

      final secs = track.durationMs ~/ 1000;
      if (secs >= 90 && secs <= 480) {
        score += 12;
      } else if (secs > 0 && secs < 45) {
        score -= 40;
      }

      if (skippedTrackIds.contains(track.id)) {
        score -= 30;
      }

      if (score > bestScore) {
        bestScore = score;
        best = track;
      }
    }

    return best;
  }
}
