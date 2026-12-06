import '../models/track.dart';
import '../source/music_source.dart';

/// Huruf kecil, tanpa tanda baca dan spasi berlebih.
String normalize(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();

/// Judul tanpa keterangan dalam kurung, mis. "(Remastered 2011)".
String _baseTitle(String title) =>
    normalize(title.replaceAll(RegExp(r'[\(\[][^\)\]]*[\)\]]'), ' '));

/// Membuang lagu yang sama yang muncul dua kali (versi lain dengan judul dan
/// artis sama). Urutan relevansi dari YouTube Music dipertahankan.
List<Track> dedupeTracks(List<Track> tracks) {
  final seen = <String>{};
  return [
    for (final t in tracks)
      if (seen.add('${_baseTitle(t.title)}|${normalize(t.artist)}')) t,
  ];
}

/// Mengurutkan album: yang nama album atau artisnya memuat semua kata di
/// pencarian lebih dulu, lalu yang memuat sebagian. Selebihnya mengikuti
/// urutan YouTube Music.
List<PlaylistLink> rankAlbums(List<PlaylistLink> albums, String query) {
  final words = normalize(query).split(' ').where((w) => w.isNotEmpty).toSet();
  if (words.isEmpty) return albums;

  int score(PlaylistLink album) {
    final text = ' ${normalize('${album.name} ${album.by}')} ';
    final hits = words.where((w) => text.contains(' $w ')).length;
    if (hits == words.length) return 2;
    return hits > 0 ? 1 : 0;
  }

  final indexed = albums.indexed.toList()
    ..sort((a, b) {
      final byScore = score(b.$2).compareTo(score(a.$2));
      return byScore != 0 ? byScore : a.$1.compareTo(b.$1);
    });
  return [for (final (_, album) in indexed) album];
}

/// Apakah [credits] (mis. "Tulus, Hindia" atau "Tulus & Hindia") memuat
/// [artist] sebagai nama utuh.
bool creditsArtist(String credits, String artist) {
  final name = normalize(artist);
  if (name.isEmpty) return false;
  return ' ${normalize(credits)} '.contains(' $name ');
}

/// Lagu populer artis dari hasil pencarian namanya: hanya yang memang
/// dinyanyikan artis itu. Bila tidak ada yang cocok (nama ditulis lain),
/// hasil pencarian dipakai apa adanya.
List<Track> artistSongs(List<Track> results, String artist) {
  final songs = dedupeTracks(results);
  final own = [
    for (final t in songs)
      if (creditsArtist(t.artist, artist)) t,
  ];
  return own.isNotEmpty ? own : songs;
}

/// Artis dengan nama yang sama persis lebih dulu; selain itu urutan dari
/// YouTube Music.
ArtistLink? pickArtist(List<ArtistLink> artists, String name) {
  final wanted = normalize(name);
  return artists.where((a) => normalize(a.name) == wanted).firstOrNull ??
      artists.firstOrNull;
}

/// Artis utama dari kredit seperti "Tulus, Hindia" atau "Tulus feat. Hindia".
String mainArtist(String credits) => credits
    .split(RegExp(r',|&| feat\.? | ft\.? | x ', caseSensitive: false))
    .first
    .trim();
