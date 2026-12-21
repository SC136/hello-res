part of 'music.dart';

String _elapsed(int ms) {
  final time = Duration(milliseconds: ms);
  if (time.inHours > 0) return '${time.inHours}h ${time.inMinutes % 60}m';
  if (time.inMinutes > 0) return '${time.inMinutes}m ${time.inSeconds % 60}s';
  if (ms > 0 && ms < 1000) return '<1s';
  return '${time.inSeconds}s';
}

void _listeningPage(BuildContext context, Music music, {String? artist}) {
  music.listening.checkpoint();
  music.navigation.push(
    context,
    artist == null ? '/stats' : '/artist',
    music,
    (_) => _ListeningPage(music, artist),
  );
}

class _ListeningPage extends StatefulWidget {
  const _ListeningPage(this.music, this.artist);
  final Music music;
  final String? artist;
  @override
  State<_ListeningPage> createState() => _ListeningPageState();
}

class _ListeningPageState extends State<_ListeningPage> {
  Music get m => widget.music;
  Timer? timer;
  int offset = 0;
  int? selected;
  bool monthly = false;
  bool all = false;
  Future<File?>? portrait;
  @override
  void initState() {
    super.initState();
    if (widget.artist != null && m.photos) {
      portrait = Portraits.find(widget.artist!);
    }
    timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (m.playing && ModalRoute.of(context)?.isCurrent == true) {
        m.listening.checkpoint();
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Widget section(String title, [Widget? action]) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 22, 12, 10),
    child: Row(
      children: [
        Expanded(child: Text(title, style: heading(23))),
        ?action,
      ],
    ),
  );

  Widget songs(List<Track> tracks) => SliverList.builder(
    itemCount: tracks.length,
    itemBuilder: (_, i) =>
        TrackRow(music: m, track: tracks[i], onTap: () => m.play(tracks, i)),
  );

  @override
  Widget build(BuildContext context) {
    final name = widget.artist;
    return Scaffold(
      backgroundColor: surface,
      body: SafeArea(
        top: false,
        child: CustomScrollView(
          slivers: [
            if (name != null) ...artist(name) else ...stats(),
            const SliverToBoxAdapter(child: SizedBox(height: 184)),
          ],
        ),
      ),
    );
  }

  List<Widget> artist(String name) {
    final tracks = m.tracks
        .where((t) => t.artist.toLowerCase() == name.toLowerCase())
        .toList();
    if (tracks.isEmpty) {
      return [
        SliverAppBar(title: Text(name)),
        const SliverToBoxAdapter(
          child: Center(child: Text('No songs on this device')),
        ),
      ];
    }
    final totals = m.listening.totals();
    int time(Track t) => totals[t.id] ?? 0;
    final top = tracks.where((t) => time(t) > 0).toList()
      ..sort((a, b) => time(b).compareTo(time(a)));
    final albums = <String, List<Track>>{};
    for (final t in tracks) {
      (albums[t.album] ??= []).add(t);
    }
    final hero = top.firstOrNull ?? tracks.first;
    final image = hero.image;
    final accent = Color.lerp(hero.color, cream, .26)!;
    final sum = tracks.fold<int>(0, (v, t) => v + time(t));
    final recent = m.recent
        .where((t) => t.artist.toLowerCase() == name.toLowerCase())
        .toList();
    final albumList = albums.entries.toList();
    final ranked = top.isNotEmpty && !all;
    final list = ranked ? top.take(5).toList() : tracks;
    return [
      SliverAppBar(
        pinned: true,
        expandedHeight: (MediaQuery.sizeOf(context).height * .51)
            .clamp(305, 480)
            .toDouble(),
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        leading: closeButton(),
        flexibleSpace: LayoutBuilder(
          builder: (ctx, box) {
            final collapsed =
                box.maxHeight < MediaQuery.paddingOf(ctx).top + 112;
            return FlexibleSpaceBar(
              titlePadding: const EdgeInsets.fromLTRB(58, 0, 18, 15),
              title: AnimatedOpacity(
                opacity: collapsed ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: Text(
                  name,
                  style: heading(21),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              background: FutureBuilder<File?>(
                future: portrait,
                builder: (_, snap) {
                  final file = snap.data;
                  final source = file == null ? image : FileImage(file);
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: hero.color.withValues(alpha: .34)),
                      if (source != null)
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 550),
                          child: Image(
                            key: ValueKey(source),
                            image: ResizeImage.resizeIfNeeded(
                              1000,
                              null,
                              source,
                            ),
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                            alignment: const Alignment(0, -.32),
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black38,
                              Colors.transparent,
                              Color(0x99000000),
                              surface,
                            ],
                            stops: [0, .32, .78, 1],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 18,
                        right: 18,
                        bottom: 8,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              file != null
                                  ? 'ARTIST   /   DEEZER'
                                  : 'ARTIST   /   LIBRARY',
                              style: TextStyle(
                                color: accent,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 2,
                              ),
                            ),
                            Transform.rotate(
                              angle: -.055,
                              child: SizedBox(
                                height: 110,
                                width: double.infinity,
                                child: FittedBox(
                                  alignment: Alignment.centerLeft,
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    name,
                                    style: const TextStyle(
                                      fontFamily: 'Allison',
                                      fontSize: 108,
                                      color: cream,
                                      height: 1.08,
                                      shadows: [
                                        Shadow(
                                          color: Colors.black54,
                                          blurRadius: 14,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
      SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        '${tracks.length} ${tracks.length == 1 ? "song" : "songs"}',
                        '${albums.length} ${albums.length == 1 ? "album" : "albums"}',
                        if (sum > 0) '${_elapsed(sum)} played',
                      ].join('  ·  '),
                      style: const TextStyle(color: muted),
                    ),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: surface,
                    ),
                    onPressed: Haptic.press.wrap(() => m.play(tracks, 0)),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Play all'),
                  ),
                ],
              ),
            ),
            section('Discography'),
            SizedBox(
              height: 175,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                scrollDirection: Axis.horizontal,
                itemCount: albumList.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (_, i) {
                  final album = albumList[i];
                  return InkWell(
                    onTap: Haptic.select.wrap(
                      () => m.showCollection(context, album.key, album.value),
                    ),
                    child: SizedBox(
                      width: 128,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Cover(album.value.first, size: 128, radius: 15),
                          const SizedBox(height: 7),
                          Text(
                            album.key,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              height: 1.15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            section(
              ranked ? 'Top tracks' : 'Songs',
              top.isEmpty
                  ? null
                  : TextButton(
                      onPressed: () => setState(() => all = !all),
                      child: Text(all ? 'Top tracks' : 'All songs'),
                    ),
            ),
          ],
        ),
      ),
      songs(list),
      if (recent.isNotEmpty) ...[
        SliverToBoxAdapter(child: section('Recently played')),
        songs(recent.take(5).toList()),
      ],
    ];
  }

  Widget closeButton() => IconButton.filledTonal(
    tooltip: 'Back',
    onPressed: () => Navigator.pop(context),
    style: IconButton.styleFrom(
      backgroundColor: Colors.black38,
      foregroundColor: cream,
    ),
    icon: const Icon(Icons.arrow_back_rounded),
  );

  static const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  String label(DateTime day) => '${day.day} ${months[day.month - 1]}';

  List<Widget> stats() {
    final desktop = desktopLayout(context);
    final now = DateTime.now();
    final first = monthly
        ? DateTime(now.year, now.month - offset)
        : DateTime(now.year, now.month, now.day - 6 - 7 * offset);
    final days = List.generate(
      monthly ? DateTime(first.year, first.month + 1, 0).day : 7,
      (i) => DateTime(first.year, first.month, first.day + i),
    );
    final values = days.map(m.listening.dayTotal).toList();
    final peak = values.reduce((a, b) => a > b ? a : b);
    final day = selected != null && selected! < days.length ? selected : null;
    final totals = m.listening.totals(day == null ? days : [days[day]]);
    final sum = totals.values.fold<int>(0, (a, b) => a + b);
    final tracks = m.tracks.where((t) => totals.containsKey(t.id)).toList()
      ..sort((a, b) => totals[b.id]!.compareTo(totals[a.id]!));
    final names = <String, String>{};
    final artists = <String, int>{};
    for (final track in tracks) {
      final key = track.artist.toLowerCase();
      names[key] = track.artist;
      artists[key] = (artists[key] ?? 0) + totals[track.id]!;
    }
    final ranks = artists.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final accent = Color.lerp(m.current.color, cream, .24)!;
    final range = monthly
        ? '${months[first.month - 1]} ${first.year}'
        : '${label(first)} – ${label(days.last)}';
    void move(int delta) => setState(() {
      offset += delta;
      selected = null;
    });
    return [
      SliverAppBar(
        pinned: true,
        backgroundColor: surface,
        leading: closeButton(),
        expandedHeight: desktop ? 96 : 130,
        flexibleSpace: FlexibleSpaceBar(
          titlePadding: const EdgeInsets.only(left: 58, bottom: 14),
          title: Text('Listening stats', style: heading(22)),
        ),
        actions: [
          IconButton(
            tooltip: 'Share recap',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () {
              m.listening.checkpoint();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RecapPage(
                    log: m.listening,
                    tracks: m.tracks.toList(),
                    start: day == null ? first : days[day],
                    end: day == null ? days.last : days[day],
                    monthly: monthly,
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Timeline',
            onPressed: () => m.timeline(context),
            icon: const Icon(Icons.history_rounded),
          ),
        ],
      ),
      SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  color: desktop ? const Color(0xff211f21) : null,
                  gradient: desktop
                      ? null
                      : LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color.lerp(surface, accent, .26)!,
                            const Color(0xff211f21),
                          ],
                        ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          for (final month in [false, true])
                            Expanded(
                              child: TextButton(
                                style: TextButton.styleFrom(
                                  backgroundColor: monthly == month
                                      ? accent
                                      : Colors.transparent,
                                  foregroundColor: monthly == month
                                      ? surface
                                      : cream,
                                ),
                                onPressed: Haptic.select.wrap(
                                  () => setState(() {
                                    monthly = month;
                                    offset = 0;
                                    selected = null;
                                  }),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(month ? 'Month' : '7 days'),
                                ),
                              ),
                            ),
                          IconButton(
                            tooltip: 'Previous period',
                            onPressed: () => move(1),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          IconButton(
                            tooltip: 'Next period',
                            onPressed: offset == 0 ? null : () => move(-1),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        day == null ? range : label(days[day]),
                        style: const TextStyle(color: cream),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(_elapsed(sum), style: heading(46)),
                      ),
                      if (tracks.isNotEmpty)
                        Text(
                          '${tracks.length} ${tracks.length == 1 ? "song" : "songs"}  ·  ${ranks.length} ${ranks.length == 1 ? "artist" : "artists"}',
                          style: const TextStyle(color: Colors.white70),
                        ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 112,
                        child: LayoutBuilder(
                          builder: (_, box) => GestureDetector(
                            onHorizontalDragUpdate: (details) {
                              final i =
                                  (details.localPosition.dx /
                                          box.maxWidth *
                                          days.length)
                                      .floor()
                                      .clamp(0, days.length - 1);
                              if (i != selected && !days[i].isAfter(now)) {
                                Haptic.scrub.fire();
                                setState(() => selected = i);
                              }
                            },
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                for (var i = 0; i < days.length; i++)
                                  Expanded(
                                    child: Semantics(
                                      button: true,
                                      selected: i == day,
                                      label:
                                          '${label(days[i])}, ${_elapsed(values[i])}',
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: days[i].isAfter(now)
                                            ? null
                                            : Haptic.select.wrap(
                                                () => setState(
                                                  () => selected = i == day
                                                      ? null
                                                      : i,
                                                ),
                                              ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            AnimatedContainer(
                                              duration:
                                                  MediaQuery.disableAnimationsOf(
                                                    context,
                                                  )
                                                  ? Duration.zero
                                                  : motion,
                                              curve: curve,
                                              width: monthly ? 6 : 22,
                                              height:
                                                  4 +
                                                  (peak == 0
                                                      ? 0
                                                      : 80 * values[i] / peak),
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(15),
                                                color: i == day
                                                    ? cream
                                                    : values[i] == 0
                                                    ? Colors.white24
                                                    : accent.withValues(
                                                        alpha: day == null
                                                            ? 1
                                                            : .4,
                                                      ),
                                              ),
                                            ),
                                            if (!monthly) ...[
                                              const SizedBox(height: 7),
                                              Text(
                                                'MTWTFSS'[days[i].weekday - 1],
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        day != null
                            ? desktop
                                  ? 'Click again for the full period'
                                  : 'Tap again for the full period'
                            : desktop
                            ? 'Click or drag to explore a day'
                            : monthly
                            ? 'Slide across the month to explore'
                            : 'Tap or slide to explore a day',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: desktop ? 15 : 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (tracks.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  sum > 0
                      ? 'These tracks are no longer in your library.'
                      : 'No listening time here yet. Play a song to start tracking on this phone.',
                  style: const TextStyle(color: muted),
                ),
              ),
            if (ranks.isNotEmpty) section('Top artists'),
            for (final entry in ranks.take(5))
              ListTile(
                leading: Cover(
                  tracks.firstWhere((t) => t.artist.toLowerCase() == entry.key),
                  radius: 24,
                ),
                title: Text(
                  names[entry.key]!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(
                  _elapsed(entry.value),
                  style: TextStyle(color: accent),
                ),
                onTap: Haptic.select.wrap(
                  () => m.showArtist(context, names[entry.key]!),
                ),
              ),
            if (tracks.isNotEmpty)
              section(day == null ? 'Top tracks' : 'Songs heard'),
          ],
        ),
      ),
      songs(tracks),
    ];
  }
}
