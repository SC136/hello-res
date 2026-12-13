import 'package:flutter/material.dart';
import 'dock_navigation.dart';
import 'music.dart';
import 'widgets.dart';
import 'now_playing.dart';
import 'haptics.dart';
import 'track_swipe.dart';
import 'player_morph.dart';

class Dock extends StatelessWidget {
  const Dock({
    super.key,
    required this.music,
    required this.tab,
    required this.select,
    required this.open,
    this.drag,
    this.anchors,
    this.lifted = false,
  });
  final Music music;
  final int tab;
  final ValueChanged<int> select;
  final VoidCallback open;
  final PlayerDrag? drag;
  final DockAnchors? anchors;
  final bool lifted;

  Widget _part(DockPart part, Widget child) =>
      Opacity(key: anchors?[part], opacity: lifted ? 0 : 1, child: child);
  @override
  Widget build(BuildContext context) {
    final t = music.current;
    final accent = t.color;
    final small = MediaQuery.sizeOf(context).width < 355;
    final thumbnailSize = (46 * MediaQuery.devicePixelRatioOf(context))
        .ceil()
        .clamp(72, 1024);
    return AnimatedContainer(
      key: anchors?[DockPart.shell],
      duration: const Duration(milliseconds: 690),
      curve: curve,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(29),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x70000000),
            offset: Offset(0, 7),
            blurRadius: 28,
          ),
        ],
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(const Color(0xff151518), accent, .18)!,
            const Color(0xff1d1c1f),
          ],
          stops: const [0, .90],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: open,
            onVerticalDragStart: drag?.begin,
            onVerticalDragUpdate: drag?.update,
            onVerticalDragCancel: drag?.cancel,
            onVerticalDragEnd:
                drag?.end ??
                (d) {
                  if ((d.primaryVelocity ?? 0) < -30) open();
                },
            child: TrackSwipe(
              music: music,
              imageFor: (track) {
                final image = track.image;
                return image == null
                    ? null
                    : ResizeImage.resizeIfNeeded(thumbnailSize, null, image);
              },
              builder: (context, preview) {
                final accent = preview.blend((song) => song.color);
                final liked = music.isLiked(preview.prominent);
                final duration = MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : motion;
                return Row(
                  children: [
                    const SizedBox(width: 4),
                    _Record(
                      key: anchors?[DockPart.sleeve],
                      preview: preview,
                      playing: music.playing,
                      showSleeve: !lifted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _part(
                        DockPart.labels,
                        preview.pages(
                          duration: duration,
                          alignment: Alignment.centerLeft,
                          build: (song) => MiniLabels(
                            title: song.title,
                            artist: song.artist,
                          ),
                        ),
                      ),
                    ),
                    if (!small)
                      _part(
                        DockPart.heart,
                        Builder(
                          builder: (origin) => PlayerButton(
                            label: liked ? 'Unlike' : 'Like',
                            onTap: Haptic.like(!music.liked).wrap(() {
                              if (!music.liked) likeRipple(origin, accent);
                              music.toggleLike();
                            }),
                            child: HeartGlyph(
                              liked: liked,
                              size: 21,
                              color: liked ? accent : cream,
                            ),
                          ),
                        ),
                      ),
                    _part(
                      DockPart.play,
                      SizedBox.square(
                        dimension: 44,
                        child: PlayerButton(
                          label: music.playing ? 'Pause' : 'Play',
                          playing: music.playing,
                          height: 44,
                          fill: accent,
                          onTap: Haptic.toggle(
                            !music.playing,
                          ).wrap(music.toggle),
                          child: PlayGlyph(
                            playing: music.playing,
                            size: 25,
                            color: surface,
                          ),
                        ),
                      ),
                    ),
                    _part(
                      DockPart.next,
                      SizedBox(
                        width: 48,
                        child: PlayerButton(
                          label: 'Next track',
                          direction: 1,
                          onTap: Haptic.press.wrap(music.next),
                          child: const Icon(Icons.skip_next_rounded, size: 27),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: _part(
              DockPart.progress,
              _MiniSeek(key: ValueKey(t.id), music: music, accent: accent),
            ),
          ),
          DockNavigation(tab: tab, select: select, accent: accent),
        ],
      ),
    );
  }
}

class _MiniSeek extends StatefulWidget {
  const _MiniSeek({super.key, required this.music, required this.accent});
  final Music music;
  final Color accent;

  @override
  State<_MiniSeek> createState() => _MiniSeekState();
}

class _MiniSeekState extends State<_MiniSeek> {
  double? preview;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final music = widget.music;
      final total = music.duration;
      final enabled = total > Duration.zero;
      return SeekGesture(
        enabled: enabled,
        width: box.maxWidth,
        onPreview: (fraction) => setState(() => preview = fraction),
        onSeek: (fraction) => music.seek(total * fraction),
        child: SizedBox(
          height: 20,
          child: ValueListenableBuilder(
            valueListenable: music.progress,
            builder: (_, pos, _) {
              final value =
                  preview ??
                  (enabled
                      ? (pos.inMicroseconds / total.inMicroseconds).clamp(
                          0.0,
                          1.0,
                        )
                      : 0.0);
              return Stack(
                alignment: Alignment.centerLeft,
                clipBehavior: Clip.none,
                children: [
                  LinearProgressIndicator(
                    value: value,
                    minHeight: 3,
                    borderRadius: BorderRadius.circular(3),
                    color: widget.accent,
                    backgroundColor: Colors.white12,
                  ),
                  Positioned(
                    left: (box.maxWidth - 7) * value,
                    child: CircleAvatar(
                      radius: 3.5,
                      backgroundColor: widget.accent,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
    },
  );
}

class _Record extends StatefulWidget {
  const _Record({
    super.key,
    required this.preview,
    required this.playing,
    required this.showSleeve,
  });
  final bool showSleeve;
  final TrackPreview preview;
  final bool playing;
  @override
  State<_Record> createState() => _RecordState();
}

class _RecordState extends State<_Record> with SingleTickerProviderStateMixin {
  late final rotate = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );
  @override
  void didUpdateWidget(_Record old) {
    super.didUpdateWidget(old);
    _spin();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _spin();
  }

  void _spin() {
    if (widget.playing && !MediaQuery.disableAnimationsOf(context)) {
      if (!rotate.isAnimating) rotate.repeat();
    } else {
      rotate.stop();
    }
  }

  @override
  void dispose() {
    rotate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 60,
    height: 48,
    child: Stack(
      alignment: Alignment.centerLeft,
      children: [
        Positioned(
          right: 0,
          child: RepaintBoundary(
            child: RotationTransition(
              turns: rotate,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24),
                  gradient: const SweepGradient(
                    colors: [
                      Colors.black,
                      Colors.black,
                      Color(0xff59565a),
                      Colors.black,
                      Color(0xff414049),
                      Colors.black,
                    ],
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    for (double i = 18; i <= 42; i += 5)
                      Container(
                        width: i,
                        height: i,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(width: .5, color: Colors.white30),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (widget.showSleeve)
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox.square(
              dimension: 46,
              child: widget.preview.pages(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : motion,
                artwork: true,
                build: (song) => Cover(song, size: 46, radius: 0),
              ),
            ),
          ),
      ],
    ),
  );
}
