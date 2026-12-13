import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'dock.dart';
import 'haptics.dart';
import 'music.dart';
import 'now_playing.dart';
import 'player_morph.dart';
import 'widgets.dart' show surface;

class PlayerLayer extends StatefulWidget {
  const PlayerLayer({
    super.key,
    required this.music,
    required this.tab,
    required this.select,
    required this.child,
  });

  final Music music;
  final int tab;
  final ValueChanged<int> select;
  final Widget child;

  @override
  State<PlayerLayer> createState() => _PlayerLayerState();
}

class _PlayerLayerState extends State<PlayerLayer>
    with SingleTickerProviderStateMixin
    implements PlayerDrag {
  final _anchors = DockAnchors();
  late final _progress = AnimationController(vsync: this);
  // The nav stays put as the expanding player covers it.
  late final _dockOpacity = Tween<double>(begin: 1, end: 0)
      .chain(
        CurveTween(curve: const Interval(.02, .16, curve: Curves.easeInOut)),
      )
      .animate(_progress);
  DockLayout? _dock;
  bool _expanded = false;
  bool _dragging = false;
  bool _settled = true;

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _measure() {
    _progress.stop();
    setState(() {
      _dock = _anchors.measure();
      _settled = false;
    });
  }

  void _open() {
    FocusManager.instance.primaryFocus?.unfocus();
    _measure();
    _settle(true);
  }

  void _close() {
    _measure();
    _settle(false);
  }

  @override
  void begin(DragStartDetails details) {
    _dragging = true;
    _measure();
  }

  @override
  void update(DragUpdateDetails details) {
    if (!_dragging) return;
    final travel = math.max(1.0, _dock!.player.top);
    _progress.value = (_progress.value - details.delta.dy / travel).clamp(0, 1);
  }

  @override
  void end(DragEndDetails details) {
    if (!_dragging) return;
    final speed = details.primaryVelocity ?? 0;
    final open = speed.abs() > 520
        ? speed < 0
        : _progress.value > (_expanded ? .70 : .30);
    _settle(open);
  }

  @override
  void cancel() {
    if (_dragging) _settle(_expanded);
  }

  void _settle(bool open) {
    _dragging = false;
    if (open != _expanded) Haptic.select.fire();
    _expanded = open;
    final target = open ? 1.0 : 0.0;
    final distance = (target - _progress.value).abs();
    final reduced = MediaQuery.disableAnimationsOf(context);
    final duration = reduced || distance == 0
        ? Duration.zero
        : Duration(
            milliseconds: ((open ? 640 : 580) * math.sqrt(distance)).round(),
          );
    _progress
        .animateTo(
          target,
          duration: duration,
          curve: distance > .98
              ? const Cubic(.32, .04, .19, 1)
              : Curves.easeOutCubic,
        )
        .then<void>((_) {
          if (!mounted || _dragging || open != _expanded) return;
          setState(() {
            _settled = true;
            if (!open) _dock = null;
          });
        });
  }

  @override
  Widget build(BuildContext context) {
    final dock = _dock;
    final active = dock != null;
    final covered = active && _settled;
    final showDock = active || MediaQuery.viewInsetsOf(context).bottom < 50;
    final inset = MediaQuery.paddingOf(context).bottom;
    return LikeSurface(
      child: PopScope(
        canPop: !active && widget.tab == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (active) {
            if (_expanded || _dragging) _close();
          } else {
            widget.select(0);
          }
        },
        child: Stack(
          key: _anchors.root,
          fit: StackFit.expand,
          children: [
            ExcludeFocus(
              excluding: active,
              child: ExcludeSemantics(
                excluding: active,
                child: IgnorePointer(
                  ignoring: active,
                  child: TickerMode(
                    enabled: !covered,
                    child: Offstage(
                      offstage: covered,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          RepaintBoundary(child: widget.child),
                          if (showDock) ...[
                            // Fade only the scrolling content. Keep the dock and
                            // the system gesture area clear of moving text.
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: 180 + inset,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: const [
                                        Color(0x00121113),
                                        Color(0x30121113),
                                        Color(0xba121113),
                                        surface,
                                        surface,
                                      ],
                                      stops: [
                                        0,
                                        32 / (180 + inset),
                                        73 / (180 + inset),
                                        126 / (180 + inset),
                                        1,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 12,
                              right: 12,
                              bottom: inset + 12,
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 550,
                                  ),
                                  child: FadeTransition(
                                    opacity: _dockOpacity,
                                    child: Dock(
                                      music: widget.music,
                                      tab: widget.tab,
                                      select: widget.select,
                                      open: _open,
                                      anchors: _anchors,
                                      drag: this,
                                      lifted: active,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (dock != null)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragStart: begin,
                onVerticalDragUpdate: update,
                onVerticalDragEnd: end,
                onVerticalDragCancel: cancel,
                child: IgnorePointer(
                  ignoring: !_settled,
                  child: ExcludeSemantics(
                    excluding: !_settled,
                    child: AnimatedBuilder(
                      animation: _progress,
                      builder: (_, _) => NowPlaying(
                        music: widget.music,
                        dock: dock,
                        expansion: _progress.value,
                        collapse: _close,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
