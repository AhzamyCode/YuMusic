import '../models/track.dart';
import 'database.dart';

/// Rangkuman satu tahun mendengarkan, ala "Wrapped".
class WrappedData {
  const WrappedData({
    required this.year,
    required this.plays,
    required this.minutes,
    required this.songs,
    required this.artists,
    required this.topTracks,
    required this.topArtists,
    required this.topHour,
    required this.topMonth,
    required this.topMonthPlays,
    required this.busiestDay,
    required this.busiestDayPlays,
    required this.firstTrack,
    this.topArtistTrack,
  });

  final int year;
  final int plays;

  /// Perkiraan: jumlah durasi lagu yang diputar.
  final int minutes;
  final int songs;
  final int artists;
  final List<TrackStat> topTracks;
  final List<ArtistStat> topArtists;

  /// Jam (0–23) yang paling sering dipakai mendengarkan.
  final int topHour;

  /// Bulan (1–12) dengan putaran terbanyak.
  final int topMonth;
  final int topMonthPlays;
  final DateTime busiestDay;
  final int busiestDayPlays;

  /// Lagu pertama yang diputar tahun itu.
  final Track firstTrack;

  /// Lagu artis teratas yang paling sering diputar.
  final Track? topArtistTrack;

  bool get isEmpty => plays == 0;
}

/// Menyusun [WrappedData] dari daftar putaran (terlama dulu). Null bila
/// tidak ada putaran.
WrappedData? buildWrapped(int year, List<(Track, DateTime)> plays) {
  if (plays.isEmpty) return null;
  final trackPlays = <String, int>{};
  final tracksById = <String, Track>{};
  final lastPlayed = <String, DateTime>{};
  final artistPlays = <String, int>{};
  final artistCover = <String, String>{};
  final hours = List.filled(24, 0);
  final months = List.filled(13, 0);
  final days = <DateTime, int>{};
  var seconds = 0;

  for (final (t, at) in plays) {
    final local = at.toLocal();
    trackPlays[t.id] = (trackPlays[t.id] ?? 0) + 1;
    tracksById[t.id] = t;
    lastPlayed[t.id] = local;
    if (t.artist.isNotEmpty) {
      artistPlays[t.artist] = (artistPlays[t.artist] ?? 0) + 1;
      artistCover.putIfAbsent(t.artist, () => t.coverUrl);
    }
    hours[local.hour]++;
    months[local.month]++;
    final day = DateTime(local.year, local.month, local.day);
    days[day] = (days[day] ?? 0) + 1;
    seconds += t.durationSec;
  }

  final topTracks = trackPlays.entries.toList()
    ..sort((a, b) {
      final c = b.value.compareTo(a.value);
      return c != 0 ? c : lastPlayed[b.key]!.compareTo(lastPlayed[a.key]!);
    });
  final topArtists = artistPlays.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  int maxIndex(List<int> xs) {
    var best = 0;
    for (var i = 1; i < xs.length; i++) {
      if (xs[i] > xs[best]) best = i;
    }
    return best;
  }

  final busiest = days.entries.reduce((a, b) => b.value > a.value ? b : a);
  final topMonth = maxIndex(months);

  return WrappedData(
    year: year,
    plays: plays.length,
    minutes: seconds ~/ 60,
    songs: trackPlays.length,
    artists: artistPlays.length,
    topTracks: [
      for (final e in topTracks.take(5)) TrackStat(tracksById[e.key]!, e.value),
    ],
    topArtists: [
      for (final e in topArtists.take(5))
        ArtistStat(e.key, e.value, artistCover[e.key]),
    ],
    topHour: maxIndex(hours),
    topMonth: topMonth,
    topMonthPlays: months[topMonth],
    busiestDay: busiest.key,
    busiestDayPlays: busiest.value,
    firstTrack: plays.first.$1,
    topArtistTrack: topArtists.isEmpty
        ? null
        : tracksById[topTracks
              .firstWhere(
                (e) => tracksById[e.key]!.artist == topArtists.first.key,
              )
              .key],
  );
}

/// Gaya mendengarkan berdasarkan jam favorit.
enum ListenerType { earlyBird, daytime, evening, nightOwl }

ListenerType listenerTypeFor(int hour) => switch (hour) {
  >= 5 && < 11 => ListenerType.earlyBird,
  >= 11 && < 17 => ListenerType.daytime,
  >= 17 && < 22 => ListenerType.evening,
  _ => ListenerType.nightOwl,
};
