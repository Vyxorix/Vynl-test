import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Filter window applied on the on-device Statistics screen.
enum StatsTimeRange {
  thisMonth,
  thisYear,
  allTime;

  String get label => switch (this) {
        StatsTimeRange.thisMonth => 'Month',
        StatsTimeRange.thisYear => 'Year',
        StatsTimeRange.allTime => 'All time',
      };
}

/// Real playback event recorded locally when Private session is off.
@immutable
class ListeningEvent {
  const ListeningEvent({
    required this.sessionId,
    required this.trackSourceKey,
    required this.title,
    required this.artist,
    required this.startedAtMs,
    required this.endedAtMs,
    this.id,
    this.album = '',
    this.genre,
    this.sourceLabel = 'Local',
    this.listenedMs = 0,
    this.trackDurationMs = 0,
    this.wasSkipped = false,
    this.completed = false,
  });

  final int? id;
  final String sessionId;
  final String trackSourceKey;
  final String title;
  final String artist;
  final String album;
  final String? genre;
  final String sourceLabel;
  final int listenedMs;
  final int trackDurationMs;
  final bool wasSkipped;
  final bool completed;
  final int startedAtMs;
  final int endedAtMs;
}

/// Ranked track, artist, album, or genre aggregate.
@immutable
class RankedStatItem {
  const RankedStatItem({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.playCount,
    required this.listenedMs,
    this.skipCount = 0,
  });

  final String key;
  final String title;
  final String subtitle;
  final int playCount;
  final int listenedMs;
  final int skipCount;
}

/// Listening share broken down by track origin label (e.g. `Local`).
@immutable
class SourceStatItem {
  const SourceStatItem({
    required this.sourceLabel,
    required this.playCount,
    required this.listenedMs,
    required this.fraction,
  });

  final String sourceLabel;
  final int playCount;
  final int listenedMs;
  final double fraction;
}

/// Summary of one contiguous listening session.
@immutable
class ListeningSessionSummary {
  const ListeningSessionSummary({
    required this.sessionId,
    required this.startedAtMs,
    required this.endedAtMs,
    required this.totalListenedMs,
    required this.trackCount,
  });

  final String sessionId;
  final int startedAtMs;
  final int endedAtMs;
  final int totalListenedMs;
  final int trackCount;
}

/// Monthly count of tracks and artists heard for the first time in history.
@immutable
class FirstTimeListenBucket {
  const FirstTimeListenBucket({
    required this.yearMonth,
    required this.newTracks,
    required this.newArtists,
    required this.totalPlays,
  });

  final String yearMonth;
  final int newTracks;
  final int newArtists;
  final int totalPlays;
}

/// Single day cell inside the 12-week calendar heatmap.
@immutable
class HeatmapDay {
  const HeatmapDay({
    required this.date,
    required this.listenedMs,
    required this.playCount,
    required this.intensity,
  });

  final DateTime date;
  final int listenedMs;
  final int playCount;

  /// Normalized intensity bucket from `0` (none) to `4` (highest).
  final int intensity;
}

/// Monthly Vynl Recap generated purely from real recorded events.
@immutable
class MonthlyRecap {
  const MonthlyRecap({
    required this.year,
    required this.month,
    required this.totalListenedMs,
    required this.totalPlays,
    required this.uniqueTracks,
    required this.uniqueArtists,
    required this.longestSessionMs,
    required this.skipRate,
    required this.newTracksCount,
    required this.newArtistsCount,
    this.topSong,
    this.topArtist,
    this.topAlbum,
    this.topGenre,
    this.personalityTitle,
    this.personalitySummary,
  });

  final int year;
  final int month;
  final int totalListenedMs;
  final int totalPlays;
  final int uniqueTracks;
  final int uniqueArtists;
  final int longestSessionMs;
  final double skipRate;
  final int newTracksCount;
  final int newArtistsCount;
  final RankedStatItem? topSong;
  final RankedStatItem? topArtist;
  final RankedStatItem? topAlbum;
  final RankedStatItem? topGenre;
  final String? personalityTitle;
  final String? personalitySummary;

  bool get isEmpty => totalPlays == 0;

  String get monthLabel => '${_monthNames[month - 1]} $year';

  static const List<String> _monthNames = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
}

/// Computed snapshot rendered by `StatsScreen`.
@immutable
class StatsSnapshot {
  const StatsSnapshot({
    this.totalListenedMs = 0,
    this.thisMonthListenedMs = 0,
    this.totalPlays = 0,
    this.uniqueTracks = 0,
    this.uniqueArtists = 0,
    this.totalSkips = 0,
    this.skipRate = 0.0,
    this.topSongs = const <RankedStatItem>[],
    this.topArtists = const <RankedStatItem>[],
    this.topAlbums = const <RankedStatItem>[],
    this.topGenres = const <RankedStatItem>[],
    this.mostSkipped = const <RankedStatItem>[],
    this.bySource = const <SourceStatItem>[],
    this.sessions = const <ListeningSessionSummary>[],
    this.firstTimeBuckets = const <FirstTimeListenBucket>[],
    this.heatmapDays = const <HeatmapDay>[],
    this.recentHistory = const <ListeningEvent>[],
    this.currentMonthRecap,
    this.yearlyListenedMs = 0,
    this.personalityTitle,
    this.personalitySummary,
  });

  final int totalListenedMs;
  final int thisMonthListenedMs;
  final int totalPlays;
  final int uniqueTracks;
  final int uniqueArtists;
  final int totalSkips;
  final double skipRate;
  final List<RankedStatItem> topSongs;
  final List<RankedStatItem> topArtists;
  final List<RankedStatItem> topAlbums;
  final List<RankedStatItem> topGenres;
  final List<RankedStatItem> mostSkipped;
  final List<SourceStatItem> bySource;
  final List<ListeningSessionSummary> sessions;
  final List<FirstTimeListenBucket> firstTimeBuckets;
  final List<HeatmapDay> heatmapDays;
  final List<ListeningEvent> recentHistory;
  final MonthlyRecap? currentMonthRecap;
  final int yearlyListenedMs;
  final String? personalityTitle;
  final String? personalitySummary;

  bool get isEmpty => totalPlays == 0;

  int get averageSessionMs {
    if (sessions.isEmpty) {
      return 0;
    }
    final total = sessions.fold<int>(0, (sum, s) => sum + s.totalListenedMs);
    return (total / sessions.length).round();
  }

  int get longestSessionMs {
    var best = 0;
    for (final session in sessions) {
      if (session.totalListenedMs > best) {
        best = session.totalListenedMs;
      }
    }
    return best;
  }
}

/// Strictly on-device listener profile with optional local customization.
@immutable
class LocalProfile {
  const LocalProfile({
    this.displayName = 'Local Listener',
    this.username = '',
    this.avatarPath,
    this.monthlyGoalMinutes,
    this.favoriteArtists = const <String>[],
    this.favoriteGenres = const <String>[],
  });

  final String displayName;
  final String username;
  final String? avatarPath;
  final int? monthlyGoalMinutes;
  final List<String> favoriteArtists;
  final List<String> favoriteGenres;

  static const Object _unset = Object();

  LocalProfile copyWith({
    String? displayName,
    String? username,
    Object? avatarPath = _unset,
    Object? monthlyGoalMinutes = _unset,
    List<String>? favoriteArtists,
    List<String>? favoriteGenres,
  }) {
    return LocalProfile(
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      avatarPath: identical(avatarPath, _unset)
          ? this.avatarPath
          : avatarPath as String?,
      monthlyGoalMinutes: identical(monthlyGoalMinutes, _unset)
          ? this.monthlyGoalMinutes
          : monthlyGoalMinutes as int?,
      favoriteArtists: favoriteArtists ?? this.favoriteArtists,
      favoriteGenres: favoriteGenres ?? this.favoriteGenres,
    );
  }

  String encode() => jsonEncode(<String, Object?>{
        'displayName': displayName,
        'username': username,
        'avatarPath': avatarPath,
        'monthlyGoalMinutes': monthlyGoalMinutes,
        'favoriteArtists': favoriteArtists,
        'favoriteGenres': favoriteGenres,
      });

  static LocalProfile decode(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const LocalProfile();
    }
    try {
      final map = jsonDecode(raw);
      if (map is! Map<Object?, Object?>) {
        return const LocalProfile();
      }
      final name = (map['displayName'] as String?)?.trim();
      final user = (map['username'] as String?)?.trim();
      final avatar = (map['avatarPath'] as String?)?.trim();
      final goal = (map['monthlyGoalMinutes'] as num?)?.toInt();
      final favArtists = map['favoriteArtists'] is List<Object?>
          ? (map['favoriteArtists']! as List<Object?>)
              .whereType<String>()
              .where((s) => s.trim().isNotEmpty)
              .toList(growable: false)
          : const <String>[];
      final favGenres = map['favoriteGenres'] is List<Object?>
          ? (map['favoriteGenres']! as List<Object?>)
              .whereType<String>()
              .where((s) => s.trim().isNotEmpty)
              .toList(growable: false)
          : const <String>[];
      return LocalProfile(
        displayName: name != null && name.isNotEmpty ? name : 'Local Listener',
        username: user ?? '',
        avatarPath: avatar != null && avatar.isNotEmpty ? avatar : null,
        monthlyGoalMinutes: goal != null && goal > 0 ? goal : null,
        favoriteArtists: favArtists,
        favoriteGenres: favGenres,
      );
    } on FormatException {
      return const LocalProfile();
    }
  }
}

/// Pure, deterministic aggregator converting real [ListeningEvent] rows into
/// summaries, rankings, sessions, heatmap cells, and monthly recaps.
abstract final class StatsAggregator {
  static StatsSnapshot compute({
    required List<ListeningEvent> allEvents,
    required StatsTimeRange range,
    DateTime? now,
    int heatmapDayCount = 84,
  }) {
    return _computeInternal(
      allEvents: allEvents,
      range: range,
      now: now,
      heatmapDayCount: heatmapDayCount,
      includeDerived: true,
    );
  }

  static StatsSnapshot _computeInternal({
    required List<ListeningEvent> allEvents,
    required StatsTimeRange range,
    DateTime? now,
    int heatmapDayCount = 84,
    bool includeDerived = true,
  }) {
    final clock = now ?? DateTime.now();
    final monthStart = DateTime(clock.year, clock.month);
    final yearStart = DateTime(clock.year);

    final filtered = allEvents.where((event) {
      final dt = DateTime.fromMillisecondsSinceEpoch(event.startedAtMs);
      return switch (range) {
        StatsTimeRange.thisMonth => !dt.isBefore(monthStart),
        StatsTimeRange.thisYear => !dt.isBefore(yearStart),
        StatsTimeRange.allTime => true,
      };
    }).toList(growable: false);

    final monthEvents = allEvents.where((event) {
      final dt = DateTime.fromMillisecondsSinceEpoch(event.startedAtMs);
      return !dt.isBefore(monthStart);
    }).toList(growable: false);
    final yearEvents = allEvents.where((event) {
      final dt = DateTime.fromMillisecondsSinceEpoch(event.startedAtMs);
      return !dt.isBefore(yearStart);
    }).toList(growable: false);

    final thisMonthMs = monthEvents.fold<int>(0, (s, e) => s + e.listenedMs);
    final yearlyMs = yearEvents.fold<int>(0, (s, e) => s + e.listenedMs);

    // First-time listen buckets computed across full history chronologically.
    final firstTimeBuckets = includeDerived
        ? _computeFirstTimeBuckets(allEvents)
        : const <FirstTimeListenBucket>[];
    final heatmapDays = includeDerived
        ? _computeHeatmap(allEvents, clock, heatmapDayCount)
        : const <HeatmapDay>[];
    final currentMonthRecap = includeDerived
        ? _computeMonthlyRecap(
            allEvents: allEvents,
            year: clock.year,
            month: clock.month,
          )
        : null;

    if (filtered.isEmpty) {
      return StatsSnapshot(
        thisMonthListenedMs: thisMonthMs,
        yearlyListenedMs: yearlyMs,
        firstTimeBuckets: firstTimeBuckets,
        heatmapDays: heatmapDays,
        currentMonthRecap: currentMonthRecap,
      );
    }

    final totalListenedMs = filtered.fold<int>(0, (s, e) => s + e.listenedMs);
    final totalSkips = filtered.where((e) => e.wasSkipped).length;
    final skipRate = totalSkips / filtered.length;

    final songsMap = <String, _MutableRank>{};
    final artistsMap = <String, _MutableRank>{};
    final albumsMap = <String, _MutableRank>{};
    final genresMap = <String, _MutableRank>{};
    final sourceMap = <String, _MutableSource>{};
    final sessionMap = <String, _MutableSession>{};
    final uniqueTracks = <String>{};
    final uniqueArtists = <String>{};

    for (final event in filtered) {
      uniqueTracks.add(event.trackSourceKey);
      if (event.artist.trim().isNotEmpty) {
        uniqueArtists.add(event.artist.trim().toLowerCase());
      }

      final song = songsMap.putIfAbsent(
        event.trackSourceKey,
        () => _MutableRank(event.trackSourceKey, event.title, event.artist),
      );
      song.record(event);

      if (event.artist.trim().isNotEmpty) {
        final key = event.artist.trim().toLowerCase();
        final artist = artistsMap.putIfAbsent(
          key,
          () => _MutableRank(key, event.artist.trim(), 'Artist'),
        );
        artist.record(event);
      }

      if (event.album.trim().isNotEmpty) {
        final key = '${event.album.trim().toLowerCase()}|'
            '${event.artist.trim().toLowerCase()}';
        final album = albumsMap.putIfAbsent(
          key,
          () => _MutableRank(key, event.album.trim(), event.artist.trim()),
        );
        album.record(event);
      }

      final rawGenre = event.genre?.trim() ?? '';
      if (rawGenre.isNotEmpty) {
        final key = rawGenre.toLowerCase();
        final genre = genresMap.putIfAbsent(
          key,
          () => _MutableRank(key, rawGenre, 'Genre'),
        );
        genre.record(event);
      }

      final srcLabel = event.sourceLabel.trim().isNotEmpty
          ? event.sourceLabel.trim()
          : 'Local';
      final src = sourceMap.putIfAbsent(
        srcLabel,
        () => _MutableSource(srcLabel),
      );
      src.playCount++;
      src.listenedMs += event.listenedMs;

      final session = sessionMap.putIfAbsent(
        event.sessionId,
        () => _MutableSession(
          event.sessionId,
          event.startedAtMs,
          event.endedAtMs,
        ),
      );
      session.record(event);
    }

    final topSongs = _sortedRanks(songsMap.values, limit: 10);
    final topArtists = _sortedRanks(artistsMap.values, limit: 10);
    final topAlbums = _sortedRanks(albumsMap.values, limit: 10);
    final topGenres = _sortedRanks(genresMap.values, limit: 10);
    final mostSkipped = songsMap.values
        .where((r) => r.skipCount > 0)
        .map((r) => r.toImmutable())
        .toList()
      ..sort((a, b) {
        final cmp = b.skipCount.compareTo(a.skipCount);
        return cmp != 0 ? cmp : b.playCount.compareTo(a.playCount);
      });

    final totalSourceMs =
        sourceMap.values.fold<int>(0, (s, e) => s + e.listenedMs);
    final bySource = sourceMap.values
        .map(
          (s) => SourceStatItem(
            sourceLabel: s.label,
            playCount: s.playCount,
            listenedMs: s.listenedMs,
            fraction: totalSourceMs > 0
                ? s.listenedMs / totalSourceMs
                : s.playCount / filtered.length,
          ),
        )
        .toList()
      ..sort((a, b) => b.listenedMs.compareTo(a.listenedMs));

    final sessions = sessionMap.values.map((s) => s.toImmutable()).toList()
      ..sort((a, b) => b.startedAtMs.compareTo(a.startedAtMs));

    final history = List<ListeningEvent>.of(filtered)
      ..sort((a, b) => b.startedAtMs.compareTo(a.startedAtMs));

    final (personalityTitle, personalitySummary) = _describePersonality(
      events: filtered,
      uniqueTracks: uniqueTracks.length,
      uniqueArtists: uniqueArtists.length,
      skipRate: skipRate,
      topGenre: topGenres.isNotEmpty ? topGenres.first.title : null,
      genreCount: topGenres.length,
    );

    return StatsSnapshot(
      totalListenedMs: totalListenedMs,
      thisMonthListenedMs: thisMonthMs,
      yearlyListenedMs: yearlyMs,
      totalPlays: filtered.length,
      uniqueTracks: uniqueTracks.length,
      uniqueArtists: uniqueArtists.length,
      totalSkips: totalSkips,
      skipRate: skipRate,
      topSongs: topSongs,
      topArtists: topArtists,
      topAlbums: topAlbums,
      topGenres: topGenres,
      mostSkipped: mostSkipped.take(5).toList(growable: false),
      bySource: bySource,
      sessions: sessions,
      firstTimeBuckets: firstTimeBuckets,
      heatmapDays: heatmapDays,
      recentHistory: history.take(30).toList(growable: false),
      currentMonthRecap: currentMonthRecap,
      personalityTitle: personalityTitle,
      personalitySummary: personalitySummary,
    );
  }

  static List<FirstTimeListenBucket> _computeFirstTimeBuckets(
    List<ListeningEvent> allEvents,
  ) {
    if (allEvents.isEmpty) {
      return const <FirstTimeListenBucket>[];
    }
    final chronological = List<ListeningEvent>.of(allEvents)
      ..sort((a, b) => a.startedAtMs.compareTo(b.startedAtMs));
    final seenTracks = <String>{};
    final seenArtists = <String>{};
    final buckets = <String, ({int tracks, int artists, int plays})>{};

    for (final event in chronological) {
      final dt = DateTime.fromMillisecondsSinceEpoch(event.startedAtMs);
      final ym = '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
      final isNewTrack = seenTracks.add(event.trackSourceKey);
      final artistKey = event.artist.trim().toLowerCase();
      final isNewArtist = artistKey.isNotEmpty && seenArtists.add(artistKey);
      final prev = buckets[ym] ?? (tracks: 0, artists: 0, plays: 0);
      buckets[ym] = (
        tracks: prev.tracks + (isNewTrack ? 1 : 0),
        artists: prev.artists + (isNewArtist ? 1 : 0),
        plays: prev.plays + 1,
      );
    }

    final keys = buckets.keys.toList()..sort();
    return keys
        .map(
          (k) => FirstTimeListenBucket(
            yearMonth: k,
            newTracks: buckets[k]!.tracks,
            newArtists: buckets[k]!.artists,
            totalPlays: buckets[k]!.plays,
          ),
        )
        .toList(growable: false);
  }

  static List<HeatmapDay> _computeHeatmap(
    List<ListeningEvent> allEvents,
    DateTime now,
    int dayCount,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    final msByDay = <String, int>{};
    final playsByDay = <String, int>{};

    for (final event in allEvents) {
      final dt = DateTime.fromMillisecondsSinceEpoch(event.startedAtMs);
      final key = '${dt.year}-${dt.month}-${dt.day}';
      msByDay[key] = (msByDay[key] ?? 0) + event.listenedMs;
      playsByDay[key] = (playsByDay[key] ?? 0) + 1;
    }

    final rawDays = <({DateTime date, int ms, int plays})>[];
    var maxMs = 0;
    for (var offset = dayCount - 1; offset >= 0; offset--) {
      final day = today.subtract(Duration(days: offset));
      final key = '${day.year}-${day.month}-${day.day}';
      final ms = msByDay[key] ?? 0;
      if (ms > maxMs) {
        maxMs = ms;
      }
      rawDays.add((date: day, ms: ms, plays: playsByDay[key] ?? 0));
    }

    return rawDays.map((entry) {
      var intensity = 0;
      if (entry.ms > 0 && maxMs > 0) {
        final ratio = entry.ms / maxMs;
        if (ratio >= 0.75) {
          intensity = 4;
        } else if (ratio >= 0.5) {
          intensity = 3;
        } else if (ratio >= 0.25) {
          intensity = 2;
        } else {
          intensity = 1;
        }
      }
      return HeatmapDay(
        date: entry.date,
        listenedMs: entry.ms,
        playCount: entry.plays,
        intensity: intensity,
      );
    }).toList(growable: false);
  }

  static MonthlyRecap _computeMonthlyRecap({
    required List<ListeningEvent> allEvents,
    required int year,
    required int month,
  }) {
    final start = DateTime(year, month);
    final end = month == 12 ? DateTime(year + 1) : DateTime(year, month + 1);
    final priorTracks = <String>{};
    final priorArtists = <String>{};
    final monthEvents = <ListeningEvent>[];

    for (final event in allEvents) {
      final dt = DateTime.fromMillisecondsSinceEpoch(event.startedAtMs);
      if (dt.isBefore(start)) {
        priorTracks.add(event.trackSourceKey);
        if (event.artist.trim().isNotEmpty) {
          priorArtists.add(event.artist.trim().toLowerCase());
        }
      } else if (dt.isBefore(end)) {
        monthEvents.add(event);
      }
    }

    if (monthEvents.isEmpty) {
      return MonthlyRecap(
        year: year,
        month: month,
        totalListenedMs: 0,
        totalPlays: 0,
        uniqueTracks: 0,
        uniqueArtists: 0,
        longestSessionMs: 0,
        skipRate: 0,
        newTracksCount: 0,
        newArtistsCount: 0,
      );
    }

    final monthSnapshot = _computeInternal(
      allEvents: monthEvents,
      range: StatsTimeRange.allTime,
      now: end.subtract(const Duration(milliseconds: 1)),
      includeDerived: false,
    );
    final newTracks = monthEvents
        .map((e) => e.trackSourceKey)
        .toSet()
        .where((key) => !priorTracks.contains(key))
        .length;
    final newArtists = monthEvents
        .map((e) => e.artist.trim().toLowerCase())
        .where((k) => k.isNotEmpty)
        .toSet()
        .where((key) => !priorArtists.contains(key))
        .length;

    return MonthlyRecap(
      year: year,
      month: month,
      totalListenedMs: monthSnapshot.totalListenedMs,
      totalPlays: monthSnapshot.totalPlays,
      uniqueTracks: monthSnapshot.uniqueTracks,
      uniqueArtists: monthSnapshot.uniqueArtists,
      longestSessionMs: monthSnapshot.longestSessionMs,
      skipRate: monthSnapshot.skipRate,
      newTracksCount: newTracks,
      newArtistsCount: newArtists,
      topSong: monthSnapshot.topSongs.firstOrNull,
      topArtist: monthSnapshot.topArtists.firstOrNull,
      topAlbum: monthSnapshot.topAlbums.firstOrNull,
      topGenre: monthSnapshot.topGenres.firstOrNull,
      personalityTitle: monthSnapshot.personalityTitle,
      personalitySummary: monthSnapshot.personalitySummary,
    );
  }

  static List<RankedStatItem> _sortedRanks(
    Iterable<_MutableRank> values, {
    required int limit,
  }) {
    final sorted = values.map((v) => v.toImmutable()).toList()
      ..sort((a, b) {
        final cmp = b.listenedMs.compareTo(a.listenedMs);
        return cmp != 0 ? cmp : b.playCount.compareTo(a.playCount);
      });
    return sorted.take(limit).toList(growable: false);
  }

  static (String?, String?) _describePersonality({
    required List<ListeningEvent> events,
    required int uniqueTracks,
    required int uniqueArtists,
    required double skipRate,
    required String? topGenre,
    required int genreCount,
  }) {
    if (events.length < 3) {
      return (null, null);
    }
    final lateNightCount = events.where((e) {
      final hour = DateTime.fromMillisecondsSinceEpoch(e.startedAtMs).hour;
      return hour >= 22 || hour < 4;
    }).length;
    if (lateNightCount / events.length >= 0.5) {
      return (
        'Night Listener',
        'Most of your listening sessions happen late at night.',
      );
    }
    final repeatRatio = uniqueTracks > 0 ? events.length / uniqueTracks : 1.0;
    if (repeatRatio >= 2.2) {
      return (
        'Repeat Champion',
        'You return often to favorite songs across your library.',
      );
    }
    if (skipRate < 0.15 && events.length >= 5) {
      return (
        'Front-to-Back Listener',
        'You rarely skip tracks and let songs play all the way through.',
      );
    }
    if (genreCount >= 3) {
      return (
        'Genre Wanderer',
        'Your listening spans $genreCount genres'
            '${topGenre != null ? ', led by $topGenre' : ''}.',
      );
    }
    return (
      'Library Curator',
      'You explored $uniqueTracks '
          '${uniqueTracks == 1 ? 'track' : 'tracks'} from $uniqueArtists '
          '${uniqueArtists == 1 ? 'artist' : 'artists'}.',
    );
  }
}

final class _MutableRank {
  _MutableRank(this.key, this.title, this.subtitle);

  final String key;
  final String title;
  final String subtitle;
  int playCount = 0;
  int listenedMs = 0;
  int skipCount = 0;

  void record(ListeningEvent event) {
    playCount++;
    listenedMs += event.listenedMs;
    if (event.wasSkipped) {
      skipCount++;
    }
  }

  RankedStatItem toImmutable() => RankedStatItem(
        key: key,
        title: title,
        subtitle: subtitle,
        playCount: playCount,
        listenedMs: listenedMs,
        skipCount: skipCount,
      );
}

final class _MutableSource {
  _MutableSource(this.label);

  final String label;
  int playCount = 0;
  int listenedMs = 0;
}

final class _MutableSession {
  _MutableSession(this.sessionId, this.startedAtMs, this.endedAtMs);

  final String sessionId;
  int startedAtMs;
  int endedAtMs;
  int totalListenedMs = 0;
  int trackCount = 0;

  void record(ListeningEvent event) {
    if (event.startedAtMs < startedAtMs) {
      startedAtMs = event.startedAtMs;
    }
    if (event.endedAtMs > endedAtMs) {
      endedAtMs = event.endedAtMs;
    }
    totalListenedMs += event.listenedMs;
    trackCount++;
  }

  ListeningSessionSummary toImmutable() => ListeningSessionSummary(
        sessionId: sessionId,
        startedAtMs: startedAtMs,
        endedAtMs: endedAtMs,
        totalListenedMs: totalListenedMs,
        trackCount: trackCount,
      );
}

/// Formats listening durations compactly (`42m`, `3h 15m`, `<1m`).
String formatListeningDuration(int milliseconds) {
  if (milliseconds <= 0) {
    return '0m';
  }
  final totalMinutes = milliseconds ~/ 60000;
  if (totalMinutes < 1) {
    return '<1m';
  }
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes.remainder(60);
  if (hours == 0) {
    return '${minutes}m';
  }
  if (minutes == 0) {
    return '${hours}h';
  }
  return '${hours}h ${minutes}m';
}
