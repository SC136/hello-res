import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

enum DockPart { shell, sleeve, labels, heart, play, next, progress }

/// Measure the real dock on the gesture boundary. Its position depends on the
/// safe area, text scale, max width, and whether the heart fits on this device.
class DockAnchors {
  final root = GlobalKey();
  final _keys = {for (final part in DockPart.values) part: GlobalKey()};
  GlobalKey operator [](DockPart part) => _keys[part]!;

  DockLayout measure() {
    final stack = root.currentContext!.findRenderObject()! as RenderBox;
    final boxes = <DockPart, Rect>{};
    for (final entry in _keys.entries) {
      final box = entry.value.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      boxes[entry.key] =
          box.localToGlobal(Offset.zero, ancestor: stack) & box.size;
    }
    return DockLayout(stack, boxes);
  }
}

class DockLayout {
  DockLayout(this.stack, this.boxes);
  final RenderBox stack;
  final Map<DockPart, Rect> boxes;
  Rect? operator [](DockPart part) => boxes[part];

  Rect get player {
    final dock = boxes[DockPart.shell]!;
    return Rect.fromLTRB(
      dock.left,
      dock.top,
      dock.right,
      boxes[DockPart.progress]!.bottom,
    );
  }
}

abstract interface class PlayerDrag {
  void begin(DragStartDetails details);
  void update(DragUpdateDetails details);
  void end(DragEndDetails details);
  void cancel();
}

/// Puts a shared control on the path between its dock position and its natural
/// layout in Now Playing. The full endpoint is known after layout, including
/// any scrolling or title wrapping. Neither endpoint needs a second layout.
class MovingPart extends SingleChildRenderObjectWidget {
  const MovingPart({
    super.key,
    required this.dock,
    required this.part,
    required this.progress,
    this.alignment = Alignment.center,
    required super.child,
  });

  final DockLayout? dock;
  final DockPart part;
  final double progress;
  final Alignment alignment;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderMovingPart(dock, part, progress, alignment);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderMovingPart renderObject,
  ) {
    renderObject.update(dock, part, progress, alignment);
  }
}

class RenderMovingPart extends RenderProxyBox {
  RenderMovingPart(this._dock, this._part, this._progress, this._alignment);
  DockLayout? _dock;
  DockPart _part;
  double _progress;
  Alignment _alignment;

  void update(
    DockLayout? dock,
    DockPart part,
    double progress,
    Alignment alignment,
  ) {
    if (_dock == dock &&
        _part == part &&
        _progress == progress &&
        _alignment == alignment) {
      return;
    }
    _dock = dock;
    _part = part;
    _progress = progress;
    _alignment = alignment;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final start = _dock?[_part];
    if (_progress < 1 && start != null) {
      final end = localToGlobal(
        _alignment.alongSize(size),
        ancestor: _dock!.stack,
      );
      offset += (_alignment.withinRect(start) - end) * (1 - _progress);
    }
    super.paint(context, offset);
  }
}

class MiniLabels extends StatelessWidget {
  const MiniLabels({
    super.key,
    required this.title,
    required this.artist,
    this.large = false,
  });
  final bool large;
  final String title, artist;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: large ? 18 : 15,
          fontWeight: FontWeight.w700,
          letterSpacing: -.35,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        artist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: large ? 15 : 13,
          color: const Color(0xffd1ccce),
        ),
      ),
    ],
  );
}
