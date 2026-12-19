import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'haptics.dart';
import 'widgets.dart';

const _tabs = [
  ('Home', Icons.home_outlined),
  ('Search', Icons.search_rounded),
  ('Library', Icons.library_music_outlined),
];

class DockNavigation extends StatefulWidget {
  const DockNavigation({
    super.key,
    required this.tab,
    required this.select,
    required this.accent,
  });

  final int tab;
  final ValueChanged<int> select;
  final Color accent;

  @override
  State<DockNavigation> createState() => _DockNavigationState();
}

class _DockNavigationState extends State<DockNavigation>
    with SingleTickerProviderStateMixin {
  // Measure in tab widths so resizing the dock preserves the selected position.
  late final _position = AnimationController(
    vsync: this,
    upperBound: _tabs.length - 1.0,
    value: widget.tab.toDouble(),
  );
  double? _grabOffset;
  int _lastTick = 0;

  @override
  void didUpdateWidget(DockNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab) {
      _grabOffset = null;
      _settle(widget.tab);
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  void _settle(int tab) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _position.value = tab.toDouble();
    } else {
      _position.animateTo(tab.toDouble(), duration: motion, curve: curve);
    }
  }

  void _begin(double x) {
    _position.stop();
    final offset = x - _position.value;
    // Picking up the edge of the pill must not jump its center to the finger.
    setState(() => _grabOffset = offset.abs() <= .5 ? offset : 0);
    _lastTick = _position.value.round();
    _move(x);
  }

  void _move(double x) {
    final grab = _grabOffset;
    if (grab == null) return;
    _position.value = x - grab;
    final nearest = _position.value.round();
    if (nearest != _lastTick) {
      _lastTick = nearest;
      Haptic.scrub.fire();
    }
  }

  void _finish({bool cancel = false}) {
    if (_grabOffset == null) return;
    setState(() => _grabOffset = null);
    final target = cancel ? widget.tab : _position.value.round();
    if (target == widget.tab) {
      _settle(widget.tab);
    } else {
      // The shell commits the page once. didUpdateWidget settles the pill.
      widget.select(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final dragging = _grabOffset != null;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      height: 44,
      child: LayoutBuilder(
        builder: (context, box) {
          double tabPosition(Offset point) {
            final x = rtl ? box.maxWidth - point.dx : point.dx;
            return x * _tabs.length / box.maxWidth - .5;
          }

          final detector = GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            dragStartBehavior: DragStartBehavior.down,
            onHorizontalDragStart: (d) => _begin(tabPosition(d.localPosition)),
            onHorizontalDragUpdate: (d) => _move(tabPosition(d.localPosition)),
            onHorizontalDragEnd: (_) => _finish(),
            onHorizontalDragCancel: () => _finish(cancel: true),
            child: AnimatedBuilder(
              animation: _position,
              child: FractionallySizedBox(
                widthFactor: 1 / _tabs.length,
                child: AnimatedScale(
                  scale: dragging && !reduced ? 1.035 : 1,
                  curve: curve,
                  duration: reduced
                      ? Duration.zero
                      : const Duration(milliseconds: 260),
                  child: AnimatedContainer(
                    duration: reduced ? Duration.zero : motion,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(40),
                      color: widget.accent.withValues(
                        alpha: dragging ? .22 : .14,
                      ),
                    ),
                  ),
                ),
              ),
              builder: (context, pill) => Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  Align(
                    alignment: AlignmentDirectional(_position.value - 1, 0),
                    child: pill,
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < _tabs.length; i++) _destination(i),
                    ],
                  ),
                ],
              ),
            ),
          );
          // An accepted drag can still get onHorizontalDragEnd on pointer
          // cancellation. Restore the selected tab before that callback.
          return Listener(
            onPointerCancel: (_) => _finish(cancel: true),
            child: detector,
          );
        },
      ),
    );
  }

  Widget _destination(int index) {
    final (label, icon) = _tabs[index];
    final distance = (_position.value - index).abs().clamp(0.0, 1.0);
    final color = Color.lerp(widget.accent, muted, distance);
    return Expanded(
      child: Semantics(
        selected: index == widget.tab,
        button: true,
        child: InkWell(
          onTap: () {
            if (index != widget.tab) Haptic.select.fire();
            widget.select(index);
          },
          borderRadius: BorderRadius.circular(30),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 22, color: color),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      letterSpacing: -.4,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
