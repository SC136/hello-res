import 'package:flutter/material.dart';
import 'music.dart';
import 'desktop_home.dart';
import 'haptics.dart';
import 'widgets.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({super.key, required this.music, required this.library});
  final Music music;
  final VoidCallback library;
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  int page = 0;
  final pages = PageController();
  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.music;
    if (desktopLayout(context)) {
      return DesktopHome(music: m, library: widget.library);
    }
    final top = MediaQuery.paddingOf(context).top;
    final wide = MediaQuery.sizeOf(context).width > 780;
    final recent = m.recent;
    final showRecent =
        recent.length >= 3 &&
        (m.phoneCount == 0 || recent.any((t) => t.fromPhone));
    final shelf = showRecent ? recent : m.tracks;
    final liked = m.favorites;
    final songs = liked.isNotEmpty
        ? liked
        : recent.isNotEmpty
        ? recent
        : m.tracks;
    final height =
        (MediaQuery.sizeOf(context).height * .44).clamp(305.0, 430.0) + top;
    final picks = m.tracks.take(5).toList();
    final card = wide ? 182.0 : 152.0;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  controller: pages,
                  itemCount: picks.length,
                  onPageChanged: (i) => setState(() => page = i),
                  itemBuilder: (ctx, i) => _Feature(
                    track: picks[i],
                    index: i,
                    onPlay: Haptic.press.wrap(() => m.play(m.tracks, i)),
                    height: height,
                  ),
                ),
                Positioned(
                  left: 20,
                  right: 14,
                  top: top + 14,
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('For you', style: heading(32)),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Listening stats',
                        onPressed: Haptic.select.wrap(
                          () => m.showStats(context),
                        ),
                        icon: const Icon(Icons.bar_chart_rounded),
                      ),
                      IconButton(
                        tooltip: 'Settings',
                        onPressed: Haptic.select.wrap(
                          () => m.settings(context),
                        ),
                        icon: const Icon(Icons.settings_outlined),
                      ),
                      const SizedBox(width: 4),
                      IconButton.filled(
                        tooltip: 'Import music',
                        onPressed: m.importing
                            ? null
                            : () => m.showImport(context),
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xffffe2cd),
                          foregroundColor: const Color(0xff361b15),
                        ),
                        icon: m.importing
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.add_rounded),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 20,
                  bottom: 8,
                  child: Row(
                    children: [
                      for (int i = 0; i < picks.length; i++)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => pages.animateToPage(
                            i,
                            duration: motion,
                            curve: curve,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(0, 8, 9, 8),
                            child: AnimatedContainer(
                              duration: motion,
                              curve: curve,
                              width: page == i ? 23 : 6,
                              height: 6,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(4),
                                color: page == i ? cream : Colors.white30,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _section(
          showRecent ? 'Recently played' : 'Recently added',
          showRecent
              ? () => m.showCollection(context, 'Recently played', recent)
              : widget.library,
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: card + 57,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              itemCount: shelf.length.clamp(0, 20),
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (_, i) {
                final t = shelf[i];
                return GestureDetector(
                  onTap: Haptic.press.wrap(() => m.play(shelf, i)),
                  onLongPress: Haptic.press.wrap(() => m.showMenu(context, t)),
                  child: SizedBox(
                    width: card,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Cover(t, size: card, radius: 15),
                        const SizedBox(height: 8),
                        Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            letterSpacing: -.4,
                          ),
                        ),
                        Text(
                          t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, color: muted),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        _section(
          liked.isNotEmpty
              ? 'Liked songs'
              : recent.isNotEmpty
              ? 'Recently played'
              : 'All songs',
          () => m.showCollection(
            context,
            liked.isNotEmpty
                ? 'Liked songs'
                : recent.isNotEmpty
                ? 'Recently played'
                : 'All songs',
            songs,
          ),
        ),
        SliverList.builder(
          itemCount: songs.length.clamp(0, 15),
          itemBuilder: (_, i) => TrackRow(
            music: m,
            track: songs[i],
            onTap: () => m.play(songs, i),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: 184 + MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );
  }

  Widget _section(String title, VoidCallback action) => SliverToBoxAdapter(
    child: InkWell(
      onTap: Haptic.select.wrap(action),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 18, 15),
        child: Row(
          children: [
            Expanded(child: Text(title, style: heading(23))),
            const Icon(Icons.chevron_right_rounded, color: muted),
          ],
        ),
      ),
    ),
  );
}

class _Feature extends StatelessWidget {
  const _Feature({
    required this.track,
    required this.index,
    required this.onPlay,
    required this.height,
  });
  final Track track;
  final int index;
  final VoidCallback onPlay;
  final double height;
  @override
  Widget build(BuildContext context) {
    final image = track.image;
    return GestureDetector(
      onTap: onPlay,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: Color.lerp(surface, track.color, .48)!),
          if (image != null)
            Image(
              image: ResizeImage.resizeIfNeeded(1200, null, image),
              alignment: const Alignment(0, -.15),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x81000000),
                  Color(0x11000000),
                  Color(0x220b070a),
                  Color(0xb3121113),
                  surface,
                ],
                stops: [0, .26, .45, .76, 1],
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.graphic_eq_rounded, size: 18),
                    const SizedBox(width: 7),
                    Text(
                      'SPOTLIGHT  0${index + 1}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.35,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            track.title.length > 32
                                ? '${track.title.substring(0, 30)}…'
                                : track.title,
                            style: const TextStyle(
                              fontSize: 66,
                              fontFamily: 'Instrument Serif',
                              fontStyle: FontStyle.italic,
                              height: 1.08,
                              letterSpacing: -2.4,
                              color: cream,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    IconButton.filled(
                      tooltip: 'Play ${track.title}',
                      onPressed: onPlay,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xfffff4e5),
                        foregroundColor: surface,
                        fixedSize: const Size.square(54),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 32),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  [
                    track.artist,
                    if (track.genre.isNotEmpty) track.genre,
                  ].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Color(0xffded8d4),
                    fontSize: 14,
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
