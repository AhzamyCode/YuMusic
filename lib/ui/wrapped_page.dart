import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/wrapped.dart';
import '../l10n/strings.dart';
import '../models/track.dart';
import '../player/audio_handler.dart';
import '../player/preview_player.dart';
import '../providers.dart';
import 'widgets/home_widgets.dart';
import 'widgets/track_tile.dart';

void openWrapped(BuildContext context, {int? year}) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => WrappedPage(year: year)));

/// Kartu di Home yang membuka YuMusic Wrapped.
class WrappedBanner extends ConsumerWidget {
  const WrappedBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final years = ref.watch(wrappedYearsProvider).value;
    if (years == null || years.isEmpty) return const SizedBox.shrink();
    final s = ref.watch(stringsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final year = years.first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePadding, 12, pagePadding, 0),
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openWrapped(context, year: year),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
            child: Row(
              children: [
                Text(
                  '$year',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.wrapped, style: theme.textTheme.titleMedium),
                      Text(
                        s.wrappedBanner(year),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class WrappedPage extends ConsumerStatefulWidget {
  const WrappedPage({super.key, this.year});
  final int? year;

  @override
  ConsumerState<WrappedPage> createState() => _WrappedPageState();
}

class _WrappedPageState extends ConsumerState<WrappedPage>
    with WidgetsBindingObserver {
  late int? _year = widget.year;
  late final PreviewPlayer _preview;

  // Disimpan di field: `ref` tidak boleh dipakai di dispose() (Riverpod
  // melempar StateError), dan dulu itu membuat potongan lagu tidak pernah
  // dihentikan, jadi terdengar dobel saat Wrapped dibuka lagi.
  late final YuAudioHandler _handler;
  bool _resumeMain = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _preview = PreviewPlayer(
      source: ref.read(musicSourceProvider),
      db: ref.read(databaseProvider),
    );
    // Lagu utama dijeda selama Wrapped memutar potongan lagu, lalu
    // dilanjutkan lagi saat Wrapped ditutup.
    _handler = ref.read(audioHandlerProvider);
    _resumeMain = _handler.playbackState.value.playing;
    if (_resumeMain) unawaited(_handler.pause());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Potongan lagu tidak ikut main di background saat app ditinggal.
    if (state == AppLifecycleState.resumed) {
      _preview.resume();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _preview.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final handler = _handler;
    final resume = _resumeMain;
    unawaited(
      _preview.dispose().whenComplete(() {
        if (resume) handler.play();
      }),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final theme = Theme.of(context);
    final yearsAsync = ref.watch(wrappedYearsProvider);
    final years = yearsAsync.value ?? const <int>[];
    // Tanpa tahun pilihan: tahun terbaru yang punya putaran.
    final year =
        _year ??
        (yearsAsync.isLoading
            ? null
            : years.firstOrNull ?? DateTime.now().year);
    final data = year == null
        ? const AsyncLoading<WrappedData?>()
        : ref.watch(wrappedProvider(year));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: theme.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: data.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => _Message(text: s.loadFailed),
          data: (w) => w == null
              ? _Message(text: s.wrappedEmpty)
              : _WrappedStory(
                  key: ValueKey(year),
                  data: w,
                  years: years,
                  preview: _preview,
                  onYear: (y) => setState(() => _year = y),
                ),
        ),
      ),
    );
  }
}

class _Message extends ConsumerWidget {
  const _Message({required this.text});
  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    return SafeArea(
      child: Column(
        children: [
          const Align(alignment: Alignment.topRight, child: CloseButton()),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(text, textAlign: TextAlign.center),
              ),
            ),
          ),
          _PoweredBy(text: s.poweredBy),
        ],
      ),
    );
  }
}

// ---- Story -------------------------------------------------------------------

const _slideDuration = Duration(seconds: 8);
const _slideCount = 9;

class _WrappedStory extends ConsumerStatefulWidget {
  const _WrappedStory({
    super.key,
    required this.data,
    required this.years,
    required this.preview,
    required this.onYear,
  });
  final WrappedData data;
  final List<int> years;
  final PreviewPlayer preview;
  final ValueChanged<int> onYear;

  @override
  ConsumerState<_WrappedStory> createState() => _WrappedStoryState();
}

class _WrappedStoryState extends ConsumerState<_WrappedStory>
    with SingleTickerProviderStateMixin {
  late final _progress =
      AnimationController(vsync: this, duration: _slideDuration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _next();
        });
  final _summaryKey = GlobalKey();
  int _index = 0;
  bool _sharing = false;
  bool _muted = false;

  /// Lagu yang sedang diputar sebagai latar.
  Track? _playing;

  @override
  void initState() {
    super.initState();
    _progress.forward();
    _playSoundtrack();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  bool get _isLast => _index == _slideCount - 1;

  /// Lagu latar tiap slide; null berarti lagu sebelumnya berlanjut.
  Track? _soundtrackFor(int index) {
    final w = widget.data;
    final top = w.topTracks;
    return switch (index) {
      0 || 3 || 8 => top.first.track,
      1 => w.firstTrack,
      4 => (top.length > 1 ? top[1] : top.first).track,
      5 => w.topArtistTrack ?? top.first.track,
      7 => top.length > 2 ? top[2].track : null,
      _ => null,
    };
  }

  void _playSoundtrack() {
    // Mundur ke slide yang tidak punya lagu sendiri: pakai lagu slide
    // sebelumnya yang punya.
    Track? track;
    for (var i = _index; i >= 0 && track == null; i--) {
      track = _soundtrackFor(i);
    }
    if (track == null || track.id == _playing?.id) return;
    setState(() => _playing = track);
    unawaited(widget.preview.play(track));
  }

  void _go(int index) {
    if (index < 0 || index >= _slideCount) return;
    setState(() => _index = index);
    _progress.reset();
    // Slide terakhir berisi tombol; tidak lanjut otomatis.
    if (_isLast) {
      _progress.value = 1;
    } else {
      _progress.forward();
    }
    _playSoundtrack();
  }

  void _next() => _go(_index + 1);
  void _previous() => _go(_index - 1);

  void _toggleMute() {
    setState(() => _muted = !_muted);
    widget.preview.setMuted(_muted);
  }

  Future<void> _share(S s) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final boundary =
          _summaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final file = File(
        p.join(dir.path, 'yumusic_wrapped_${widget.data.year}.png'),
      );
      await file.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: '${s.wrappedShareText(widget.data.year)}\n${s.poweredBy}',
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.loadFailed)));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final w = widget.data;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) {
        final width = MediaQuery.sizeOf(context).width;
        d.globalPosition.dx < width / 3 ? _previous() : _next();
      },
      onLongPressStart: (_) => _progress.stop(),
      onLongPressEnd: (_) {
        if (!_isLast) _progress.forward();
      },
      child: SafeArea(
        child: Column(
          children: [
            _ProgressBars(
              count: _slideCount,
              index: _index,
              progress: _progress,
            ),
            _TopBar(
              title: '${s.wrapped} ${w.year}',
              years: widget.years,
              year: w.year,
              onYear: widget.onYear,
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, 0.03),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey(_index),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: _slide(s, w),
                  ),
                ),
              ),
            ),
            if (_playing != null)
              _NowPlayingChip(
                track: _playing!,
                muted: _muted,
                onMute: _toggleMute,
              ),
            _PoweredBy(text: s.poweredBy),
          ],
        ),
      ),
    );
  }

  Widget _slide(S s, WrappedData w) {
    final type = listenerTypeFor(w.topHour).index;
    final hour = '${w.topHour.toString().padLeft(2, '0')}.00';
    final topTrack = w.topTracks.first;
    final topArtist = w.topArtists.firstOrNull;
    return switch (_index) {
      0 => _Slide(
        label: s.wrapped,
        children: [
          _Headline('${w.year}', size: 104, accent: true),
          const SizedBox(height: 8),
          _Headline(s.wrappedIntro(w.year), size: 30),
          const SizedBox(height: 24),
          _Body(s.wrappedTapHint),
        ],
      ),
      1 => _Slide(
        label: s.wrappedFirstSong,
        children: [
          _BigCover(url: w.firstTrack.coverUrl),
          const SizedBox(height: 20),
          _Headline(w.firstTrack.title, size: 30, maxLines: 2),
          _Body(w.firstTrack.artist),
        ],
      ),
      2 => _Slide(
        label: s.wrappedMinutesLead,
        children: [
          _CountUp(value: w.minutes),
          _Headline(s.wrappedMinutesUnit, size: 30),
          const SizedBox(height: 16),
          _Body(s.wrappedMinutesTail(w.minutes ~/ 60, w.songs)),
        ],
      ),
      3 => _Slide(
        label: s.wrappedTopSongLead,
        children: [
          _BigCover(url: topTrack.track.coverUrl),
          const SizedBox(height: 20),
          _Headline(topTrack.track.title, size: 32, maxLines: 2),
          _Body(topTrack.track.artist),
          const SizedBox(height: 12),
          _Body(s.wrappedTopSongTail(topTrack.plays), accent: true),
        ],
      ),
      4 => _Ranked(
        title: s.wrappedTopSongs,
        rows: [
          for (final t in w.topTracks)
            (t.track.title, t.track.artist, t.track.coverUrl, t.plays, false),
        ],
      ),
      5 => _Slide(
        label: s.wrappedTopArtistLead,
        children: [
          _BigCover(url: topArtist?.coverUrl, round: true),
          const SizedBox(height: 20),
          _Headline(topArtist?.name ?? '–', size: 36, maxLines: 2),
          const SizedBox(height: 8),
          _Body(s.wrappedTopArtistTail(topArtist?.plays ?? 0), accent: true),
        ],
      ),
      6 => _Ranked(
        title: s.wrappedTopArtists,
        footer: s.wrappedArtistsCount(w.artists),
        rows: [
          for (final a in w.topArtists)
            (a.name, null, a.coverUrl, a.plays, true),
        ],
      ),
      7 => _Slide(
        label: s.wrappedTimeLead,
        children: [
          _Headline(hour, size: 88, accent: true),
          _Headline(s.listenerType(type), size: 32),
          const SizedBox(height: 8),
          _Body(s.listenerDesc(type)),
          const SizedBox(height: 28),
          _Body(s.wrappedTopMonth(s.monthName(w.topMonth), w.topMonthPlays)),
          const SizedBox(height: 4),
          _Body(
            s.wrappedBusiestDay(s.dayName(w.busiestDay), w.busiestDayPlays),
          ),
        ],
      ),
      _ => _Final(
        summaryKey: _summaryKey,
        data: w,
        sharing: _sharing,
        onShare: () => _share(s),
        onPlay: () {
          ref.read(audioHandlerProvider).playTracks([
            for (final t in w.topTracks) t.track,
          ]);
          Navigator.of(context).pop();
        },
        onReplay: () => _go(0),
      ),
    };
  }
}

// ---- Bagian-bagian slide -----------------------------------------------------

class _ProgressBars extends StatelessWidget {
  const _ProgressBars({
    required this.count,
    required this.index,
    required this.progress,
  });
  final int count;
  final int index;
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      child: AnimatedBuilder(
        animation: progress,
        builder: (_, _) => Row(
          children: [
            for (var i = 0; i < count; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    borderRadius: BorderRadius.circular(2),
                    value: i < index
                        ? 1
                        : i == index
                        ? progress.value
                        : 0,
                    color: scheme.onSurface,
                    backgroundColor: scheme.outline,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.years,
    required this.year,
    required this.onYear,
  });
  final String title;
  final List<int> years;
  final int year;
  final ValueChanged<int> onYear;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 20),
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleSmall),
        ),
        if (years.length > 1)
          PopupMenuButton<int>(
            icon: const Icon(Icons.calendar_month_outlined),
            initialValue: year,
            onSelected: onYear,
            itemBuilder: (_) => [
              for (final y in years) PopupMenuItem(value: y, child: Text('$y')),
            ],
          ),
        const CloseButton(),
        const SizedBox(width: 4),
      ],
    );
  }
}

/// Lagu yang sedang diputar sebagai latar, dengan tombol bisukan.
class _NowPlayingChip extends StatelessWidget {
  const _NowPlayingChip({
    required this.track,
    required this.muted,
    required this.onMute,
  });
  final Track track;
  final bool muted;
  final VoidCallback onMute;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
      child: Row(
        children: [
          Cover(url: track.thumbnailUrl, size: 32, radius: 4),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${track.title} · ${track.artist}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onMute,
            icon: Icon(
              muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

class _PoweredBy extends StatelessWidget {
  const _PoweredBy({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Satu slide: label kecil berwarna aksen di atas, isi rata kiri.
class _Slide extends StatelessWidget {
  const _Slide({required this.label, required this.children});
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Headline extends StatelessWidget {
  const _Headline(
    this.text, {
    this.size = 40,
    this.maxLines = 3,
    this.accent = false,
  });
  final String text;
  final double size;
  final int maxLines;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Text(
      text,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: accent ? scheme.primary : scheme.onSurface,
        fontSize: size,
        height: 1.1,
        fontWeight: FontWeight.w800,
        letterSpacing: -size / 36,
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body(this.text, {this.accent = false});
  final String text;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodyLarge?.copyWith(
        color: accent
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant,
        height: 1.4,
      ),
    );
  }
}

class _BigCover extends StatelessWidget {
  const _BigCover({required this.url, this.round = false});
  final String? url;
  final bool round;

  @override
  Widget build(BuildContext context) {
    final size = (MediaQuery.sizeOf(context).width * 0.62).clamp(160.0, 280.0);
    return round
        ? ClipOval(
            child: Cover(url: url, size: size, radius: 0),
          )
        : Cover(url: url, size: size, radius: 12);
  }
}

class _CountUp extends StatelessWidget {
  const _CountUp({required this.value});
  final int value;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 1600),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: _Headline(_thousands(v.round()), size: 96, accent: true),
      ),
    );
  }
}

String _thousands(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

class _Ranked extends StatelessWidget {
  const _Ranked({required this.title, required this.rows, this.footer});
  final String title;

  /// (judul, subjudul, cover, putaran, cover bulat)
  final List<(String, String?, String?, int, bool)> rows;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return _Slide(
      label: title,
      children: [
        for (var i = 0; i < rows.length; i++)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Duration(milliseconds: 300 + i * 120),
            curve: Curves.easeOutCubic,
            builder: (_, t, child) => Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, (1 - t) * 16),
                child: child,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  SizedBox(
                    width: 32,
                    child: Text(
                      '${i + 1}',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: i == 0 ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                  ),
                  rows[i].$5
                      ? ClipOval(
                          child: Cover(url: rows[i].$3, size: 56, radius: 0),
                        )
                      : Cover(url: rows[i].$3, size: 56, radius: 6),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rows[i].$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                        if (rows[i].$2 != null)
                          Text(
                            rows[i].$2!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    '${rows[i].$4}×',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (footer != null) ...[const SizedBox(height: 16), _Body(footer!)],
      ],
    );
  }
}

class _Final extends ConsumerWidget {
  const _Final({
    required this.summaryKey,
    required this.data,
    required this.sharing,
    required this.onShare,
    required this.onPlay,
    required this.onReplay,
  });
  final GlobalKey summaryKey;
  final WrappedData data;
  final bool sharing;
  final VoidCallback onShare;
  final VoidCallback onPlay;
  final VoidCallback onReplay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    return _Slide(
      label: s.wrappedSummary,
      children: [
        RepaintBoundary(
          key: summaryKey,
          child: _SummaryCard(data: data, s: s),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: onPlay,
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(s.wrappedPlayTop),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: s.wrappedShare,
              onPressed: sharing ? null : onShare,
              icon: sharing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.share_outlined),
            ),
            IconButton.filledTonal(
              tooltip: s.wrappedReplay,
              onPressed: onReplay,
              icon: const Icon(Icons.replay_rounded),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _Body(s.wrappedThanks),
      ],
    );
  }
}

/// Kartu yang dibagikan sebagai gambar.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.data, required this.s});
  final WrappedData data;
  final S s;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final type = listenerTypeFor(data.topHour).index;
    final label = theme.textTheme.labelMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final item = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurface,
      fontWeight: FontWeight.w600,
    );

    Widget list(String title, List<String> names) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: label),
          const SizedBox(height: 6),
          for (var i = 0; i < names.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '${i + 1}  ${names[i]}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: item,
              ),
            ),
        ],
      ),
    );

    Widget stat(String title, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: label),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: scheme.primary,
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Cover(
                url:
                    data.topArtists.firstOrNull?.coverUrl ??
                    data.topTracks.first.track.coverUrl,
                size: 64,
                radius: 8,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${s.wrapped} ${data.year}', style: label),
                    Text(
                      s.listenerType(type),
                      style: theme.textTheme.titleLarge,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              list(s.topArtists, [for (final a in data.topArtists) a.name]),
              const SizedBox(width: 12),
              list(s.topSongs, [for (final t in data.topTracks) t.track.title]),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              stat(s.minutes, _thousands(data.minutes)),
              stat(
                s.topHourLabel,
                '${data.topHour.toString().padLeft(2, '0')}.00',
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                'YuMusic',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: scheme.primary,
                ),
              ),
              const Spacer(),
              Text(s.poweredBy, style: label),
            ],
          ),
        ],
      ),
    );
  }
}
