import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Feedback belongs to the gesture that requested a change. Playback events,
/// restored state, system media buttons and the library scanner stay silent.
enum Haptic {
  select,
  scrub,
  enable,
  disable,
  confirm,
  press;

  static bool enabled = true;
  static const _channel = MethodChannel('dev.swar.hello_res/haptics');
  static Haptic toggle(bool next) => next ? enable : disable;
  static Haptic like(bool next) => next ? confirm : disable;

  void fire() {
    if (enabled && Platform.isAndroid) unawaited(_send());
  }

  Future<void> _send() async {
    try {
      await _channel.invokeMethod<bool>(name);
    } on PlatformException {
      // A missed pulse must never interrupt the gesture.
    } on MissingPluginException {
      // The activity may have detached while playback continues.
    }
  }

  VoidCallback wrap(VoidCallback action) => () {
    fire();
    action();
  };
}

/// Both seek surfaces use the same touch scale. Bucket changes are evaluated
/// only during a drag, independently of playback position or redraws.
class SeekGesture extends StatefulWidget {
  const SeekGesture({
    super.key,
    required this.enabled,
    required this.width,
    required this.onSeek,
    required this.child,
    this.onPreview,
  });

  final bool enabled;
  final double width;
  final ValueChanged<double> onSeek;
  final ValueChanged<double?>? onPreview;
  final Widget child;

  @override
  State<SeekGesture> createState() => _SeekGestureState();
}

class _SeekGestureState extends State<SeekGesture> {
  final _sinceTick = Stopwatch();
  double _position = 0;
  int _mark = 0;

  double _fraction(double x) => (x / widget.width).clamp(0.0, 1.0);
  int get _currentMark => (_position * 20).floor();

  void _begin(DragStartDetails details) {
    _position = _fraction(details.localPosition.dx);
    _mark = _currentMark;
    _sinceTick.stop();
    widget.onPreview?.call(_position);
  }

  void _move(DragUpdateDetails details) {
    _position = _fraction(details.localPosition.dx);
    if (_mark != _currentMark) {
      _mark = _currentMark;
      if (!_sinceTick.isRunning || _sinceTick.elapsedMilliseconds >= 85) {
        Haptic.scrub.fire();
        _sinceTick
          ..reset()
          ..start();
      }
    }
    widget.onPreview?.call(_position);
  }

  void _commit(double fraction) {
    if (!_sinceTick.isRunning || _sinceTick.elapsedMilliseconds >= 85) {
      Haptic.select.fire();
    }
    _sinceTick.stop();
    widget.onSeek(fraction);
    widget.onPreview?.call(null);
  }

  void _cancel() {
    _sinceTick.stop();
    widget.onPreview?.call(null);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled && widget.width > 0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTapUp: enabled ? (d) => _commit(_fraction(d.localPosition.dx)) : null,
      onHorizontalDragStart: enabled ? _begin : null,
      onHorizontalDragUpdate: enabled ? _move : null,
      onHorizontalDragEnd: enabled ? (_) => _commit(_position) : null,
      onHorizontalDragCancel: enabled ? _cancel : null,
      child: widget.child,
    );
  }
}
