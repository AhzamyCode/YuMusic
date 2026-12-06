import 'dart:async';
import 'dart:io';

import 'package:just_audio/just_audio.dart';

import '../data/database.dart';
import '../models/track.dart';
import '../source/music_source.dart';

/// Pemutar kecil terpisah untuk potongan lagu (mis. di Wrapped), supaya
/// antrean dan posisi lagu utama tidak terganggu.
class PreviewPlayer {
  PreviewPlayer({required this.source, required this.db});

  final MusicSource source;
  final AppDatabase db;

  late final _player = AudioPlayer(
    userAgent: source.userAgent,
    useProxyForRequestHeaders: false,
  );

  String? _currentId;
  int _token = 0;
  bool _muted = false;
  bool _disposed = false;
  bool _paused = false;

  bool get muted => _muted;

  /// Memutar [track] mulai dari sekitar sepertiga lagu (biasanya sudah masuk
  /// bagian yang dikenal), dengan volume naik perlahan. Lagu yang sama tidak
  /// dimulai ulang.
  Future<void> play(Track track) async {
    if (_disposed || track.id == _currentId) return;
    _currentId = track.id;
    final token = ++_token;
    await _fade(0, const Duration(milliseconds: 350), token);
    try {
      final dl = await db.downloadFor(track.id);
      final AudioSource audio;
      if (dl != null && File(dl.path).existsSync()) {
        audio = AudioSource.file(dl.path);
      } else {
        // Kualitas rendah: cukup untuk potongan, dan mulainya lebih cepat.
        final stream = await source.resolve(track.id, AudioQuality.low);
        audio = AudioSource.uri(stream.url);
      }
      if (token != _token) return;
      final start = Duration(seconds: (track.durationSec * 0.3).round());
      await _player.setVolume(0);
      await _player.setAudioSource(audio, initialPosition: start);
      await _player.setLoopMode(LoopMode.one);
      if (token != _token || _disposed) return;
      if (!_paused) unawaited(_player.play());
      await _fade(_muted ? 0 : 1, const Duration(milliseconds: 1200), token);
    } catch (_) {
      // Potongan lagu hanya pelengkap; gagal dimuat berarti diam saja.
      if (token == _token) _currentId = null;
    }
  }

  void setMuted(bool muted) {
    _muted = muted;
    unawaited(_fade(muted ? 0 : 1, const Duration(milliseconds: 300), _token));
  }

  Future<void> _fade(double target, Duration duration, int token) async {
    const steps = 12;
    final from = _player.volume;
    if (from == target) return;
    for (var i = 1; i <= steps; i++) {
      if (_disposed || token != _token) return;
      await _player.setVolume(from + (target - from) * i / steps);
      await Future<void>.delayed(duration ~/ steps);
    }
  }

  /// Dijeda saat app masuk background.
  void pause() {
    _paused = true;
    if (!_disposed) unawaited(_player.pause());
  }

  void resume() {
    _paused = false;
    if (!_disposed && _currentId != null) unawaited(_player.play());
  }

  Future<void> dispose() async {
    if (_disposed) return;
    final token = ++_token;
    try {
      await _fade(0, const Duration(milliseconds: 250), token);
    } finally {
      // Ditandai dulu supaya play() yang masih memuat lagu berhenti sendiri.
      _disposed = true;
      try {
        await _player.stop();
      } finally {
        await _player.dispose();
      }
    }
  }
}
