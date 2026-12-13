import 'package:flutter/material.dart';

import 'haptics.dart';
import 'lyric_sheet.dart';
import 'music.dart';
import 'widgets.dart';

/// A scrollable lyric sheet. Playback ticks only rebuild it on a line change.
class LyricLines extends StatefulWidget {
  const LyricLines({
    super.key,
    required this.music,
    required this.sheet,
    required this.accent,
  });
  final Music music;
  final LyricSheet sheet;
  final Color accent;

  @override
  State<LyricLines> createState() => _LyricLinesState();
}

class _LyricLinesState extends State<LyricLines> {
  final _scroll = ScrollController(keepScrollOffset: false);
  final _viewport = GlobalKey();
  static const _focus = .32;
  late int _active, _center;
  bool _browsing = false;

  List<LyricLine> get lines => widget.sheet.lines;
  bool get reduced => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    _active = widget.sheet.activeIndex(widget.music.position);
    _center = _active < 0 ? 0 : _active;
    if (widget.sheet.synced) widget.music.progress.addListener(_tick);
  }

  @override
  void dispose() {
    widget.music.progress.removeListener(_tick);
    _scroll.dispose();
    super.dispose();
  }

  void _tick() {
    final next = widget.sheet.activeIndex(widget.music.position);
    if (_active == next) return;
    setState(() => _active = next);
    if (!_browsing) _follow();
  }

  void _follow() {
    if (!_scroll.hasClients) return;
    final index = _active < 0 ? 0 : _active;
    final row =
        GlobalObjectKey(lines[index]).currentContext?.findRenderObject()
            as RenderBox?;
    final viewport = _viewport.currentContext?.findRenderObject() as RenderBox?;
    if (row == null || viewport == null || !row.attached || !row.hasSize) {
      // Seek beyond the cache. Re-anchor the two lazy lists at the target
      // instead of estimating offsets from the heights of wrapped lines.
      _scroll.jumpTo(0);
      setState(() => _center = index);
      return;
    }
    final dy = row.localToGlobal(Offset.zero, ancestor: viewport).dy;
    final target = (_scroll.offset + dy - viewport.size.height * _focus).clamp(
      _scroll.position.minScrollExtent,
      _scroll.position.maxScrollExtent,
    );
    if (reduced) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 530),
        curve: curve,
      );
    }
  }

  void _resume() {
    setState(() => _browsing = false);
    _follow();
  }

  Widget _line(int index) {
    final line = lines[index];
    final active = _active == index;
    final timed = line.time != null;
    final canSeek =
        timed &&
        widget.music.duration > Duration.zero &&
        line.time! < widget.music.duration;
    final color = !timed
        ? cream
        : active
        ? widget.accent
        : Colors.white.withValues(
            alpha: _browsing || _active < 0
                ? .72
                : index < _active
                ? (.58 - .09 * (_active - index)).clamp(.18, .58)
                : (.78 - .085 * (index - _active)).clamp(.25, .72),
          );
    final duration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 370);
    return KeyedSubtree(
      key: GlobalObjectKey(line),
      child: line.text.isEmpty
          ? const SizedBox(height: 24)
          : Semantics(
              selected: timed ? active : null,
              button: canSeek,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: !canSeek
                    ? null
                    : () {
                        Haptic.select.fire();
                        widget.music.seek(line.time!);
                        _resume();
                      },
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: timed ? 11 : 5,
                  ),
                  child: AnimatedScale(
                    duration: duration,
                    curve: curve,
                    alignment: Alignment.centerLeft,
                    scale: active || !timed ? 1 : .94,
                    child: AnimatedDefaultTextStyle(
                      duration: duration,
                      curve: curve,
                      style: TextStyle(
                        fontFamily: 'DM Sans',
                        fontWeight: FontWeight.w700,
                        fontSize: timed ? 27 : 23,
                        letterSpacing: timed ? -.95 : -.55,
                        height: 1.23,
                        color: color,
                      ),
                      child:
                          active &&
                              widget.music.wordSync &&
                              line.words.isNotEmpty
                          ? ValueListenableBuilder<Duration>(
                              valueListenable: widget.music.progress,
                              builder: (_, pos, _) => Text.rich(
                                TextSpan(
                                  children: [
                                    for (final word in line.words)
                                      TextSpan(
                                        text: word.$2,
                                        style: TextStyle(
                                          color: word.$1 <= pos
                                              ? widget.accent
                                              : Colors.white54,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            )
                          : Text(line.text),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final synced = widget.sheet.synced;
    final middle = ValueKey(_center);
    return LayoutBuilder(
      builder: (context, box) {
        final anchor = synced ? _focus : 0.0;
        return Stack(
          fit: StackFit.expand,
          children: [
            ShaderMask(
              key: _viewport,
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: [0, .085, .88, 1],
              ).createShader(rect),
              child: NotificationListener<ScrollStartNotification>(
                onNotification: (n) {
                  if (synced && n.dragDetails != null && !_browsing) {
                    setState(() => _browsing = true);
                  }
                  return false;
                },
                child: CustomScrollView(
                  controller: _scroll,
                  anchor: anchor,
                  center: middle,
                  cacheExtent: box.maxHeight,
                  slivers: [
                    if (_center > 0)
                      SliverList.builder(
                        itemCount: _center,
                        itemBuilder: (_, i) => _line(_center - 1 - i),
                      ),
                    SliverPadding(
                      key: middle,
                      padding: EdgeInsets.only(
                        top: synced ? 0 : box.maxHeight * .075,
                        bottom: box.maxHeight * (synced ? 1 - anchor : .13),
                      ),
                      sliver: SliverList.builder(
                        itemCount: lines.length - _center,
                        itemBuilder: (_, i) => _line(_center + i),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_browsing)
              Positioned(
                right: 20,
                bottom: 8,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: widget.accent,
                    foregroundColor: surface,
                  ),
                  onPressed: Haptic.select.wrap(_resume),
                  icon: const Icon(Icons.graphic_eq_rounded, size: 18),
                  label: const Text('Follow song'),
                ),
              ),
          ],
        );
      },
    );
  }
}
