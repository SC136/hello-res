part of 'now_playing.dart';

class _StudioArt extends StatelessWidget {
  const _StudioArt(
    this.track,
    this.style,
    this.playing,
    this.wash,
    this.accent,
  );
  final Track track;
  final ArtStyle style;
  final bool playing;
  final Color wash, accent;

  @override
  Widget build(BuildContext context) {
    final image = _coverImage(track);
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [accent, _paper, track.color, accent],
        ),
      ),
    );
    final art = image == null
        ? fallback
        : Image(
            image: image,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
            excludeFromSemantics: true,
          );
    return RepaintBoundary(
      child: switch (style) {
        ArtStyle.immersive => art,
        ArtStyle.cookie => Center(
          child: AspectRatio(aspectRatio: 1, child: _CookieArt(playing, art)),
        ),
        ArtStyle.type => ClipRect(
          child: CustomPaint(
            foregroundPainter: _TitleMask(track.title, wash),
            child: Stack(
              fit: StackFit.expand,
              children: [
                art,
                ColoredBox(color: accent.withValues(alpha: .16)),
              ],
            ),
          ),
        ),
      },
    );
  }
}

class _CookieArt extends StatefulWidget {
  const _CookieArt(this.playing, this.art);
  final bool playing;
  final Widget art;
  @override
  State<_CookieArt> createState() => _CookieArtState();
}

class _CookieArtState extends State<_CookieArt>
    with SingleTickerProviderStateMixin {
  late final spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_CookieArt old) {
    super.didUpdateWidget(old);
    if (old.playing != widget.playing) _sync();
  }

  void _sync() {
    if (widget.playing && !MediaQuery.disableAnimationsOf(context)) {
      if (!spin.isAnimating) spin.repeat();
    } else {
      spin.stop();
    }
  }

  @override
  void dispose() {
    spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: _Scallop(spin),
    child: RepaintBoundary(child: widget.art),
  );
}

class _Scallop extends CustomClipper<Path> {
  _Scallop(this.turns) : super(reclip: turns);
  final Animation<double> turns;
  @override
  Path getClip(Size size) {
    final c = size.center(Offset.zero);
    final rotation = turns.value * 2 * math.pi;
    final p = Path();
    for (int i = 0; i < 360; i++) {
      final a = i * math.pi / 180;
      final r = size.shortestSide * (.469 + .029 * math.cos(12 * a));
      final point = c + Offset.fromDirection(a + rotation, r);
      if (i == 0) {
        p.moveTo(point.dx, point.dy);
      } else {
        p.lineTo(point.dx, point.dy);
      }
    }
    return p..close();
  }

  @override
  bool shouldReclip(_Scallop old) => old.turns != turns;
}

// Punch all rows through a single opaque layer so one continuous photo
// spans the title. Split only between graphemes, preferring nearby spaces.
class _TitleMask extends CustomPainter {
  const _TitleMask(this.title, this.wash);
  final String title;
  final Color wash;
  List<String> _lines(Size size) {
    final text = title.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    final chars = (text.isEmpty ? '♪' : text).characters.take(160).toList();
    final rows = math
        .sqrt(chars.length * size.height / size.width * .8)
        .round()
        .clamp(1, 7);
    final lines = <String>[];
    for (int i = rows; i > 1 && chars.length > 1; i--) {
      final target = (chars.length / i).round().clamp(1, chars.length - 1);
      var end = target;
      for (int d = 0; d <= target * .45; d++) {
        if (target + d < chars.length && chars[target + d] == ' ') {
          end = target + d;
          break;
        }
        if (target - d > 0 && chars[target - d] == ' ') {
          end = target - d;
          break;
        }
      }
      lines.add(chars.take(end).join().trim());
      chars.removeRange(0, end);
      if (chars.firstOrNull == ' ') chars.removeAt(0);
    }
    if (chars.isNotEmpty) lines.add(chars.join());
    return lines;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final lines = _lines(size);
    final h = size.height / lines.length;
    canvas.saveLayer(bounds, Paint());
    canvas.drawRect(bounds, Paint()..color = wash);
    for (final (i, line) in lines.indexed) {
      final latin = RegExp(r'^[A-Z0-9 ]+$').hasMatch(line);
      final painter = TextPainter(
        text: TextSpan(
          text: line,
          style: TextStyle(
            fontFamily: 'Bricolage',
            fontSize: 100,
            fontVariations: const [
              FontVariation('wght', 800),
              FontVariation('opsz', 96),
            ],
            letterSpacing: latin ? -3 : 0,
            foreground: Paint()..blendMode = BlendMode.dstOut,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final baseline = painter.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      canvas.save();
      canvas.translate(0, i * h);
      canvas.scale(
        size.width / math.max(1, painter.width),
        h / (latin ? 71 : painter.height),
      );
      painter.paint(canvas, Offset(0, latin ? 68.5 - baseline : 0));
      canvas.restore();
      painter.dispose();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TitleMask old) => old.title != title || old.wash != wash;
}
