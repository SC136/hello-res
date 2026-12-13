import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Home loads underneath. Only creating a fresh shell starts the animation.
class Opening extends StatefulWidget {
  const Opening({super.key, required this.child});
  final Widget child;

  @override
  State<Opening> createState() => _OpeningState();
}

class _OpeningState extends State<Opening> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1390),
  );
  bool _done = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) {
      if (mounted && !_done) _clock.forward().whenComplete(_finish);
    });
  }

  void _finish() {
    if (_done || !mounted) return;
    _clock.stop();
    setState(() => _done = true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _clock.stop();
      _done = true;
    }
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
      if (!_done)
        AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark.copyWith(
            systemNavigationBarColor: Colors.transparent,
          ),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _finish,
            child: RepaintBoundary(
              child: CustomPaint(painter: _SleeveOpening(_clock)),
            ),
          ),
        ),
    ],
  );
}

class _SleeveOpening extends CustomPainter {
  _SleeveOpening(this.clock) : super(repaint: clock);
  final Animation<double> clock;
  static const _cream = Color(0xfffff0d5);
  static const _ink = Color(0xff1d1719);
  static const _center = Offset(127, 125.5);
  static final _sleeve = Path()
    ..moveTo(41, 160)
    ..quadraticBezierTo(124, 101, 215, 150)
    ..lineTo(215, 191)
    ..quadraticBezierTo(215, 207, 199, 207)
    ..lineTo(57, 207)
    ..quadraticBezierTo(41, 207, 41, 191)
    ..close();
  static final _opening = Path()
    ..moveTo(46, 143)
    ..lineTo(-100, 320)
    ..lineTo(-100, -300)
    ..lineTo(360, -300)
    ..lineTo(360, 300)
    ..lineTo(210, 130)
    ..cubicTo(163, 100, 97, 106, 46, 143)
    ..close();
  static final _gradient = ui.Gradient.linear(
    const Offset(69, 42),
    const Offset(118, 166),
    const [Color(0xffff9967), Color(0xffff5835), Color(0xffc52325)],
    const [0, .42, 1],
  );

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    if (t >= 1) return;
    final lift = const Interval(
      .04,
      .51,
      curve: Cubic(.5, -.14, .21, 1),
    ).transform(t);
    final release = const Interval(
      .29,
      .68,
      curve: Curves.easeInCubic,
    ).transform(t);
    final open = const Interval(
      .49,
      1,
      curve: Cubic(.56, .01, .23, 1),
    ).transform(t);
    final spin = const Interval(
      .16,
      .86,
      curve: Curves.easeInOutCubic,
    ).transform(t);
    final detail = const Interval(.18, .46, curve: Curves.easeOut).transform(t);
    // Match the 288 dp Android launch drawable and its 384-unit viewport.
    const scale = 288 / 384;
    final angle = (-13 + 13 * lift) * math.pi / 180;
    final disc = _center.translate(0, -52 * lift + 52 * open);
    final hole =
        Offset.lerp(const Offset(128, 93), _center, lift)! + (disc - _center);
    final reach = size.center(Offset.zero).distance / scale + 10;
    final radius = 11 + reach * open;
    final drop = 60 * lift + (reach + 100) * release;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.rotate(angle);
    canvas.translate(-128, -128);
    // Cut through the entire foreground in one clip, exposing live Home.
    if (open > 0) {
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Rect.fromCircle(center: hole, radius: reach + 150))
          ..addOval(Rect.fromCircle(center: hole, radius: radius)),
      );
    }
    final paint = Paint()..color = _cream;
    canvas.drawPaint(paint);
    canvas.save();
    canvas.translate(0, drop);
    canvas.drawPath(_sleeve, paint..color = _ink);
    if (lift < .9) canvas.clipPath(_opening);
    canvas.translate(disc.dx, disc.dy - drop);
    canvas.rotate(math.pi * 1.6 * spin);
    final outer = 83 + (reach - 83) * open;
    canvas.scale(outer / 83);
    canvas.translate(-_center.dx, -_center.dy);
    canvas.drawCircle(_center, 83, paint..shader = _gradient);
    if (detail > 0) {
      final groove = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = _cream.withValues(alpha: .28 * detail);
      for (final r in [48.0, 57.0, 66.0, 75.0]) {
        final bounds = Rect.fromCircle(center: _center, radius: r);
        canvas.drawArc(bounds, -.8, .86, false, groove);
        canvas.drawArc(bounds, 2.34, .86, false, groove);
      }
    }
    canvas.restore();
    if (open == 0) {
      canvas.drawCircle(hole, 11, Paint()..color = _cream);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SleeveOpening old) => old.clock != clock;
}
