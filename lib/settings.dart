part of 'music.dart';

void _openPage(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

class _PagePlayer extends StatelessWidget {
  const _PagePlayer(this.m);
  final Music m;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(12, 6, 12, 10),
    decoration: BoxDecoration(
      color: Color.lerp(surface, m.current.color, .15),
      borderRadius: BorderRadius.circular(24),
    ),
    child: ListTile(
      leading: Cover(m.current, size: 42),
      title: Text(
        m.current.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        m.current.artist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => _openPage(
        context,
        ListenableBuilder(
          listenable: m,
          builder: (_, _) => Scaffold(
            body: LikeSurface(child: NowPlaying(music: m)),
          ),
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filled(
            tooltip: m.playing ? 'Pause' : 'Play',
            onPressed: Haptic.press.wrap(m.toggle),
            style: IconButton.styleFrom(
              backgroundColor: m.current.color,
              foregroundColor: surface,
            ),
            icon: Icon(
              m.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
          ),
          IconButton(
            tooltip: 'Next',
            onPressed: Haptic.press.wrap(m.next),
            icon: const Icon(Icons.skip_next_rounded),
          ),
        ],
      ),
    ),
  );
}

class _Settings extends StatelessWidget {
  const _Settings(this.m);
  final Music m;
  Widget group(String name, List<Widget> items) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 10),
          child: Text(name, style: heading(21)),
        ),
        Material(
          color: const Color(0xff211f22),
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: Column(children: items),
        ),
      ],
    ),
  );
  Widget toggle(
    String label,
    String key,
    bool value,
    ValueChanged<bool> set, {
    String? hint,
  }) => SwitchListTile.adaptive(
    title: Text(label),
    subtitle: hint == null
        ? null
        : Text(hint, style: const TextStyle(color: muted)),
    value: value,
    activeTrackColor: m.current.color,
    onChanged: (v) {
      set(v);
      m._prefs?.setBool(key, v);
      m._change();
      Haptic.toggle(v).fire();
    },
  );
  Widget choice<T>(
    String title,
    T value,
    Map<T, String> options,
    ValueChanged<T> set,
  ) => ListTile(
    title: Text(title),
    trailing: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        borderRadius: BorderRadius.circular(16),
        items: [
          for (final e in options.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: (v) {
          if (v != null) {
            Haptic.select.fire();
            set(v);
            m._change();
          }
        },
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: m,
    builder: (_, _) => Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(
            pinned: true,
            title: Text('Settings', style: heading(29)),
          ),
          SliverList.list(
            children: [
              group('Playback', [
                choice<double>(
                  'Playback speed',
                  m.speed,
                  {
                    for (final n in [.5, .75, 1.0, 1.25, 1.5, 1.75, 2.0])
                      n: '$n×',
                  },
                  (v) {
                    m._cancelMix();
                    m.speed = v;
                    m._audio?.setSpeed(v);
                    m._prefs?.setDouble('speed', v);
                  },
                ),
                if (Platform.isAndroid)
                  choice<int>(
                    'Crossfade',
                    m.crossfade,
                    {
                      0: 'Off · gapless',
                      3: '3 seconds',
                      6: '6 seconds',
                      9: '9 seconds',
                    },
                    (v) {
                      m._cancelMix();
                      m.crossfade = v;
                      m._prefs?.setInt('crossfade', v);
                    },
                  ),
                if (Platform.isAndroid)
                  ListTile(
                    title: const Text('Equalizer'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _openPage(context, _Equalizer(m)),
                  ),
                ListTile(
                  title: const Text('Sleep timer'),
                  subtitle: Text(
                    m.bedtime == null
                        ? 'Fade out over the final 30 seconds'
                        : 'Stops at ${TimeOfDay.fromDateTime(m.bedtime!).format(context)}',
                  ),
                  trailing: const Icon(Icons.bedtime_outlined),
                  onTap: () => _sleepOptions(context, m),
                ),
                ListTile(
                  title: const Text('Play queue'),
                  trailing: Text('${m.queue.length} songs'),
                  onTap: () => m.showQueue(context),
                ),
              ]),
              group('Look & feel', [
                if (Platform.isAndroid)
                  ListTile(
                    title: const Text('Home screen widget'),
                    trailing: const Icon(Icons.widgets_outlined),
                    onTap: () async {
                      const bridge = MethodChannel('dev.swar.hello_res/phone');
                      if (await bridge.invokeMethod<bool>('pinWidget') !=
                          true) {
                        m._notice(
                          'Open Widgets on your home screen and choose Hello Res.',
                        );
                      }
                    },
                  ),
                toggle(
                  'Living backgrounds',
                  'living',
                  m.living,
                  (v) => m.living = v,
                  hint: 'Move album colors behind the player controls.',
                ),
                toggle(
                  'Word highlights',
                  'wordSync',
                  m.wordSync,
                  (v) => m.wordSync = v,
                  hint: 'Use word timestamps in enhanced LRC files.',
                ),
                if (Platform.isAndroid)
                  toggle(
                    'Haptic feedback',
                    'haptics',
                    Haptic.enabled,
                    (v) => Haptic.enabled = v,
                  ),
              ]),
              group('Library & privacy', [
                toggle(
                  'Artist photos',
                  'photos',
                  m.photos,
                  (v) => m.photos = v,
                  hint:
                      'Look up artist names on Deezer when you open their pages.',
                ),
                toggle(
                  'Listening time',
                  'trackStats',
                  m.trackStats,
                  (v) {
                    m.trackStats = v;
                    m._syncListening();
                  },
                  hint: 'Save time per song on this device.',
                ),
                ListTile(
                  title: const Text('Listening timeline'),
                  trailing: const Icon(Icons.history),
                  onTap: () => m.timeline(context),
                ),
                ListTile(
                  title: const Text('Recently played'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      m.showCollection(context, 'Listening history', m.recent),
                ),
                if (m.phoneAvailable)
                  ListTile(
                    title: Text(
                      m.hasAccess ? 'Rescan phone' : 'Allow music access',
                    ),
                    subtitle: Text('${m.phoneCount} songs found'),
                    trailing: const Icon(Icons.refresh),
                    onTap: m.scanning
                        ? null
                        : () => m.scanPhone(ask: true, announce: true),
                  ),
                ListTile(
                  title: const Text('Import music'),
                  trailing: const Icon(Icons.add),
                  onTap: () => m.showImport(context),
                ),
              ]),
              const SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(
                    child: Text(
                      'Hello Res   ·   0.6.0',
                      style: TextStyle(color: muted),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

void _sleepOptions(BuildContext context, Music m) {
  var minutes = (m.bedtime?.difference(DateTime.now()).inMinutes ?? 30).clamp(
    1,
    120,
  );
  final color = Color.lerp(m.current.color, cream, .2)!;
  _sheet(
    context,
    StatefulBuilder(
      builder: (ctx, update) {
        void change(int value) {
          if (value == minutes) return;
          if (value % 5 == 0) Haptic.scrub.fire();
          update(() => minutes = value);
        }

        void choose(Offset point) {
          final delta = point - const Offset(110, 110);
          if (delta.distance < 52) return;
          final turn =
              ((delta.direction + math.pi / 2) % (math.pi * 2)) / (math.pi * 2);
          change((turn * 120).round().clamp(1, 120));
        }

        final angle = 2 * math.pi * minutes / 120 - math.pi / 2;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Sleep timer', style: heading(26)),
              const SizedBox(height: 16),
              Semantics(
                label: 'Timer length',
                value: '$minutes minutes',
                onIncrease: () => change((minutes + 1).clamp(1, 120)),
                onDecrease: () => change((minutes - 1).clamp(1, 120)),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => choose(d.localPosition),
                  onPanUpdate: (d) => choose(d.localPosition),
                  child: SizedBox.square(
                    dimension: 220,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.square(
                          dimension: 192,
                          child: CircularProgressIndicator(
                            strokeWidth: 9,
                            strokeCap: StrokeCap.round,
                            backgroundColor: Colors.white12,
                            value: minutes / 120,
                            color: color,
                          ),
                        ),
                        Transform.translate(
                          offset: Offset.fromDirection(angle, 96),
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: cream,
                              shape: BoxShape.circle,
                              border: Border.all(color: color, width: 4),
                            ),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bedtime_rounded, color: color),
                            Text('$minutes', style: heading(54)),
                            Text(
                              minutes == 1 ? 'minute' : 'minutes',
                              style: const TextStyle(color: muted),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Wrap(
                spacing: 6,
                children: [
                  for (final n in [5, 15, 30, 60, 90])
                    ChoiceChip(
                      label: Text('${n}m'),
                      selected: n == minutes,
                      showCheckmark: false,
                      onSelected: (_) => change(n),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: surface,
                    minimumSize: const Size(0, 50),
                  ),
                  onPressed: () {
                    m._setTimer(minutes);
                    Navigator.pop(ctx);
                  },
                  child: Text(
                    'Stop at ${TimeOfDay.fromDateTime(DateTime.now().add(Duration(minutes: minutes))).format(ctx)}',
                  ),
                ),
              ),
              if (m.bedtime != null)
                TextButton(
                  onPressed: () {
                    m._setTimer(0);
                    Navigator.pop(ctx);
                  },
                  child: const Text('Cancel timer'),
                ),
            ],
          ),
        );
      },
    ),
  );
}

class _Equalizer extends StatelessWidget {
  const _Equalizer(this.m);
  final Music m;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Equalizer', style: heading(25))),
    body: FutureBuilder<AndroidEqualizerParameters>(
      future: m.eq.parameters.timeout(const Duration(seconds: 4)),
      builder: (_, snap) {
        final data = snap.data;
        if (data == null) {
          return Center(
            child: snap.hasError
                ? const Text('Equalizer unavailable on this device')
                : const CircularProgressIndicator(),
          );
        }
        return ListenableBuilder(
          listenable: m,
          builder: (_, _) => ListView(
            padding: const EdgeInsets.all(18),
            children: [
              SwitchListTile(
                title: const Text('Equalizer'),
                value: m.eqEnabled,
                onChanged: (v) {
                  m.eqEnabled = v;
                  m.eq.setEnabled(v);
                  m._prefs?.setBool('eq', v);
                  m._change();
                },
              ),
              for (final b in data.bands)
                StreamBuilder<double>(
                  stream: b.gainStream,
                  initialData: b.gain,
                  builder: (_, s) => Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('${b.centerFrequency.round()} Hz'),
                          Text('${s.data!.toStringAsFixed(1)} dB'),
                        ],
                      ),
                      Slider(
                        value: s.data!,
                        min: data.minDecibels,
                        max: data.maxDecibels,
                        activeColor: m.current.color,
                        onChanged: m.eqEnabled ? b.setGain : null,
                        onChangeEnd: (v) =>
                            m._prefs?.setDouble('band.${b.index}', v),
                      ),
                    ],
                  ),
                ),
              TextButton(
                onPressed: () {
                  for (final b in data.bands) {
                    b.setGain(0);
                    m._prefs?.remove('band.${b.index}');
                  }
                },
                child: const Text('Reset to flat'),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _TimelinePage extends StatelessWidget {
  const _TimelinePage(this.m);
  final Music m;
  @override
  Widget build(BuildContext context) {
    m.listening.checkpoint();
    final dates = m.listening.dates;
    return Scaffold(
      appBar: AppBar(title: Text('Listening timeline', style: heading(24))),
      body: dates.isEmpty
          ? const Center(child: Text('Play a song to start your timeline.'))
          : ListView.builder(
              itemCount: dates.length,
              itemBuilder: (_, i) {
                final date = DateTime.parse(dates[i]);
                final times = m.listening.totals([date]);
                final tracks = m._resolve(times.keys);
                return ExpansionTile(
                  initiallyExpanded: i == 0,
                  title: Text(
                    MaterialLocalizations.of(context).formatMediumDate(date),
                    style: heading(19),
                  ),
                  subtitle: Text(_elapsed(m.listening.dayTotal(date))),
                  children: [
                    for (final t in tracks)
                      ListTile(
                        leading: Cover(t),
                        title: Text(t.title),
                        subtitle: Text(t.artist),
                        trailing: Text(_elapsed(times[t.id]!)),
                        onTap: () => m.play(tracks, tracks.indexOf(t)),
                      ),
                  ],
                );
              },
            ),
    );
  }
}

class _QueuePage extends StatelessWidget {
  const _QueuePage(this.m);
  final Music m;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: m,
    builder: (_, _) => Scaffold(
      appBar: AppBar(
        title: Text('Play queue', style: heading(25)),
        actions: [
          if (m.shuffle)
            const Padding(
              padding: EdgeInsets.only(right: 18),
              child: Icon(Icons.shuffle),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Text(
                'Drag to reorder · Swipe left to remove',
                style: TextStyle(color: muted),
              ),
            ),
            Expanded(
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                itemCount: m.queue.length,
                onReorder: (from, to) => m._edit(from, to > from ? to - 1 : to),
                itemBuilder: (_, i) {
                  final t = m.queue[i];
                  return Dismissible(
                    key: ValueKey('${t.id}:$i'),
                    direction: i == m.index
                        ? DismissDirection.none
                        : DismissDirection.endToStart,
                    background: const ColoredBox(
                      color: Color(0xff802c34),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Icon(Icons.delete_outline),
                        ),
                      ),
                    ),
                    confirmDismiss: (_) async {
                      await m._edit(i, null);
                      return false;
                    },
                    child: ListTile(
                      leading: Cover(t),
                      title: Text(
                        t.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: m.index == i ? t.color : cream),
                      ),
                      subtitle: Text(
                        t.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: ReorderableDragStartListener(
                        index: i,
                        child: const Padding(
                          padding: EdgeInsets.all(10),
                          child: Icon(Icons.drag_handle),
                        ),
                      ),
                      onTap: () => m.playAt(i),
                    ),
                  );
                },
              ),
            ),
            _PagePlayer(m),
          ],
        ),
      ),
    ),
  );
}
