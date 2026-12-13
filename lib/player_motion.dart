part of 'now_playing.dart';

/// Paint above the dock and player without intercepting gestures or repainting
/// the album art. A second like redirects the existing wave.
class LikeSurface extends StatefulWidget {
  const LikeSurface({super.key, required this.child});
  final Widget child;
  @override
  State<LikeSurface> createState() => _LikeSurfaceState();
}

class _LikeSurfaceState extends State<LikeSurface>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1160),
  );
  Offset origin = Offset.zero;
  Color tint = _paper;

  void send(Offset point, Color color) {
    final box = context.findRenderObject() as RenderBox;
    origin = box.globalToLocal(point);
    tint = color;
    _clock.forward(from: 0);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      IgnorePointer(
        child: RepaintBoundary(child: CustomPaint(painter: _Ripple(this))),
      ),
    ],
  );
}

void likeRipple(BuildContext context, Color color, [Offset? point]) {
  if (MediaQuery.disableAnimationsOf(context)) return;
  final box = context.findRenderObject() as RenderBox;
  context.findAncestorStateOfType<_LikeSurfaceState>()?.send(
    point ?? box.localToGlobal(box.size.center(Offset.zero)),
    color,
  );
}

class _Ripple extends CustomPainter {
  _Ripple(this.surface) : super(repaint: surface._clock);
  final _LikeSurfaceState surface;

  @override
  void paint(Canvas canvas, Size size) {
    final t = surface._clock.value;
    if (t <= 0 || t >= 1) return;
    final origin = surface.origin;
    final distance = Offset(
      math.max(origin.dx, size.width - origin.dx),
      math.max(origin.dy, size.height - origin.dy),
    ).distance;
    final radius =
        24 + distance * 1.25 * const Cubic(.22, .04, .25, 1).transform(t);
    final gain =
        const Interval(0, .11, curve: Curves.easeOut).transform(t) *
        (1 - const Interval(.32, 1, curve: Curves.easeInOut).transform(t));
    final tint = surface.tint;
    Color light(double opacity) => tint.withValues(alpha: opacity * gain);
    final crest = Color.lerp(tint, _paper, .54)!.withValues(alpha: .33 * gain);
    final shader = RadialGradient(
      colors: [
        light(0),
        light(.03),
        light(.13),
        light(.02),
        light(.12),
        crest,
        light(.1),
        light(0),
      ],
      stops: const [0, .32, .59, .69, .82, .88, .91, 1],
    ).createShader(Rect.fromCircle(center: origin, radius: radius));
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_Ripple old) => old.surface != surface;
}

/// Only the visible button moves. Its layout and hit target stay fixed.
class PlayerButton extends StatefulWidget {
  const PlayerButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.fill,
    this.height = 48,
    this.radius = 32,
    this.playing,
    this.direction = 0,
  });
  final String label;
  final VoidCallback onTap;
  final Widget child;
  final Color? fill;
  final double height;
  final double radius;
  final bool? playing;
  final int direction;

  @override
  State<PlayerButton> createState() => _PlayerButtonState();
}

class _PlayerButtonState extends State<PlayerButton>
    with SingleTickerProviderStateMixin {
  late final _press = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 440),
  );

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _tap() {
    if (widget.playing == null && !MediaQuery.disableAnimationsOf(context)) {
      _press.forward(from: 0);
    }
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final isPlay = widget.playing != null;
    return Tooltip(
      message: widget.label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: widget.label,
        onTap: _tap,
        excludeSemantics: true,
        child: SizedBox(
          height: widget.height,
          child: TextButton(
            onPressed: _tap,
            style:
                TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size(math.min(48, widget.height), widget.height),
                  foregroundColor: _paper,
                  backgroundColor: Colors.transparent,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  splashFactory: NoSplash.splashFactory,
                ).copyWith(
                  overlayColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.focused)
                        ? Colors.white24
                        : states.contains(WidgetState.hovered)
                        ? Colors.white10
                        : Colors.transparent,
                  ),
                ),
            child: TweenAnimationBuilder<double>(
              duration: _motion(context, 570),
              tween: Tween(end: widget.playing == true ? 1.0 : 0.0),
              curve: Curves.easeInOut,
              child: widget.child,
              builder: (_, phase, child) => AnimatedBuilder(
                animation: _press,
                child: child,
                builder: (_, child) {
                  final t = isPlay
                      ? (widget.playing! ? phase : 1 - phase)
                      : _press.value;
                  final squeeze = math.sin(math.pi * (t / .49).clamp(0.0, 1.0));
                  final lift = math.sin(
                    math.pi * ((t - .49) / .51).clamp(0.0, 1.0),
                  );
                  final radius = isPlay
                      ? lerpDouble(
                              widget.height / 2,
                              widget.height * .29,
                              phase,
                            )! -
                            squeeze * 5
                      : widget.radius;
                  return Transform.scale(
                    scaleX: 1 - (isPlay ? .115 : .14) * squeeze + .055 * lift,
                    scaleY: 1 - (isPlay ? .04 : .14) * squeeze + .075 * lift,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: widget.height,
                        minWidth: math.min(48, widget.height),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: widget.fill,
                          borderRadius: BorderRadius.circular(radius),
                        ),
                        child: Align(
                          widthFactor: isPlay || widget.direction != 0
                              ? null
                              : 1,
                          heightFactor: 1,
                          child: Transform.translate(
                            offset: Offset(
                              widget.direction * (5 * squeeze - 2 * lift),
                              0,
                            ),
                            child: child,
                          ),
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
    );
  }
}
