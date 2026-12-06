import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../source/music_source.dart';
import 'widgets/home_widgets.dart';
import 'widgets/mini_player.dart';
import 'widgets/track_tile.dart';

void openArtist(BuildContext context, {required String name, String? url}) {
  if (name.trim().isEmpty) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ArtistPage(artist: (name: name, url: url)),
    ),
  );
}

/// Kartu artis bulat di hasil pencarian.
class ArtistCard extends StatelessWidget {
  const ArtistCard(this.artist, {super.key});
  final ArtistLink artist;

  static const _size = 112.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: _size,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => openArtist(context, name: artist.name, url: artist.url),
        child: Column(
          children: [
            ClipOval(
              child: Cover(url: artist.thumbnailUrl, size: _size, radius: 0),
            ),
            const SizedBox(height: 8),
            Text(
              artist.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class ArtistPage extends ConsumerStatefulWidget {
  const ArtistPage({super.key, required this.artist});
  final ArtistRef artist;

  @override
  ConsumerState<ArtistPage> createState() => _ArtistPageState();
}

class _ArtistPageState extends ConsumerState<ArtistPage> {
  static const _collapsed = 5;
  bool _allSongs = false;
  bool _fullAbout = false;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final data = ref.watch(artistProvider(widget.artist));

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(backgroundColor: Colors.transparent),
      bottomNavigationBar: const SafeArea(child: MiniPlayer()),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s.loadFailed),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: () => ref.invalidate(artistProvider(widget.artist)),
                child: Text(s.retry),
              ),
            ],
          ),
        ),
        data: _content,
      ),
    );
  }

  Widget _content(ArtistPageData data) {
    final s = ref.watch(stringsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final handler = ref.read(audioHandlerProvider);
    final profile = data.profile;
    final songs = data.songs;
    final shown = _allSongs ? songs : songs.take(_collapsed).toList();
    final avatar =
        profile?.avatarUrl ?? (songs.isEmpty ? null : songs.first.coverUrl);
    final about = profile?.description.trim() ?? '';

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _Header(
          name: data.name,
          avatarUrl: avatar,
          bannerUrl: profile?.bannerUrl,
          subtitle: (profile?.subscribers ?? -1) > 0
              ? s.subscribers(profile!.subscribers)
              : s.artist,
        ),
        if (songs.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 16, pagePadding, 0),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(s.playAll),
                    onPressed: () => handler.playTracks(songs),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.shuffle_rounded),
                    label: Text(s.shuffle),
                    onPressed: () => handler.playTracks(songs, shuffle: true),
                  ),
                ),
              ],
            ),
          ),
        if (songs.isNotEmpty) ...[
          SectionHeader(s.popularSongs),
          for (var i = 0; i < shown.length; i++)
            TrackTile(
              track: shown[i],
              onTap: () => handler.playTracks(songs, index: i),
            ),
          if (songs.length > _collapsed)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: TextButton(
                  onPressed: () => setState(() => _allSongs = !_allSongs),
                  child: Text(_allSongs ? s.showLess : s.showMore),
                ),
              ),
            ),
        ],
        if (data.albums.isNotEmpty) ...[
          SectionHeader(s.releases),
          CardRow(
            children: [for (final album in data.albums) AlbumCard(album)],
          ),
        ],
        if (about.isNotEmpty) ...[
          SectionHeader(s.aboutArtist),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: pagePadding),
            child: InkWell(
              onTap: () => setState(() => _fullAbout = !_fullAbout),
              child: Text(
                about,
                maxLines: _fullAbout ? null : 4,
                overflow: _fullAbout ? null : TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
            ),
          ),
        ],
        if (songs.isEmpty && data.albums.isEmpty)
          Padding(
            padding: const EdgeInsets.all(pagePadding * 2),
            child: Text(
              s.emptyList,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.avatarUrl,
    required this.bannerUrl,
    required this.subtitle,
  });
  final String name;
  final String? avatarUrl;
  final String? bannerUrl;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final top = MediaQuery.paddingOf(context).top;
    final background = bannerUrl ?? avatarUrl;

    return SizedBox(
      height: 300 + top,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (background != null)
            CachedNetworkImage(
              imageUrl: background,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => const SizedBox.shrink(),
            ),
          // Gambar memudar ke warna latar, supaya teks tetap terbaca.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  scheme.surface.withValues(alpha: 0.35),
                  scheme.surface.withValues(alpha: 0.75),
                  scheme.surface,
                ],
                stops: const [0, 0.6, 1],
              ),
            ),
          ),
          Positioned(
            left: pagePadding,
            right: pagePadding,
            bottom: 0,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ClipOval(child: Cover(url: avatarUrl, size: 96, radius: 0)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
