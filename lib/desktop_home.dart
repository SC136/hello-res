import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'desktop.dart';
import 'music.dart';
import 'now_playing.dart' show HeartGlyph;
import 'widgets.dart';

class DesktopHome extends StatelessWidget {
  const DesktopHome({super.key, required this.music, required this.library});
  final Music music;
  final VoidCallback library;

  @override
  Widget build(BuildContext context) {
    final recent = music.recent;
    final played = recent.length >= 3;
    final shelf = played ? recent : music.tracks;
    final favorites = music.favorites;
    final songs = favorites.isNotEmpty ? favorites : music.tracks;
    final title = favorites.isNotEmpty ? 'Liked songs' : 'All songs';
    return LayoutBuilder(
      builder: (context, box) {
        final gap = (box.maxWidth * .032).clamp(22.0, 46.0);
        final width = box.maxWidth - 2 * gap;
        final split = width >= 730;
        final short = box.maxHeight < 730;
        final header = desktopHeaderHeight(context);
        final spacing = short
            ? 10.0
            : box.maxHeight < 800
            ? 18.0
            : 26.0;
        final shelfWidth = split
            ? math.min(
                (width - gap - 6) * .60,
                short
                    ? (box.maxHeight - 500).clamp(128.0, 194.0) * 3 + 36
                    : double.infinity,
              )
            : width;
        final count = (shelfWidth / 180).round().clamp(
          3,
          math.max(3, shelf.length),
        );
        final side = (shelfWidth - 18 * (count - 1)) / count;
        final scale = MediaQuery.textScalerOf(context);
        final labels = 15 + scale.scale(18) * 1.25 + scale.scale(15) * 1.25;
        final shelfHeight = side + labels;
        // Keep both artist names and queue controls clear of the transport.
        final lower = math.max(
          shelfHeight + 56,
          split ? (short ? 236.0 : 278.0) : 0.0,
        );
        final available = box.maxHeight - header - spacing - lower - 138;
        final height =
            available.clamp(short ? 182.0 : 214.0, 408.0) +
            math.max(0.0, scale.scale(150) - 150);
        final collection = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Section(
              played ? 'Recently played' : 'Recently added',
              onTap: played
                  ? () =>
                        music.showCollection(context, 'Recently played', recent)
                  : library,
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: shelfHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: math.min(20, shelf.length),
                separatorBuilder: (_, _) => const SizedBox(width: 18),
                itemBuilder: (context, i) => SizedBox(
                  width: side,
                  child: _Sleeve(
                    key: ValueKey(shelf[i].id),
                    song: shelf[i],
                    side: side,
                    onTap: () => music.play(shelf, i),
                    options: () => music.showMenu(context, shelf[i]),
                  ),
                ),
              ),
            ),
          ],
        );
        final queue = _Queue(music: music);
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: gap),
              sliver: SliverToBoxAdapter(
                child: Column(
                  children: [
                    SizedBox(
                      height: header,
                      child: Row(
                        children: [
                          Expanded(child: Text('For you', style: heading(40))),
                          FilledButton.icon(
                            onPressed: music.importing
                                ? null
                                : () => music.showImport(context),
                            icon: const Icon(Icons.add_rounded, size: 22),
                            label: Text(
                              music.importing ? 'Importing…' : 'Add music',
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xff302d30),
                              foregroundColor: cream,
                              textStyle: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                fontFamily: 'DM Sans',
                              ),
                              minimumSize: const Size(0, 44),
                              side: const BorderSide(color: Colors.white12),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (music.tracks.isNotEmpty)
                      SizedBox(
                        height: height,
                        child: _Spotlight(music: music),
                      ),
                    SizedBox(height: spacing),
                    if (split)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: shelfWidth, child: collection),
                          SizedBox(width: gap + 6),
                          Expanded(child: queue),
                        ],
                      )
                    else ...[
                      collection,
                      const SizedBox(height: 20),
                      queue,
                    ],
                    if (music.tracks.length > 3) ...[
                      const SizedBox(height: 24),
                      _Section(
                        title,
                        onTap: () =>
                            music.showCollection(context, title, songs),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
            ),
            if (music.tracks.length > 3)
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: gap - 20),
                sliver: SliverList.builder(
                  itemCount: math.min(12, songs.length),
                  itemBuilder: (_, i) => TrackRow(
                    music: music,
                    track: songs[i],
                    onTap: () => music.play(songs, i),
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 144)),
          ],
        );
      },
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.label, {required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(10),
    onTap: onTap,
    child: SizedBox(
      height: 42,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: heading(27),
            ),
          ),
          const Icon(Icons.arrow_forward_rounded, size: 22, color: muted),
        ],
      ),
    ),
  );
}

class _Spotlight extends StatefulWidget {
  const _Spotlight({required this.music});
  final Music music;
  @override
  State<_Spotlight> createState() => _SpotlightState();
}

class _SpotlightState extends State<_Spotlight> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final m = widget.music;
    final count = math.min(m.tracks.length, 5);
    final index = _page % count;
    final song = m.tracks[index];
    final liked = m.isLiked(song);
    final current = m.current.id == song.id;
    final playing = current && m.playing;
    void move(int by) => setState(() => _page = (index + by) % count);
    void play() {
      if (current) {
        m.toggle();
      } else {
        m.play(m.tracks, index);
      }
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: GestureDetector(
        onHorizontalDragEnd: (event) {
          final speed = event.primaryVelocity ?? 0;
          if (speed.abs() > 80) move(speed < 0 ? 1 : -1);
        },
        child: LayoutBuilder(
          builder: (context, box) {
            final inset = (box.maxWidth * .043).clamp(28.0, 64.0);
            final small = box.maxHeight < 300;
            final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final titleSize = math
                .min(
                  box.maxHeight * .286 / math.max(1.0, textScale),
                  box.maxWidth * 1.38 / math.max(1, song.title.length),
                )
                .clamp(40.0, 104.0);
            return Stack(
              fit: StackFit.expand,
              children: [
                AnimatedSwitcher(
                  duration: desktopMotion(context, 440),
                  layoutBuilder: (child, old) =>
                      Stack(fit: StackFit.expand, children: [...old, ?child]),
                  child: _Backdrop(key: ValueKey(song.id), song: song),
                ),
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: inset,
                  width: box.maxWidth * .57,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (box.maxHeight >= 214)
                        const Row(
                          children: [
                            Icon(
                              Icons.graphic_eq_rounded,
                              size: 21,
                              color: peach,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'SPOTLIGHT',
                              style: TextStyle(
                                fontSize: 13,
                                letterSpacing: 1.6,
                                color: Color(0xffffd5bb),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      SizedBox(height: small ? 6 : 10),
                      AnimatedSwitcher(
                        duration: desktopMotion(context, 320),
                        layoutBuilder: (child, old) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [...old, ?child],
                        ),
                        transitionBuilder: (child, animation) {
                          final tween = Tween<Offset>(
                            begin: const Offset(0, .10),
                            end: Offset.zero,
                          );
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: animation
                                  .drive(CurveTween(curve: curve))
                                  .drive(tween),
                              child: child,
                            ),
                          );
                        },
                        child: Column(
                          key: ValueKey(song.id),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Tooltip(
                              message: song.title,
                              excludeFromSemantics: true,
                              child: Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: titleSize,
                                  height: 1.02,
                                  letterSpacing: -1.6,
                                  color: cream,
                                  fontFamily: 'Instrument Serif',
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              [
                                song.artist,
                                if (song.genre.isNotEmpty) song.genre,
                              ].join('   ·   '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xfff3e6de),
                                height: 1.2,
                                fontSize: 19,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: small ? 20 : 27),
                      Row(
                        children: [
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: cream,
                              foregroundColor: surface,
                              minimumSize: const Size(156, 50),
                              textStyle: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'DM Sans',
                              ),
                            ),
                            onPressed: play,
                            icon: Icon(
                              playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 25,
                            ),
                            label: Text(playing ? 'Pause' : 'Play now'),
                          ),
                          const SizedBox(width: 12),
                          Frosted(
                            child: IconButton(
                              constraints: const BoxConstraints.tightFor(
                                width: 50,
                                height: 50,
                              ),
                              tooltip: liked
                                  ? 'Unlike ${song.title}'
                                  : 'Like ${song.title}',
                              onPressed: () => m.toggleLike(song),
                              icon: HeartGlyph(
                                liked: liked,
                                size: 24,
                                color: liked ? peach : cream,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (count > 1)
                  Positioned(
                    right: 24,
                    bottom: 22,
                    child: Frosted(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Previous spotlight',
                            onPressed: () => move(-1),
                            icon: const Icon(
                              Icons.chevron_left_rounded,
                              size: 25,
                            ),
                          ),
                          for (int i = 0; i < count; i++)
                            AnimatedContainer(
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              duration: desktopMotion(context),
                              curve: curve,
                              width: index == i ? 19 : 6,
                              height: 6,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                color: index == i ? cream : Colors.white38,
                              ),
                            ),
                          IconButton(
                            tooltip: 'Next spotlight',
                            onPressed: () => move(1),
                            icon: const Icon(
                              Icons.chevron_right_rounded,
                              size: 25,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Backdrop extends StatelessWidget {
  const _Backdrop({super.key, required this.song});
  final Track song;
  @override
  Widget build(BuildContext context) {
    final image = song.image;
    final tone = Color.lerp(const Color(0xff100d10), song.color, .11)!;
    return ColoredBox(
      color: tone,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FractionallySizedBox(
            alignment: Alignment.centerRight,
            widthFactor: .80,
            child: image != null
                ? Image(
                    image: ResizeImage.resizeIfNeeded(1600, null, image),
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -.13),
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  )
                : Align(
                    alignment: const Alignment(.55, 0),
                    child: Icon(
                      Icons.album_rounded,
                      size: 230,
                      color: song.color.withValues(alpha: .35),
                    ),
                  ),
          ),
          // Fade the art into its own backing only under the title and controls.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  tone,
                  tone.withValues(alpha: .76),
                  tone.withValues(alpha: 0),
                ],
                stops: const [.22, .37, .71],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Sleeve extends StatefulWidget {
  const _Sleeve({
    super.key,
    required this.song,
    required this.side,
    required this.onTap,
    required this.options,
  });
  final Track song;
  final double side;
  final VoidCallback onTap, options;
  @override
  State<_Sleeve> createState() => _SleeveState();
}

class _SleeveState extends State<_Sleeve> {
  bool hover = false, focus = false;
  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final active = hover || focus;
    return GestureDetector(
      onSecondaryTap: widget.options,
      child: InkWell(
        onHover: (v) => setState(() => hover = v),
        onFocusChange: (v) => setState(() => focus = v),
        onTap: widget.onTap,
        onLongPress: widget.options,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Cover(song, size: widget.side, radius: 16),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: AnimatedSlide(
                    duration: desktopMotion(context, 180),
                    curve: curve,
                    offset: Offset(0, active ? 0 : .2),
                    child: AnimatedOpacity(
                      duration: desktopMotion(context, 160),
                      opacity: active ? 1 : 0,
                      child: const CircleAvatar(
                        radius: 22,
                        backgroundColor: cream,
                        child: Icon(
                          Icons.play_arrow_rounded,
                          color: surface,
                          size: 28,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              song.title,
              style: const TextStyle(
                color: cream,
                fontSize: 18,
                height: 1.25,
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 3),
            Text(
              song.artist,
              style: const TextStyle(color: muted, fontSize: 15, height: 1.25),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _Queue extends StatelessWidget {
  const _Queue({required this.music});
  final Music music;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _Section('Play queue', onTap: () => music.showQueue(context)),
      const SizedBox(height: 8),
      for (int i = 0; i < math.min(3, music.queue.length); i++)
        _entry(context, music.adjacentIndex(i)),
    ],
  );

  Widget _entry(BuildContext context, int slot) {
    final song = music.queue[slot];
    final active = slot == music.index;
    return AnimatedSwitcher(
      duration: desktopMotion(context),
      child: Material(
        key: ValueKey((slot, song.id)),
        color: Colors.transparent,
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          contentPadding: EdgeInsets.zero,
          minTileHeight: MediaQuery.sizeOf(context).height < 730 ? 62 : 76,
          leading: Cover(song, size: 54, radius: 10),
          title: Text(
            song.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: active ? peach : cream,
            ),
          ),
          subtitle: Text(
            song.artist,
            style: const TextStyle(fontSize: 15, color: muted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (active)
                Icon(
                  music.playing
                      ? Icons.graphic_eq_rounded
                      : Icons.volume_up_rounded,
                  color: peach,
                  size: 20,
                ),
              IconButton(
                tooltip: 'Options for ${song.title}',
                onPressed: () => music.showMenu(context, song),
                icon: const Icon(Icons.more_horiz_rounded, color: muted),
              ),
            ],
          ),
          onTap: () => active ? music.toggle() : music.playAt(slot),
        ),
      ),
    );
  }
}
