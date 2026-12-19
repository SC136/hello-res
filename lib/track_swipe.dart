import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'haptics.dart';
import 'music.dart';

/// One position drives the artwork, metadata and palette together. A negative
/// displacement reveals the next track at the right edge of the viewport.
class TrackPreview {
  const TrackPreview(this.source, this.destination, this.offset);
  final Track source;
  final Track? destination;
  final double offset;
  double get progress => offset.abs();
  Track get prominent => progress < .5 ? source : destination ?? source;

  Color blend(Color Function(Track) color) {
    final a = color(source);
    return destination == null
        ? a
        : Color.lerp(a, color(destination!), progress)!;
  }

  /// Both pages meet at the moving edge. Replacing the idle switcher during
  /// a drag avoids a second transition when the audio engine confirms a skip.
  Widget pages({
    required Widget Function(Track track) build,
    required Duration duration,
    bool artwork = false,
    bool softenEdge = false,
    Alignment alignment = Alignment.bottomLeft,
  }) {
    final other = destination;
    if (other == null) {
      return AnimatedSwitcher(
        duration: duration,
        switchInCurve: Curves.easeInOut,
        switchOutCurve: Curves.easeInOut,
        layoutBuilder: (child, old) => Stack(
          fit: artwork ? StackFit.expand : StackFit.loose,
          alignment: alignment,
          children: [...old, ?child],
        ),
        child: KeyedSubtree(key: ValueKey(source.id), child: build(source)),
      );
    }
    // Overlap the photos only during the swipe. The incoming edge fades
    // over the outgoing photo, and both endpoints retain their exact crop.
    final overlap = softenEdge ? .64 * progress * (1 - progress) : 0.0;
    Widget page(Track track, double x) {
      final child = RepaintBoundary(child: build(track));
      return FractionalTranslation(
        translation: Offset(x * (artwork ? 1 - overlap : 1.13), 0),
        child: artwork
            ? ClipRect(
                child: Transform.scale(
                  scale: 1 + .09 * x.abs(),
                  alignment: x < 0
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: child,
                ),
              )
            : Opacity(opacity: 1 - .65 * x.abs(), child: child),
      );
    }

    final outgoing = page(source, offset);
    Widget incoming = page(other, offset - offset.sign);
    if (overlap > 0) {
      final edge = offset < 0 ? Alignment.centerLeft : Alignment.centerRight;
      incoming = ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) {
          final start = (1 - progress) * (1 - overlap);
          return LinearGradient(
            begin: edge,
            end: -edge,
            colors: const [Colors.transparent, Colors.white],
            stops: [start, start + overlap],
          ).createShader(rect);
        },
        child: incoming,
      );
    }
    incoming = ExcludeSemantics(child: incoming);
    return ClipRect(
      child: artwork
          ? Stack(fit: StackFit.expand, children: [outgoing, incoming])
          // A two-line title and a short one can have very different heights.
          // Interpolate the space used by the row as the two labels slide.
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  heightFactor: 1 - progress,
                  alignment: Alignment.topLeft,
                  child: SizedBox(width: double.infinity, child: outgoing),
                ),
                Align(
                  heightFactor: progress,
                  alignment: Alignment.bottomLeft,
                  child: SizedBox(width: double.infinity, child: incoming),
                ),
              ],
            ),
    );
  }
}

class TrackSwipe extends StatefulWidget {
  const TrackSwipe({
    super.key,
    required this.music,
    required this.builder,
    this.imageFor,
  });
  final Music music;
  final ImageProvider? Function(Track song)? imageFor;
  final Widget Function(BuildContext context, TrackPreview preview) builder;

  @override
  State<TrackSwipe> createState() => _TrackSwipeState();
}

class _TrackSwipeState extends State<TrackSwipe>
    with SingleTickerProviderStateMixin {
  late final _slide = AnimationController(
    vsync: this,
    lowerBound: -1,
    value: 0,
  );
  Music get music => widget.music;
  Track? _source, _destination;
  int _origin = -1, _target = -1;
  bool _dragging = false, _committed = false;
  double _width = 1;
  int _revision = 0;
  Set<ImageProvider> _nearby = {};

  // Fetch only the two neighboring covers, including their MediaStore colors.
  // When the files become available Music notifies us again for decoding.
  void _warmCovers() {
    final imageFor = widget.imageFor;
    if (imageFor == null || music.queue.length < 2) return;
    final images = <ImageProvider>{
      for (final step in [-1, 1])
        ?imageFor(music.queue[music.adjacentIndex(step)]),
    };
    for (final image in images.difference(_nearby)) {
      unawaited(precacheImage(image, context, onError: (_, _) {}));
    }
    _nearby = images;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _warmCovers();
  }

  @override
  void initState() {
    super.initState();
    music.addListener(_observe);
  }

  @override
  void didUpdateWidget(TrackSwipe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.music != music) {
      oldWidget.music.removeListener(_observe);
      music.addListener(_observe);
      _clear();
      _warmCovers();
    }
  }

  @override
  void dispose() {
    music.removeListener(_observe);
    _slide.dispose();
    super.dispose();
  }

  void _clear() {
    _revision++;
    _source = _destination = null;
    _dragging = _committed = false;
    _slide.value = 0;
  }

  bool get _atSource =>
      music.index == _origin && music.current.id == _source?.id;
  bool get _atTarget =>
      music.index == _target && music.current.id == _destination?.id;

  void _observe() {
    _warmCovers();
    if (_source == null) return;
    // Never apply an old gesture to a new queue or an automatic track change.
    if (_committed && _atTarget) {
      if (!_slide.isAnimating) _clear();
    } else if (!_atSource ||
        (_destination != null &&
            (_target >= music.queue.length ||
                music.queue[_target].id != _destination!.id))) {
      _clear();
    }
  }

  void _begin(DragStartDetails details) {
    if (_committed && !_atTarget) return;
    _revision++;
    if (_committed) _clear();
    _slide.stop();
    _dragging = true;
    _source = music.current;
    _origin = music.index;
    _width = math.max(1, context.size!.width);
  }

  void _move(DragUpdateDetails details) {
    if (!_dragging) return;
    final value = (_slide.value + details.delta.dx / _width).clamp(-1.0, 1.0);
    if (value == 0 || music.queue.length < 2) {
      _destination = null;
      _slide.value = 0;
      return;
    }
    if (_destination == null || value.sign != _slide.value.sign) {
      _target = music.adjacentIndex(value < 0 ? 1 : -1);
      _destination = music.queue[_target];
    }
    _slide.value = value;
  }

  void _cancel() {
    if (_dragging) _settle(false);
  }

  void _end(DragEndDetails details) {
    if (!_dragging) return;
    final v = details.primaryVelocity ?? 0;
    final x = _slide.value;
    final skip = v.abs() > 540
        ? v.sign == x.sign && x.abs() * _width > 18
        : x.abs() >= .25;
    _settle(
      skip &&
          _destination != null &&
          _atSource &&
          _target == music.adjacentIndex(x < 0 ? 1 : -1),
    );
  }

  void _settle(bool skip) {
    if (!_dragging && !_committed) return;
    _dragging = false;
    _committed = skip;
    final end = skip ? _slide.value.sign : 0.0;
    final distance = (end - _slide.value).abs();
    final ms = (510 * math.sqrt(distance)).round();
    final revision = ++_revision;
    _slide
        .animateTo(
          end,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : Duration(milliseconds: ms),
          curve: const Cubic(.22, .72, .20, 1),
        )
        .then<void>((_) {
          if (mounted && revision == _revision && (!skip || _atTarget)) {
            _clear();
          }
        });
    if (skip) {
      Haptic.press.fire();
      // Start the seek on release. Keep both covers alive while the decoder
      // changes tracks so its index event cannot interrupt the slide.
      unawaited(_switch(revision));
    }
  }

  Future<void> _switch(int revision) async {
    await music.switchTrack(_target);
    if (!mounted || revision != _revision || _atTarget) return;
    // A rejected seek (for example a removed file) restores the source.
    _settle(false);
  }

  @override
  Widget build(BuildContext context) => Listener(
    // Flutter ends an accepted drag even on pointer cancellation. Roll the
    // preview back before the recognizer can commit a track change.
    onPointerCancel: (_) => _cancel(),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      dragStartBehavior: DragStartBehavior.down,
      onHorizontalDragStart: _begin,
      onHorizontalDragUpdate: _move,
      onHorizontalDragCancel: _cancel,
      onHorizontalDragEnd: _end,
      child: AnimatedBuilder(
        animation: Listenable.merge([music, _slide]),
        builder: (context, _) {
          final value = _slide.value;
          return widget.builder(
            context,
            TrackPreview(
              _source ?? music.current,
              value == 0 ? null : _destination,
              value,
            ),
          );
        },
      ),
    ),
  );
}
