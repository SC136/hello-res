import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:path/path.dart' as path;

import 'studio_design.dart';
import 'music.dart';
import 'lyric_store.dart';
import 'lyric_finder.dart';
import 'lyric_lines.dart';
import 'haptics.dart';
import 'player_morph.dart';
import 'track_swipe.dart';
import 'widgets.dart' show Cover, surface, Frosted, desktopLayout;

part 'studio.dart';
part 'studio_art.dart';
part 'lyrics_player.dart';
part 'player_motion.dart';
part 'audio_details.dart';

const _ease = Cubic(.36, .06, .26, 1);
const _paper = Color(0xfffff8f2);

Duration _motion(BuildContext context, int ms) =>
    Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : ms);

/// Two polygons share an edge in the triangle and separate to form the bars.
/// The same interpolation runs in reverse if a tap interrupts the transition.
class PlayGlyph extends StatelessWidget {
  const PlayGlyph({
    super.key,
    required this.playing,
    required this.size,
    required this.color,
  });

  final bool playing;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: playing ? 1.0 : 0.0),
    duration: _motion(context, 520),
    curve: Curves.easeInOut,
    builder: (_, t, _) =>
        CustomPaint(size: Size.square(size), painter: _PlayPainter(t, color)),
  );
}

class _PlayPainter extends CustomPainter {
  const _PlayPainter(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()..color = color;
    final phase = math.sin(math.pi * t);
    final scale =
        size.shortestSide /
        24 *
        (1 + phase * math.sin((t - .57) * math.pi) * .26);
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..rotate(-.16 * phase)
      ..scale(scale)
      ..translate(-12, -12);
    double v(double a, double b) => a + (b - a) * t;
    final symbol = Path()
      ..moveTo(v(6, 5.6), v(3.9, 4.6))
      ..lineTo(v(13.5, 9.4), v(8.1, 4.6))
      ..lineTo(v(13.5, 9.4), v(15.9, 19.4))
      ..lineTo(v(6, 5.6), v(20.1, 19.4))
      ..close()
      ..moveTo(v(13.5, 14.6), v(8.1, 4.6))
      ..lineTo(v(20.5, 18.4), v(12, 4.6))
      ..lineTo(v(20.5, 18.4), v(12, 19.4))
      ..lineTo(v(13.5, 14.6), v(15.9, 19.4))
      ..close();
    canvas.drawPath(symbol, ink);
  }

  @override
  bool shouldRepaint(_PlayPainter old) => t != old.t || color != old.color;
}

class HeartGlyph extends StatelessWidget {
  const HeartGlyph({
    super.key,
    required this.liked,
    required this.size,
    required this.color,
  });

  final bool liked;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: liked ? 1.0 : 0.0),
    duration: _motion(context, 570),
    curve: _ease,
    builder: (_, t, _) => Transform.scale(
      scale: 1 + (liked ? .24 : -.12) * math.sin(t * math.pi),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Icon(Icons.favorite_border_rounded, size: size, color: color),
          if (t > 0)
            ClipRect(
              child: Align(
                alignment: Alignment.bottomCenter,
                widthFactor: 1,
                heightFactor: t,
                child: Icon(Icons.favorite_rounded, size: size, color: color),
              ),
            ),
        ],
      ),
    ),
  );
}

class NowPlaying extends StatefulWidget {
  const NowPlaying({
    super.key,
    required this.music,
    this.lyricStore = const LyricStore(),
    this.design,
    this.collapse,
    this.dock,
    this.expansion = 1,
  });
  final LyricStore lyricStore;
  final StudioDesign? design;
  final VoidCallback? collapse;
  final DockLayout? dock;
  final double expansion;
  final Music music;

  @override
  State<NowPlaying> createState() => NowPlayingState();
}

class NowPlayingState extends State<NowPlaying> with TickerProviderStateMixin {
  late final _reveal = AnimationController(vsync: this)
    ..addListener(() => setState(() {}));
  bool _showLyrics = false;
  double get _mix => _ease.transform(_reveal.value) * extras;

  bool dismissLyrics() {
    if (!_showLyrics) return false;
    _toggleLyrics();
    return true;
  }

  void _toggleLyrics() {
    setState(() => _showLyrics = !_showLyrics);
    _reveal.animateTo(
      _showLyrics ? 1 : 0,
      duration: _motion(context, _showLyrics ? 420 : 340),
    );
  }

  StudioDesign get design => widget.design ?? music.studio;
  Music get music => widget.music;
  double get t => widget.expansion;
  double get labelMotion => t + .68 * t * (1 - t);
  double get extras =>
      const Interval(.58, .98, curve: Curves.easeInOut).transform(t);
  late final _pulse = AnimationController(vsync: this, value: 1);
  Offset? _doubleTap;

  @override
  void dispose() {
    _reveal.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _beat() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    _pulse.duration = const Duration(milliseconds: 850);
    _pulse.forward(from: 0);
  }

  void _like(BuildContext origin, {bool keep = false}) {
    if (!music.liked || keep) {
      likeRipple(origin, _accent(music.current), keep ? _doubleTap : null);
    }
    if (!keep || !music.liked) {
      Haptic.like(!music.liked).fire();
      music.toggleLike();
    }
  }

  Color _accent(Track track) {
    final hue = HSLColor.fromColor(design.color ?? track.color);
    if (design.color != null) {
      final color = design.color!;
      return color.computeLuminance() > .26
          ? color
          : Color.lerp(color, Colors.white, .52)!;
    }
    return hue.withLightness(hue.lightness.clamp(.68, .82)).toColor();
  }

  Color _wash(Track track) => HSLColor.fromColor(design.color ?? track.color)
      .withSaturation(
        design.color == null
            ? .50
            : HSLColor.fromColor(design.color!).saturation,
      )
      .withLightness(
        design.color == null
            ? .09
            : HSLColor.fromColor(design.color!).lightness.clamp(0, .17),
      )
      .toColor();

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: TrackSwipe(
        music: music,
        imageFor: _coverImage,
        builder: (context, preview) {
          final track = music.current;
          final accent = preview.blend(_accent);
          final wash = preview.blend(_wash);
          final glass = Color.lerp(wash, accent, .18)!;
          return LayoutBuilder(
            builder: (context, bounds) {
              final wide =
                  bounds.maxWidth > 660 &&
                  bounds.maxWidth > bounds.maxHeight * 1.04;
              final desktop = wide && desktopLayout(context);
              final compact = bounds.maxHeight < 630;
              final custom = design.style != ArtStyle.immersive;
              final hasStage = custom || _showLyrics || _reveal.value > 0;
              final screen = Offset.zero & bounds.biggest;
              final dock = widget.dock;
              final mini = dock?.player ?? screen;
              final edges = Rect.lerp(mini, screen, t)!;
              final unfold = const Interval(
                0,
                .36,
                curve: Curves.easeInOut,
              ).transform(t);
              final panel = Rect.fromLTRB(
                edges.left,
                edges.top,
                edges.right,
                lerpDouble(mini.bottom, screen.bottom, unfold)!,
              );
              final record = dock?[DockPart.sleeve];
              final sleeve = record == null
                  ? screen
                  : Alignment.centerLeft.inscribe(
                      Size.square(
                        record.width == record.height ? record.width : 46.0,
                      ),
                      record,
                    );
              // Keep the sleeve square at the dock. Once it opens across the
              // player, the image fills its bounds with the same crop as at rest.
              final spread = const Interval(
                .105,
                .42,
                curve: Curves.easeInOut,
              ).transform(t);
              final artwork = Rect.lerp(
                sleeve.translate(0, (panel.top - mini.top) * .72),
                panel,
                spread,
              )!;
              return ColoredBox(
                color: Colors.black.withValues(alpha: .38 * t),
                child: ClipRRect(
                  clipper: _PlayerClip(panel, 28 * (1 - t)),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: wash.withValues(alpha: (t * 24).clamp(0.0, 1.0)),
                      ),
                      Positioned.fromRect(
                        rect: artwork,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            10 * (1 - spread),
                          ),
                          child: GestureDetector(
                            onDoubleTapDown: (details) =>
                                _doubleTap = details.globalPosition,
                            onDoubleTap: () => _like(context, keep: true),
                            child: custom && t >= .72
                                ? ColoredBox(color: wash)
                                : Opacity(
                                    opacity: custom
                                        ? 1 -
                                              const Interval(
                                                .22,
                                                .72,
                                              ).transform(t)
                                        : 1,
                                    child: _Cover(
                                      living:
                                          design.color == null &&
                                          music.living &&
                                          music.playing,
                                      preview: preview,
                                      accent: accent,
                                      wash: wash,
                                      wide: wide,
                                      expansion: t,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      IgnorePointer(
                        child: ColoredBox(
                          color: wash.withValues(
                            alpha: custom ? 0 : _mix * (wide ? .94 : .86),
                          ),
                        ),
                      ),
                      SafeArea(
                        child: SingleChildScrollView(
                          hitTestBehavior: HitTestBehavior.deferToChild,
                          physics: const ClampingScrollPhysics(),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: math.max(
                                0,
                                bounds.maxHeight -
                                    MediaQuery.paddingOf(context).vertical,
                              ),
                            ),
                            child: SizedBox(
                              height: hasStage && !desktop
                                  ? math.max(
                                      (compact ? 490.0 : 560.0) +
                                          math.max(
                                            0,
                                            MediaQuery.textScalerOf(
                                                  context,
                                                ).scale(200) -
                                                200,
                                          ),
                                      bounds.maxHeight -
                                          MediaQuery.paddingOf(
                                            context,
                                          ).vertical,
                                    )
                                  : null,
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  compact ? 14 : 22,
                                  compact ? 2 : 12,
                                  compact ? 14 : 22,
                                  compact ? 10 : 22,
                                ),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Opacity(
                                      opacity: extras,
                                      child: Transform.translate(
                                        offset: Offset(0, panel.top),
                                        child: _header(track),
                                      ),
                                    ),
                                    if (hasStage && !wide)
                                      Expanded(
                                        child: _stage(
                                          preview,
                                          wash,
                                          accent,
                                          custom,
                                        ),
                                      )
                                    else
                                      const SizedBox.shrink(),
                                    Align(
                                      alignment: wide
                                          ? const Alignment(.9, 0)
                                          : Alignment.bottomCenter,
                                      child: SizedBox(
                                        width: desktop
                                            ? math.min(
                                                570,
                                                bounds.maxWidth * .48,
                                              )
                                            : wide
                                            ? math.min(
                                                510,
                                                bounds.maxWidth * .45,
                                              )
                                            : 500,
                                        child: desktop
                                            ? _desktopPanel(
                                                bounds,
                                                preview,
                                                compact,
                                                accent,
                                                glass,
                                              )
                                            : _panel(
                                                preview,
                                                compact,
                                                accent,
                                                glass,
                                              ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (hasStage && wide)
                        Positioned(
                          left: 24,
                          top: 84,
                          bottom: 32,
                          width: bounds.maxWidth * .46,
                          child: _stage(preview, wash, accent, custom),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _stage(TrackPreview preview, Color wash, Color accent, bool custom) {
    final track = music.current;
    final amount = _mix;
    final fade = const Interval(.25, 1).transform(amount);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (custom)
          TickerMode(
            enabled: amount < 1,
            child: Opacity(
              opacity: 1 - const Interval(0, .58).transform(amount),
              child: Transform.scale(
                scale: 1 - .15 * amount,
                child: _art(preview, wash, accent),
              ),
            ),
          ),
        if (_showLyrics || _reveal.value > 0)
          IgnorePointer(
            ignoring: !_showLyrics,
            child: Opacity(
              opacity: fade,
              child: Transform.translate(
                offset: Offset(0, 18 * (1 - fade)),
                child: _LyricsBody(
                  key: ValueKey((track.id, track.modified)),
                  music: music,
                  track: track,
                  store: widget.lyricStore,
                  accent: accent,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _art(TrackPreview preview, Color wash, Color accent) => IgnorePointer(
    child: Opacity(
      opacity: const Interval(.34, .94, curve: Curves.easeInOut).transform(t),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: ClipRect(
          child: preview.pages(
            duration: _motion(context, 440),
            artwork: true,
            build: (song) =>
                _StudioArt(song, design.style, music.playing, wash, accent),
          ),
        ),
      ),
    ),
  );

  Widget _header(Track track) => Row(
    children: [
      PlayerButton(
        label: _showLyrics ? 'Back to player' : 'Collapse player',
        onTap: _showLyrics
            ? _toggleLyrics
            : widget.collapse ?? () => Navigator.maybePop(context),
        child: const Icon(Icons.keyboard_arrow_down_rounded, size: 26),
      ),
      const SizedBox(width: 40),
      const Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'NOW PLAYING',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: _paper,
              fontSize: 11,
              letterSpacing: 1.7,
            ),
          ),
        ),
      ),
      PlayerButton(
        label: 'Open Studio',
        onTap: () async {
          await Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => _Studio(music)));
          if (mounted) setState(() {});
        },
        child: const Icon(Icons.tune_rounded, size: 22),
      ),
      PlayerButton(
        label: 'Song options',
        onTap: Haptic.select.wrap(() => music.showMenu(context, track)),
        child: const Icon(Icons.more_horiz_rounded),
      ),
    ],
  );

  Widget _trackLabels(Track track, bool compact, bool sideBySide) {
    final n = track.title.length;
    final size = n > 36
        ? 31.0
        : n > 21
        ? 39.0
        : n > 12
        ? 50.0
        : 62.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          track.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: design.title.apply(
            TextStyle(
              color: _paper,
              fontSize: lerpDouble(
                compact ? math.min(42, size) : size,
                28,
                sideBySide ? 0 : _mix,
              ),
              height: 1.05,
              letterSpacing: -1.2,
              shadows: const [Shadow(color: Colors.black54, blurRadius: 14)],
            ),
          ),
        ),
        const SizedBox(height: 7),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: Haptic.select.wrap(
            () => music.showArtist(context, track.artist),
          ),
          child: Text(
            track.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: design.artist.apply(
              const TextStyle(
                fontSize: 16,
                color: Color(0xd6fff8f2),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Track? _inspected;
  late Future<Map<String, String>> _details;

  Widget _desktopPanel(
    BoxConstraints bounds,
    TrackPreview preview,
    bool compact,
    Color accent,
    Color glass,
  ) {
    final height = bounds.maxHeight - MediaQuery.paddingOf(context).vertical;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: math.max(0, height - 94)),
      child: Center(
        child: Stack(
          // The transport buttons move in from the bar outside this panel.
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: extras,
                  child: Frosted(
                    radius: 30,
                    color: glass.withValues(alpha: .25),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(
                compact || bounds.maxWidth < 880 ? 18 : 28,
              ),
              child: _panel(preview, compact, accent, glass, sideBySide: true),
            ),
          ],
        ),
      ),
    );
  }

  Widget _panel(
    TrackPreview preview,
    bool compact,
    Color accent,
    Color glass, {
    bool sideBySide = false,
  }) {
    final track = preview.prominent;
    if (_inspected?.id != music.current.id ||
        _inspected?.modified != music.current.modified) {
      _inspected = music.current;
      _details = _readDetails(music.current);
    }
    final liked = music.isLiked(track);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: _labels(
                track,
                preview.pages(
                  duration: _motion(context, 440),
                  build: (song) => _trackLabels(song, compact, sideBySide),
                ),
              ),
            ),
            const SizedBox(width: 10),
            MovingPart(
              dock: widget.dock,
              part: DockPart.heart,
              progress: labelMotion,
              child: Opacity(
                opacity: widget.dock?[DockPart.heart] == null ? extras : 1,
                child: Builder(
                  builder: (origin) => PlayerButton(
                    label: liked ? 'Unlike' : 'Like',
                    fill: glass.withValues(alpha: t),
                    onTap: () => _like(origin),
                    child: HeartGlyph(
                      liked: liked,
                      size: 21 + 2 * t,
                      color: liked
                          ? Color.lerp(track.color, accent, t)!
                          : _paper,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 2 : 11),
        _Timeline(
          key: ValueKey(track.id),
          dock: widget.dock,
          expansion: t,
          music: music,
          accent: accent,
          pulse: _pulse,
        ),
        SizedBox(height: compact ? 8 : 20),
        _transport(
          music,
          compact,
          accent,
          glass,
          t: t,
          extras: extras,
          dock: widget.dock,
          onStart: _beat,
        ),
        SizedBox(height: compact ? 10 : 25),
        Opacity(
          opacity: extras,
          child: Transform.translate(
            offset: Offset(0, 32 * (1 - t)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _pill(
                  Icons.graphic_eq_rounded,
                  _format(track),
                  glass,
                  () => _info(music.current),
                  details: _details,
                ),
                _pill(
                  _showLyrics ? Icons.lyrics_rounded : Icons.lyrics_outlined,
                  'Lyrics',
                  Color.lerp(glass, accent, .36 * _mix)!,
                  _toggleLyrics,
                ),
                _pill(
                  Icons.queue_music_rounded,
                  'Queue',
                  glass,
                  () => music.showQueue(context),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _labels(Track track, Widget full) {
    final mini = widget.dock?[DockPart.labels];
    // Fade through the typeface change instead of stacking two legible titles.
    final outgoing =
        1 - const Interval(.10, .20, curve: Curves.easeIn).transform(t);
    final incoming = const Interval(
      .20,
      .34,
      curve: Curves.easeOut,
    ).transform(t);
    return MovingPart(
      dock: widget.dock,
      part: DockPart.labels,
      progress: labelMotion,
      alignment: Alignment.centerLeft,
      child: Stack(
        alignment: Alignment.centerLeft,
        clipBehavior: Clip.none,
        children: [
          Opacity(
            opacity: incoming,
            child: Transform.scale(
              alignment: Alignment.centerLeft,
              scale: .43 + .57 * labelMotion,
              child: full,
            ),
          ),
          if (mini != null && outgoing > 0)
            Positioned(
              left: 0,
              width: mini.width,
              child: Opacity(
                opacity: outgoing,
                child: Transform.scale(
                  scale: 1 + .32 * t,
                  alignment: Alignment.centerLeft,
                  child: MiniLabels(
                    title: track.title,
                    artist: track.artist,
                    large: desktopLayout(context),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _pill(
    IconData icon,
    String label,
    Color glass,
    VoidCallback onTap, {
    Future<Map<String, String>>? details,
  }) => Flexible(
    child: PlayerButton(
      label: label,
      onTap: Haptic.select.wrap(onTap),
      fill: glass,
      height: 44,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: MediaQuery.sizeOf(context).width < 360 ? 8 : 13,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19),
            const SizedBox(width: 7),
            Flexible(
              child: FutureBuilder<Map<String, String>>(
                key: ValueKey(details),
                future: details,
                builder: (_, snapshot) => FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: desktopLayout(context) ? 15 : 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (snapshot.data?['Bitrate'] case final String rate)
                        Text(
                          rate,
                          style: const TextStyle(
                            fontSize: 10,
                            height: 1.12,
                            color: Colors.white70,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  String _format(Track track) {
    if (track.format.isNotEmpty) return track.format;
    final suffix = path.extension(track.source);
    return suffix.length > 1 && suffix.length <= 6
        ? suffix.substring(1).toUpperCase()
        : 'Audio';
  }

  void _info(Track track) async {
    final duration = music.duration;
    final details = await _details;
    if (!mounted || music.current.id != track.id) return;
    final rows = {
      'Artist': track.artist,
      'Album': track.album,
      'Genre': track.genre,
      'Format': _format(track),
      for (final entry in details.entries)
        if (entry.key != 'Codec' || entry.value != _format(track))
          entry.key: entry.value,
      if (duration > Duration.zero) 'Duration': _time(duration),
    };
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                track.title,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Bricolage',
                ),
              ),
              const SizedBox(height: 14),
              for (final row in rows.entries)
                if (row.value.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 112,
                          child: Text(
                            row.key,
                            style: const TextStyle(color: Colors.white60),
                          ),
                        ),
                        Expanded(child: Text(row.value)),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _transport(
  Music music,
  bool compact,
  Color accent,
  Color glass, {
  double t = 1,
  double extras = 1,
  DockLayout? dock,
  VoidCallback? onStart,
}) {
  final skipHeight = compact ? 48.0 : 55.0;
  final fullHeight = compact ? 55.0 : 65.0;
  final mini = dock?[DockPart.play];
  final lift = Offset(0, 32 * math.sin(math.pi * t));
  Widget extra(Widget child) => Opacity(
    opacity: extras,
    child: Transform.translate(offset: lift, child: child),
  );
  return Row(
    children: [
      Expanded(
        flex: 13,
        child: extra(
          PlayerButton(
            label: music.shuffle ? 'Turn off shuffle' : 'Shuffle',
            onTap: Haptic.toggle(!music.shuffle).wrap(music.toggleShuffle),
            child: Icon(
              Icons.shuffle_rounded,
              color: music.shuffle ? accent : _paper,
              size: 22,
            ),
          ),
        ),
      ),
      const SizedBox(width: 6),
      Expanded(
        flex: 15,
        child: extra(
          PlayerButton(
            label: 'Previous',
            direction: -1,
            onTap: Haptic.press.wrap(music.previous),
            height: skipHeight,
            fill: glass,
            radius: 18,
            child: const Icon(Icons.skip_previous_rounded, size: 26),
          ),
        ),
      ),
      const SizedBox(width: 9),
      Expanded(
        flex: 34,
        child: MovingPart(
          dock: dock,
          part: DockPart.play,
          progress: t,
          child: Transform.translate(
            offset: lift,
            child: SizedBox(
              height: fullHeight,
              child: LayoutBuilder(
                builder: (context, bounds) {
                  return Center(
                    child: SizedBox(
                      width: lerpDouble(mini?.width ?? 44, bounds.maxWidth, t),
                      child: PlayerButton(
                        label: music.playing ? 'Pause' : 'Play',
                        playing: music.playing,
                        onTap: () {
                          Haptic.toggle(!music.playing).fire();
                          if (!music.playing) onStart?.call();
                          music.toggle();
                        },
                        height: lerpDouble(mini?.height ?? 44, fullHeight, t)!,
                        fill: Color.lerp(music.current.color, accent, t),

                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            PlayGlyph(
                              playing: music.playing,
                              size: 25 + 6 * t,
                              color: Color.lerp(
                                surface,
                                const Color(0xff191415),
                                t,
                              )!,
                            ),
                            if (music.busy)
                              const Positioned(
                                bottom: 0,
                                width: 24,
                                child: LinearProgressIndicator(
                                  minHeight: 2,
                                  backgroundColor: Colors.transparent,
                                  color: Colors.black54,
                                  semanticsLabel: 'Loading audio',
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: 9),
      Expanded(
        flex: 15,
        child: MovingPart(
          dock: dock,
          part: DockPart.next,
          progress: t,
          child: Transform.translate(
            offset: lift,
            child: PlayerButton(
              label: 'Next',
              direction: 1,
              onTap: Haptic.press.wrap(music.next),
              height: skipHeight,
              fill: glass.withValues(alpha: t),
              radius: 18,
              child: Icon(Icons.skip_next_rounded, size: 27 - t),
            ),
          ),
        ),
      ),
      const SizedBox(width: 6),
      Expanded(
        flex: 13,
        child: extra(
          PlayerButton(
            label: [
              'Repeat all',
              'Repeat one',
              'Turn off repeat',
            ][music.repeat],
            onTap: Haptic.toggle(music.repeat != 2).wrap(music.toggleRepeat),
            child: Icon(
              music.repeat == 2
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              color: music.repeat == 0 ? _paper : accent,
              size: 22,
            ),
          ),
        ),
      ),
    ],
  );
}

class _PlayerClip extends CustomClipper<RRect> {
  const _PlayerClip(this.panel, this.radius);
  final Rect panel;
  final double radius;
  @override
  RRect getClip(Size size) =>
      RRect.fromRectAndRadius(panel, Radius.circular(radius));
  @override
  bool shouldReclip(_PlayerClip old) =>
      panel != old.panel || radius != old.radius;
}

ImageProvider? _coverImage(Track track) {
  final image = track.image;
  if (image == null || track.demo) return image;
  return ResizeImage(
    image,
    policy: ResizeImagePolicy.fit,
    width: 1440,
    height: 1440,
  );
}

class _Cover extends StatelessWidget {
  final bool living;
  const _Cover({
    required this.living,
    required this.preview,
    required this.accent,
    required this.wash,
    required this.wide,
    required this.expansion,
  });
  final double expansion;
  final TrackPreview preview;
  final Color accent;
  final Color wash;
  final bool wide;

  Widget _image(Track track) {
    final image = _coverImage(track);
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(-.35, -.5),
          radius: .85,
          colors: [accent, wash],
        ),
      ),
      child: Center(
        child: FractionallySizedBox(
          widthFactor: .75,
          child: AspectRatio(
            aspectRatio: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    wash,
                    wash,
                    accent,
                    accent,
                    const Color(0xff211d21),
                    Colors.black87,
                  ],
                  stops: const [0, .032, .034, .31, .313, 1],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return image == null
        ? fallback
        : Image(
            image: image,
            fit: BoxFit.cover,
            alignment: Alignment.center,
            frameBuilder: (context, child, frame, synchronous) => frame == null
                ? FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: Cover(track, size: 46, radius: 0),
                  )
                : child,
            errorBuilder: (_, _, _) => fallback,
            excludeFromSemantics: true,
          );
  }

  @override
  Widget build(BuildContext context) {
    // The photos move under one fixed gradient, keeping the controls and
    // waveform on a continuous wash even with high-contrast album covers.
    final cross = 4 * preview.progress * (1 - preview.progress);
    return ColoredBox(
      color: wash,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FractionallySizedBox(
            alignment: Alignment.topLeft,
            widthFactor: wide ? 1 - .36 * expansion : 1,
            heightFactor: wide ? 1 : 1 - .18 * expansion,
            child: preview.pages(
              duration: _motion(context, 620),
              artwork: true,
              softenEdge: true,
              build: _image,
            ),
          ),
          if (wide)
            Opacity(
              opacity: expansion,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      wash.withValues(alpha: .88),
                      wash,
                    ],
                    stops: const [.25, .49, .64],
                  ),
                ),
              ),
            ),
          Opacity(
            opacity: (expansion * 6).clamp(0, 1),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: wide
                      ? const [0, .24, .65, .9, 1]
                      : [
                          0,
                          .16 + .08 * expansion,
                          .21 + .14 * expansion,
                          .48 + .14 * expansion - .07 * cross,
                          .74 + .08 * expansion - .16 * cross,
                        ],
                  colors: [
                    const Color(0x99080509),
                    Colors.transparent,
                    Colors.transparent,
                    wash.withValues(alpha: wide ? .12 : .89),
                    wash.withValues(alpha: wide ? .2 : 1),
                  ],
                ),
              ),
            ),
          ),
          if (living &&
              expansion == 1 &&
              !MediaQuery.disableAnimationsOf(context))
            IgnorePointer(
              child: _LivingWash(accent, wash, preview.prominent.image),
            ),
        ],
      ),
    );
  }
}

String _time(Duration value) {
  final seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
  return '${value.inMinutes}:$seconds';
}

class _Timeline extends StatefulWidget {
  const _Timeline({
    super.key,
    required this.music,
    required this.accent,
    required this.pulse,
    required this.expansion,
    required this.dock,
  });
  final double expansion;
  final DockLayout? dock;
  final Music music;
  final Color accent;
  final Animation<double> pulse;

  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline>
    with SingleTickerProviderStateMixin {
  Duration? preview;
  // This controller only schedules repaints. The audio clock supplies time.
  late final _frames = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );
  late final _repaint = Listenable.merge([widget.pulse, _frames]);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncFrames();
  }

  @override
  void didUpdateWidget(_Timeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncFrames();
  }

  void _syncFrames() {
    final music = widget.music;
    final run =
        music.playing &&
        !music.busy &&
        music.duration > Duration.zero &&
        preview == null &&
        !MediaQuery.disableAnimationsOf(context);
    if (run && !_frames.isAnimating) {
      _frames.repeat();
    } else if (!run && _frames.isAnimating) {
      _frames.stop();
    }
  }

  @override
  void dispose() {
    _frames.dispose();
    super.dispose();
  }

  void _seek(Duration value) {
    final duration = widget.music.duration;
    if (duration <= Duration.zero) return;
    widget.music.seek(
      value.isNegative
          ? Duration.zero
          : value > duration
          ? duration
          : value,
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.music.duration;
    final enabled = total > Duration.zero;
    return ValueListenableBuilder(
      valueListenable: widget.music.progress,
      builder: (context, Duration position, _) {
        final now = preview ?? position;
        const step = Duration(seconds: 10);
        final before = now < step ? Duration.zero : now - step;
        final after = now + step > total ? total : now + step;
        String seekLabel(Duration time) => '${_time(time)} of ${_time(total)}';
        final t = widget.expansion;
        final mini = widget.dock?[DockPart.progress];
        // Align the wave's center with the mini seek bar. The timestamps
        // travel with the wave and stay below it throughout the drag.
        return MovingPart(
          dock: widget.dock,
          part: DockPart.progress,
          progress: t,
          alignment: Alignment.topCenter,
          child: Transform.translate(
            offset: Offset(0, ((mini?.height ?? 48) - 48) * .5 * (1 - t)),
            child: Column(
              children: [
                Semantics(
                  label: 'Seek',
                  slider: true,
                  enabled: enabled,
                  value: seekLabel(now),
                  increasedValue: enabled ? seekLabel(after) : null,
                  decreasedValue: enabled ? seekLabel(before) : null,
                  onIncrease: enabled
                      ? Haptic.select.wrap(() => _seek(after))
                      : null,
                  onDecrease: enabled
                      ? Haptic.select.wrap(() => _seek(before))
                      : null,
                  child: LayoutBuilder(
                    builder: (_, bounds) {
                      final width = mini?.width ?? bounds.maxWidth;
                      return Transform.scale(
                        scaleX: lerpDouble(width / bounds.maxWidth, 1, t),
                        scaleY: 1,
                        child: MouseRegion(
                          cursor: enabled
                              ? SystemMouseCursors.click
                              : MouseCursor.defer,
                          child: SeekGesture(
                            enabled: enabled,
                            width: bounds.maxWidth,
                            onSeek: (fraction) => _seek(total * fraction),
                            onPreview: (fraction) {
                              setState(
                                () => preview = fraction == null
                                    ? null
                                    : total * fraction,
                              );
                              _syncFrames();
                            },
                            child: RepaintBoundary(
                              child: ValueListenableBuilder(
                                valueListenable: widget.music.waveform,
                                builder: (context, levels, _) =>
                                    TweenAnimationBuilder<double>(
                                      tween: Tween(
                                        begin: 0,
                                        end: levels == null ? 0 : 1,
                                      ),
                                      duration: _motion(context, 810),
                                      curve: Curves.linear,
                                      builder: (_, reveal, _) => CustomPaint(
                                        size: Size(bounds.maxWidth, 48),
                                        painter: _Wave(
                                          _repaint,
                                          widget.music,
                                          now,
                                          total,
                                          Color.lerp(
                                            widget.music.current.color,
                                            widget.accent,
                                            t,
                                          )!,
                                          widget.pulse,
                                          preview != null,
                                          levels,
                                          reveal,
                                          t,
                                        ),
                                      ),
                                    ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Opacity(
                  opacity: const Interval(.5, .90).transform(widget.expansion),
                  child: DefaultTextStyle(
                    style: TextStyle(
                      fontFamily: 'DM Sans',
                      fontSize: desktopLayout(context) ? 14 : 12,
                      fontWeight: FontWeight.w500,
                      color: Colors.white70,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_time(now)),
                        Text(enabled ? _time(total) : '–:––'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Only the color pulses. The silhouette comes from the track's audio.
class _Wave extends CustomPainter {
  _Wave(
    Listenable repaint,
    this.music,
    this.position,
    this.duration,
    this.accent,
    this.pulse,
    this.seeking,
    this.levels,
    this.reveal,
    this.expansion,
  ) : super(repaint: repaint);

  final double expansion;

  final Music music;
  final Duration position;
  final Duration duration;
  final Color accent;
  final Animation<double> pulse;
  final bool seeking;
  final List<double>? levels;
  final double reveal;

  @override
  void paint(Canvas canvas, Size size) {
    final now = seeking ? position : music.playbackPosition;
    final progress = duration > Duration.zero
        ? (now.inMicroseconds / duration.inMicroseconds).clamp(0.0, 1.0)
        : 0.0;
    final paint = Paint()..strokeCap = StrokeCap.round;
    final center = size.height / 2;
    final values = levels;
    final bars = values == null
        ? 0.0
        : math.min(
            const Interval(
              .24,
              .82,
              curve: Curves.easeOut,
            ).transform(expansion),
            const Interval(0, .38).transform(reveal),
          );
    if (bars < 1) {
      // Do not invent audio levels while decoding or on an unsupported file.
      final end = Offset(3 + (size.width - 6) * progress, center);
      // The transport buttons pass over the seek line as it changes sides.
      final crossing =
          const Interval(.03, .14).transform(expansion) *
          (1 - const Interval(.19, .30).transform(expansion));
      final lineOpacity = (1 - bars) * (1 - .78 * crossing);
      paint.strokeWidth = 3;
      paint.color = Colors.white.withValues(
        alpha: (.12 + .18 * expansion) * lineOpacity,
      );
      canvas.drawLine(Offset(3, center), Offset(size.width - 3, center), paint);
      paint.color = accent.withValues(alpha: lineOpacity);
      canvas.drawLine(Offset(3, center), end, paint);
      canvas.drawCircle(end, seeking ? 6 : 3.5, paint);
    }
    if (values == null || bars == 0) return;
    final count = values.length;
    final width = math.min(7.0, size.width * .017);
    final step = size.width / count;
    paint.strokeWidth = lerpDouble(3, width, bars)!;
    final cursor = progress * count;
    final pulsing = pulse.value < 1;
    final stage = math.min(reveal, ((expansion - .22) / .78).clamp(0.0, 1.0));
    for (int i = 0; i < count; i++) {
      final x = (i + .5) * step;
      final fill = (cursor - i).clamp(0.0, 1.0);
      // A travelling spring follows the drag in either direction. A newly
      // decoded waveform uses the same stagger even in an open player.
      final delay = .46 * i / math.max(1, count - 1);

      final phase = ((stage - delay) / .54).clamp(0.0, 1.0);
      final pop = phase == 1
          ? 1.0
          : const Cubic(.26, .02, .27, 1.57).transform(phase);
      final half = math.max(
        .1,
        (size.height - 9 - width) * .5 * values[i] * pop,
      );
      final handle = seeking && i == math.min(count - 1, cursor.floor());
      var played = accent;
      var unplayed = Colors.white30;
      if (pulsing) {
        final distance = i / math.max(1, count - 1);
        final phase = ((pulse.value - .56 * distance) / .44).clamp(0.0, 1.0);
        final beat = math.sin(phase * math.pi);
        played = Color.lerp(accent, _paper, .6 * beat)!;
        unplayed = Color.lerp(unplayed, accent, .4 * beat)!;
      }
      paint.color = handle
          ? _paper
          : fill == 1
          ? played
          : unplayed;
      if (!handle && fill > 0 && fill < 1) {
        // A soft moving edge traverses the whole capsule, including both
        // rounded caps. Only the current bar needs a gradient.
        final radius = half + paint.strokeWidth / 2;
        final feather = math.min(2.5, radius * .24);
        final edge = center + (radius + feather) * (1 - 2 * fill);
        paint.color = Colors.white;
        paint.shader =
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [unplayed, played],
            ).createShader(
              Rect.fromLTRB(
                x - width,
                edge - feather,
                x + width,
                edge + feather,
              ),
            );
      }
      if (bars < 1) {
        paint.color = paint.color.withValues(alpha: paint.color.a * bars);
      }
      canvas.drawLine(
        Offset(x, center - half),
        Offset(x, center + half),
        paint,
      );
      if (paint.shader != null) paint.shader = null;
    }
  }

  @override
  bool shouldRepaint(_Wave old) =>
      old.levels != levels ||
      old.reveal != reveal ||
      old.expansion != expansion ||
      music != old.music ||
      position != old.position ||
      duration != old.duration ||
      accent != old.accent ||
      pulse != old.pulse ||
      seeking != old.seeking;
}

class _LivingWash extends StatefulWidget {
  const _LivingWash(this.accent, this.wash, this.image);
  final Color accent, wash;
  final ImageProvider? image;
  @override
  State<_LivingWash> createState() => _LivingWashState();
}

class _LivingWashState extends State<_LivingWash>
    with SingleTickerProviderStateMixin {
  late final AnimationController clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 16),
  )..repeat(reverse: true);
  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: ClipRect(
      child: AnimatedBuilder(
        animation: clock,
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.transparent,
              Color(0x42ffffff),
              Color(0x1affffff),
            ],
            stops: [0, .55, .82, 1],
          ).createShader(r),
          child: widget.image == null
              ? ColoredBox(color: widget.accent)
              : Image(
                  image: ResizeImage.resizeIfNeeded(5, null, widget.image!),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => ColoredBox(color: widget.wash),
                ),
        ),
        builder: (_, child) => Transform.scale(
          scale: 1.6,
          alignment: Alignment(
            2 * Curves.easeInOut.transform(clock.value) - 1,
            .55,
          ),
          child: child,
        ),
      ),
    ),
  );
}
