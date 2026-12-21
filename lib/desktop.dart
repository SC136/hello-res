import 'dart:ui' as ui;
import 'package:flutter/material.dart';

import 'music.dart';
import 'now_playing.dart';
import 'player_morph.dart';
import 'track_swipe.dart';
import 'widgets.dart';

const peach = Color(0xffffaf86);

class DesktopRail extends StatelessWidget {
  const DesktopRail({
    super.key,
    required this.music,
    required this.tab,
    required this.select,
    required this.detail,
  });
  final Music music;
  final int tab;
  final bool detail;
  final ValueChanged<int> select;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 1020;
    final playlists = music.playlists;
    final currentRoute = ModalRoute.settingsOf(context)?.name;

    Widget link(
      String label,
      IconData icon,
      VoidCallback action, {
      bool selected = false,
      Widget? cover,
    }) {
      final ink = selected ? peach : const Color(0xffd5d1d1);
      final button = Semantics(
        selected: selected,
        button: true,
        label: compact ? label : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: action,
          child: SizedBox(
            height: 50,
            child: Row(
              mainAxisAlignment: compact
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                if (!compact) const SizedBox(width: 14),
                cover ?? Icon(icon, color: ink, size: 24),
                if (!compact) ...[
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        fontSize: 17,
                        color: ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
      );
      return compact ? Tooltip(message: label, child: button) : button;
    }

    const tabs = [
      ('Home', Icons.home_rounded, Icons.home_outlined),
      ('Search', Icons.search_rounded, Icons.search_rounded),
      ('Library', Icons.library_music_rounded, Icons.library_music_outlined),
    ];
    final stats = currentRoute == '/stats';
    return Container(
      width: compact ? 84 : (width * .18).clamp(226.0, 264.0),
      padding: EdgeInsets.fromLTRB(
        compact ? 12 : 16,
        0,
        compact ? 12 : 16,
        128,
      ),
      decoration: const BoxDecoration(
        color: Color(0xff1b191c),
        border: Border(right: BorderSide(color: Color(0x13ffffff))),
      ),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              primary: false,
              padding: EdgeInsets.zero,
              children: [
                SizedBox(
                  height: desktopHeaderHeight(context),
                  child: Row(
                    mainAxisAlignment: compact
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.start,
                    children: [
                      if (!compact) const SizedBox(width: 10),
                      const _SoundMark(),
                      if (!compact) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text('Hello Res', style: heading(27)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Stack(
                  children: [
                    if (!detail || stats)
                      AnimatedPositioned(
                        duration: desktopMotion(context),
                        curve: curve,
                        left: 0,
                        right: 0,
                        top: (stats ? 3 : tab) * 52.0,
                        child: Container(
                          height: 50,
                          decoration: BoxDecoration(
                            color: peach.withValues(alpha: .13),
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    Column(
                      children: [
                        for (var i = 0; i < tabs.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: link(
                              tabs[i].$1,
                              !detail && tab == i ? tabs[i].$2 : tabs[i].$3,
                              () => select(i),
                              selected: !detail && tab == i,
                            ),
                          ),
                        link(
                          'Listening stats',
                          Icons.bar_chart_rounded,
                          () {
                            if (!stats) music.showStats(context);
                          },
                          selected: stats,
                        ),
                      ],
                    ),
                  ],
                ),
                const Divider(
                  height: 42,
                  indent: 10,
                  endIndent: 10,
                  color: Colors.white12,
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (!compact) ...[
                      const SizedBox(width: 14),
                      Expanded(child: Text('Playlists', style: heading(20))),
                    ],
                    IconButton(
                      onPressed: () => music.newPlaylist(context),
                      tooltip: 'New playlist',
                      color: muted,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                link(
                  'Liked songs',
                  Icons.favorite_border_rounded,
                  () => music.showCollection(
                    context,
                    'Liked songs',
                    music.favorites,
                  ),
                ),
                for (final list in playlists.entries)
                  link(
                    list.key,
                    Icons.queue_music_rounded,
                    () => music.showCollection(
                      context,
                      list.key,
                      list.value,
                      playlist: list.key,
                    ),
                    cover: list.value.isEmpty
                        ? null
                        : Cover(list.value.first, size: 26, radius: 6),
                  ),
              ],
            ),
          ),
          link(
            'Settings',
            Icons.settings_outlined,
            () => music.settings(context),
          ),
        ],
      ),
    );
  }
}

class _SoundMark extends StatelessWidget {
  const _SoundMark();

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final h in [14.0, 28.0, 36.0, 23.0, 12.0])
        Container(
          width: 5,
          height: h,
          margin: const EdgeInsets.symmetric(horizontal: 1.4),
          decoration: BoxDecoration(
            color: peach,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
    ],
  );
}

class DesktopPlayer extends StatefulWidget {
  const DesktopPlayer({
    super.key,
    required this.music,
    required this.anchors,
    required this.open,
    required this.drag,
    required this.lifted,
  });
  final Music music;
  final DockAnchors anchors;
  final VoidCallback open;
  final PlayerDrag drag;
  final bool lifted;
  @override
  State<DesktopPlayer> createState() => _DesktopPlayerState();
}

class _DesktopPlayerState extends State<DesktopPlayer> {
  double _audible = 1;
  Music get m => widget.music;

  Widget _part(DockPart part, Widget child) => Opacity(
    key: widget.anchors[part],
    opacity: widget.lifted ? 0 : 1,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 960;
    final inQueue = ModalRoute.settingsOf(context)?.name == '/queue';
    final accent = Color.lerp(m.studio.color ?? m.current.color, cream, .16)!;
    final tint = Color.lerp(const Color(0xff242327), accent, .055)!;
    final volumeIcon = m.volume == 0
        ? Icons.volume_off_rounded
        : m.volume < .5
        ? Icons.volume_down_rounded
        : Icons.volume_up_rounded;
    return SizedBox(
      key: widget.anchors[DockPart.shell],
      height: 100,
      child: Frosted(
        radius: 24,
        color: tint.withValues(alpha: .78),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Let the sleeve cast a little color through the frosted surface.
            Positioned(
              left: 0,
              top: -40,
              width: 180,
              height: 180,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: Opacity(
                    opacity: .22,
                    child: ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(sigmaX: 54, sigmaY: 54),
                      child: AnimatedSwitcher(
                        duration: desktopMotion(context, 400),
                        child: Cover(
                          m.current,
                          key: ValueKey(m.current.id),
                          size: 180,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 22),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onVerticalDragStart: widget.drag.begin,
                            onVerticalDragUpdate: widget.drag.update,
                            onVerticalDragEnd: widget.drag.end,
                            onVerticalDragCancel: widget.drag.cancel,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: widget.open,
                              child: TrackSwipe(
                                music: m,
                                imageFor: (song) => song.image,
                                builder: (context, preview) => Row(
                                  children: [
                                    _part(
                                      DockPart.sleeve,
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: SizedBox.square(
                                          dimension: compact ? 52 : 64,
                                          child: preview.pages(
                                            artwork: true,
                                            duration: desktopMotion(
                                              context,
                                              320,
                                            ),
                                            build: (song) => Cover(
                                              song,
                                              size: 64,
                                              radius: 0,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: compact ? 10 : 15),
                                    Expanded(
                                      child: _part(
                                        DockPart.labels,
                                        preview.pages(
                                          alignment: Alignment.centerLeft,
                                          duration: desktopMotion(context),
                                          build: (song) => MiniLabels(
                                            title: song.title,
                                            artist: song.artist,
                                            large: true,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        _part(
                          DockPart.heart,
                          PlayerButton(
                            label: m.liked ? 'Unlike' : 'Like',
                            onTap: m.toggleLike,
                            child: HeartGlyph(
                              liked: m.liked,
                              size: 23,
                              color: m.liked ? accent : cream,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: compact ? 5 : 4,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              tooltip: 'Shuffle',
                              isSelected: m.shuffle,
                              onPressed: m.toggleShuffle,
                              icon: Icon(
                                Icons.shuffle_rounded,
                                color: m.shuffle ? accent : muted,
                                size: 22,
                              ),
                            ),
                            SizedBox(width: compact ? 0 : 8),
                            PlayerButton(
                              label: 'Previous track',
                              direction: -1,
                              onTap: m.previous,
                              child: const Icon(
                                Icons.skip_previous_rounded,
                                size: 30,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _part(
                              DockPart.play,
                              SizedBox.square(
                                dimension: 50,
                                child: PlayerButton(
                                  label: m.playing ? 'Pause' : 'Play',
                                  playing: m.playing,
                                  height: 50,
                                  fill: accent,
                                  onTap: m.toggle,
                                  child: PlayGlyph(
                                    playing: m.playing,
                                    size: 27,
                                    color: surface,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _part(
                              DockPart.next,
                              PlayerButton(
                                label: 'Next track',
                                direction: 1,
                                onTap: m.next,
                                child: const Icon(
                                  Icons.skip_next_rounded,
                                  size: 30,
                                ),
                              ),
                            ),
                            SizedBox(width: compact ? 0 : 8),
                            IconButton(
                              tooltip: const [
                                'Repeat off',
                                'Repeat all',
                                'Repeat one',
                              ][m.repeat],
                              onPressed: m.toggleRepeat,
                              icon: Icon(
                                m.repeat == 2
                                    ? Icons.repeat_one_rounded
                                    : Icons.repeat_rounded,
                                color: m.repeat == 0 ? muted : accent,
                                size: 22,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        _SeekBar(
                          key: ValueKey(m.current.id),
                          music: m,
                          accent: accent,
                          anchor: widget.anchors[DockPart.progress],
                          lifted: widget.lifted,
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (!compact)
                          IconButton(
                            tooltip: inQueue ? 'Close queue' : 'Play queue',
                            icon: Icon(
                              Icons.queue_music_rounded,
                              color: inQueue ? accent : cream,
                            ),
                            onPressed: () => inQueue
                                ? Navigator.pop(context)
                                : m.showQueue(context),
                          ),
                        IconButton(
                          tooltip: m.volume == 0 ? 'Unmute' : 'Mute',
                          onPressed: () {
                            if (m.volume > 0) {
                              _audible = m.volume;
                              m.setVolume(0);
                            } else {
                              m.setVolume(_audible);
                            }
                          },
                          icon: Icon(volumeIcon),
                        ),
                        Flexible(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 116),
                            child: _slider(
                              context,
                              value: m.volume,
                              color: cream,
                              label: 'Volume',
                              onChanged: m.setVolume,
                            ),
                          ),
                        ),
                        SizedBox(width: compact ? 4 : 14),
                        IconButton(
                          tooltip: 'Expand player',
                          onPressed: widget.open,
                          icon: const Icon(
                            Icons.open_in_full_rounded,
                            size: 21,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _slider(
  BuildContext context, {
  required double value,
  required String label,
  required Color color,
  required ValueChanged<double>? onChanged,
  ValueChanged<double>? onEnd,
}) => SliderTheme(
  data: SliderTheme.of(context).copyWith(
    trackHeight: 4,
    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
    overlayShape: const RoundSliderOverlayShape(overlayRadius: 11),
    trackShape: const RoundedRectSliderTrackShape(),
    activeTrackColor: color,
    inactiveTrackColor: Colors.white24,
    thumbColor: color,
    overlayColor: color.withValues(alpha: .12),
    trackGap: 0,
  ),
  child: Semantics(
    label: label,
    child: Slider(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      value: value,
      onChanged: onChanged,
      onChangeEnd: onEnd,
    ),
  ),
);

class _SeekBar extends StatefulWidget {
  const _SeekBar({
    super.key,
    required this.music,
    required this.accent,
    required this.anchor,
    required this.lifted,
  });
  final Music music;
  final Color accent;
  final Key anchor;
  final bool lifted;
  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _scrub;
  String _clock(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final total = widget.music.duration;
    return ValueListenableBuilder(
      valueListenable: widget.music.progress,
      builder: (context, position, _) {
        final value =
            _scrub ??
            (total > Duration.zero
                ? (position.inMicroseconds / total.inMicroseconds).clamp(
                    0.0,
                    1.0,
                  )
                : 0.0);
        return Opacity(
          opacity: widget.lifted ? 0 : 1,
          child: DefaultTextStyle(
            style: const TextStyle(
              color: Color(0xffd3cdca),
              fontFamily: 'DM Sans',
              fontSize: 14,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            child: Row(
              children: [
                Text(_clock(_scrub == null ? position : total * value)),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    key: widget.anchor,
                    height: 24,
                    child: _slider(
                      context,
                      label: 'Seek',
                      value: value,
                      color: widget.accent,
                      onChanged: total <= Duration.zero
                          ? null
                          : (v) => setState(() => _scrub = v),
                      onEnd: (v) {
                        setState(() => _scrub = null);
                        widget.music.seek(total * v);
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(_clock(total)),
              ],
            ),
          ),
        );
      },
    );
  }
}
