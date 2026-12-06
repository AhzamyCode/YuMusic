import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yumusic/data/database.dart';
import 'package:yumusic/data/wrapped.dart';
import 'package:yumusic/models/track.dart';

Track track(String id, String artist, {int seconds = 180}) => Track(
      id: id,
      title: 'Lagu $id',
      artist: artist,
      durationSec: seconds,
      thumbnailUrl: 'https://example.com/$id.jpg',
    );

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> play(Track t, DateTime at, [int times = 1]) async {
    await db.upsertTrack(t);
    for (var i = 0; i < times; i++) {
      await db.recordPlay(t.id, at: at.add(Duration(minutes: i * 4)));
    }
  }

  test('wrapped hanya menghitung putaran di tahun itu', () async {
    final a = track('a', 'Tulus');
    final b = track('b', 'Hindia', seconds: 240);
    final c = track('c', 'Tulus');
    await play(c, DateTime(2025, 12, 31, 23)); // tahun lalu
    await play(a, DateTime(2026, 1, 2, 8)); // lagu pertama 2026
    await play(b, DateTime(2026, 3, 10, 23), 3);
    await play(a, DateTime(2026, 3, 10, 23, 30), 2);
    await play(c, DateTime(2026, 7, 1, 23));
    await play(a, DateTime(2027, 1, 1, 1)); // tahun depan

    expect(await db.playYears(), [2027, 2026, 2025]);

    final w = buildWrapped(
      2026,
      await db.playsBetween(DateTime(2026), DateTime(2027)),
    )!;
    expect(w.plays, 7);
    expect(w.songs, 3);
    expect(w.artists, 2);
    expect(w.minutes, (3 * 180 + 3 * 240 + 180) ~/ 60);
    expect(w.firstTrack.id, 'a');
    expect(w.topTracks.map((t) => (t.track.id, t.plays)), [
      ('a', 3),
      ('b', 3),
      ('c', 1),
    ]);
    expect(w.topArtists.map((x) => (x.name, x.plays)), [
      ('Tulus', 4),
      ('Hindia', 3),
    ]);
    // Artis teratas Tulus; lagunya yang paling sering diputar adalah a.
    expect(w.topArtistTrack?.id, 'a');
    expect(w.topHour, 23);
    expect(listenerTypeFor(w.topHour), ListenerType.nightOwl);
    expect(w.topMonth, 3);
    expect(w.topMonthPlays, 5);
    expect(w.busiestDay, DateTime(2026, 3, 10));
    expect(w.busiestDayPlays, 5);
  });

  test('wrapped kosong bila tidak ada putaran', () async {
    expect(await db.playYears(), isEmpty);
    expect(buildWrapped(2026, const []), isNull);
  });

  test('tipe pendengar sesuai jam', () {
    expect(listenerTypeFor(7), ListenerType.earlyBird);
    expect(listenerTypeFor(13), ListenerType.daytime);
    expect(listenerTypeFor(19), ListenerType.evening);
    expect(listenerTypeFor(2), ListenerType.nightOwl);
  });
}
