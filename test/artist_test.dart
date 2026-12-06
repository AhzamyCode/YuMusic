import 'package:flutter_test/flutter_test.dart';
import 'package:yumusic/data/search_rank.dart';
import 'package:yumusic/models/track.dart';
import 'package:yumusic/source/music_source.dart';

Track song(String id, String artist) => Track(
      id: id,
      title: 'Lagu $id',
      artist: artist,
      durationSec: 200,
      thumbnailUrl: '',
    );

void main() {
  test('kredit artis dicocokkan per nama utuh', () {
    expect(creditsArtist('Tulus', 'Tulus'), isTrue);
    expect(creditsArtist('Hindia, Tulus', 'tulus'), isTrue);
    expect(creditsArtist('Tulus & Hindia', 'Hindia'), isTrue);
    expect(creditsArtist('Tulusan', 'Tulus'), isFalse);
    expect(creditsArtist('Tulus', ''), isFalse);
  });

  test('lagu populer hanya milik artisnya, kecuali tidak ada yang cocok', () {
    final results = [
      song('a', 'Tulus'),
      song('b', 'Penyanyi Lain'),
      song('c', 'Hindia, Tulus'),
    ];
    expect(artistSongs(results, 'Tulus').map((t) => t.id), ['a', 'c']);
    expect(artistSongs(results, 'Nadin').map((t) => t.id), ['a', 'b', 'c']);
  });

  test('artis dengan nama persis dipilih lebih dulu', () {
    const artists = [
      ArtistLink(url: 'u1', name: 'Tulus Official Fans'),
      ArtistLink(url: 'u2', name: 'TULUS'),
    ];
    expect(pickArtist(artists, 'Tulus')?.url, 'u2');
    expect(pickArtist(artists, 'Nadin')?.url, 'u1');
    expect(pickArtist(const [], 'Nadin'), isNull);
  });

  test('artis utama dari kredit', () {
    expect(mainArtist('Tulus'), 'Tulus');
    expect(mainArtist('Hindia, Tulus'), 'Hindia');
    expect(mainArtist('Tulus & Hindia'), 'Tulus');
    expect(mainArtist('Tulus feat. Hindia'), 'Tulus');
    expect(mainArtist('Tulus ft Hindia'), 'Tulus');
  });
}
