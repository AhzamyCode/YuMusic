import 'package:flutter_test/flutter_test.dart';
import 'package:yumusic/source/lyrics.dart';

void main() {
  test('baris lirik untuk notifikasi mengikuti posisi', () {
    final lines = parseLrc(
      '[00:05.00] Are you forgetting the one that I came here with\n'
      '[00:12.00]\n'
      '[00:15.50] Baris kedua',
    );
    expect(lyricLineAt(lines, const Duration(seconds: 2)), isNull);
    expect(
      lyricLineAt(lines, const Duration(seconds: 6)),
      'Are you forgetting the one that I came here with',
    );
    // Jeda tanpa teks: notifikasi kembali menampilkan artis.
    expect(lyricLineAt(lines, const Duration(seconds: 13)), isNull);
    expect(lyricLineAt(lines, const Duration(seconds: 20)), 'Baris kedua');
  });
}
