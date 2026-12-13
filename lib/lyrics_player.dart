part of 'now_playing.dart';

void _openLyrics(BuildContext context, Music music) {
  Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: _motion(context, 550),
      reverseTransitionDuration: _motion(context, 460),
      pageBuilder: (_, _, _) => LyricsPlayer(music: music),
      transitionsBuilder: (_, animation, _, child) {
        final enter = animation.drive(CurveTween(curve: _ease));
        return FadeTransition(
          opacity: enter,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .055),
              end: Offset.zero,
            ).animate(enter),
            child: child,
          ),
        );
      },
    ),
  );
}

class LyricsPlayer extends StatelessWidget {
  const LyricsPlayer({
    super.key,
    required this.music,
    this.store = const LyricStore(),
  });
  final Music music;
  final LyricStore store;

  @override
  Widget build(BuildContext context) => Scaffold(
    resizeToAvoidBottomInset: false,
    body: ListenableBuilder(
      listenable: music,
      builder: (context, _) {
        final track = music.current;
        final hue = HSLColor.fromColor(track.color);
        final accent = hue
            .withLightness(hue.lightness.clamp(.73, .84))
            .toColor();
        final base = hue.withSaturation(.46).withLightness(.09).toColor();
        final glass = Color.lerp(base, accent, .16)!;
        final image = track.image;
        final height =
            MediaQuery.sizeOf(context).height -
            MediaQuery.paddingOf(context).vertical;
        final short = height < 520;
        return Stack(
          fit: StackFit.expand,
          children: [
            AnimatedContainer(duration: _motion(context, 640), color: base),
            RepaintBoundary(
              child: AnimatedSwitcher(
                duration: _motion(context, 650),
                child: image == null
                    ? null
                    : SizedBox.expand(
                        key: ValueKey(image),
                        child: Image(
                          image: ResizeImage.resizeIfNeeded(16, null, image),
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.medium,
                          excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
              ),
            ),
            AnimatedContainer(
              duration: _motion(context, 640),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    base.withValues(alpha: .69),
                    base.withValues(alpha: .87),
                    const Color(0xfa100f12),
                  ],
                  stops: const [0, .51, 1],
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Column(
                    children: [
                      Expanded(
                        child: _LyricsBody(
                          key: ValueKey((track.id, track.modified)),
                          track: track,
                          music: music,
                          store: store,
                          accent: accent,
                          short: short,
                        ),
                      ),
                      if (height >= 300)
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            22,
                            0,
                            22,
                            short ? 4 : 20,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!short) ...[
                                _Timeline(
                                  key: ValueKey(track.id),
                                  music: music,
                                  accent: accent,
                                  pulse: const AlwaysStoppedAnimation(1.0),

                                  expansion: 1,
                                  dock: null,
                                ),
                                const SizedBox(height: 14),
                              ],
                              _transport(music, true, accent, glass),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

enum _LyricAction { find, importFile, remove }

class _LyricsBody extends StatefulWidget {
  const _LyricsBody({
    super.key,
    required this.music,
    required this.track,
    required this.store,
    required this.accent,
    required this.short,
  });
  final Music music;
  final Track track;
  final LyricStore store;
  final Color accent;
  final bool short;

  @override
  State<_LyricsBody> createState() => _LyricsBodyState();
}

class _LyricsBodyState extends State<_LyricsBody> {
  SongLyrics? _lyrics;
  bool _loading = true;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    SongLyrics? result;
    var failed = false;
    try {
      result = await widget.store.load(widget.track);
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = failed;
      _lyrics = result;
    });
  }

  void _notice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _act(_LyricAction action) async {
    if (_busy || _loading) return;
    Haptic.select.fire();
    final track = widget.track;
    final store = widget.store;
    setState(() => _busy = true);
    try {
      if (action == _LyricAction.remove) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Remove saved lyrics?'),
            content: const Text(
              'This removes the copy in Hello Res. Your music and original files stay untouched.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Remove'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
        await store.forget(track);
        if (mounted) await _load();
        return;
      }

      if (!mounted) return;
      final online = action == _LyricAction.find;
      final String? text;
      if (online) {
        final result = await findLyrics(
          context,
          track,
          widget.music.duration,
          widget.accent,
        );
        text = result?.text;
      } else {
        text = await store.pick();
      }
      if (!mounted || text == null || widget.music.current.id != track.id) {
        return;
      }
      final result = await store.save(
        track,
        text,
        online ? LyricSource.lrclib : LyricSource.imported,
      );
      if (!mounted) return;
      Haptic.confirm.fire();
      setState(() {
        _lyrics = result;
        _failed = false;
      });
    } on FormatException {
      if (mounted) _notice('Choose a readable .lrc or .txt file up to 512 KB.');
    } catch (_) {
      if (mounted) _notice('Couldn’t update lyrics. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final lyrics = _lyrics;
    final small = widget.short;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(5, small ? 0 : 12, 6, small ? 0 : 14),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Back to player',
                onPressed: Haptic.select.wrap(
                  () => Navigator.of(context).pop(),
                ),
                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
              ),
              Cover(track, size: small ? 36 : 46, radius: 10),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _paper,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.55,
                      ),
                    ),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<_LyricAction>(
                tooltip: 'Lyrics options',
                enabled: !_busy && !_loading,
                onSelected: _act,
                icon: const Icon(Icons.more_horiz_rounded),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: _LyricAction.find,
                    child: Text('Find lyrics on LRCLIB'),
                  ),
                  const PopupMenuItem(
                    value: _LyricAction.importFile,
                    child: Text('Import .lrc or .txt'),
                  ),
                  if (lyrics?.source.saved == true)
                    const PopupMenuItem(
                      value: _LyricAction.remove,
                      child: Text('Remove saved lyrics'),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (lyrics != null && !small)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 2),
            child: Row(
              children: [
                Icon(
                  lyrics.sheet.synced
                      ? Icons.lyrics_rounded
                      : Icons.notes_rounded,
                  color: widget.accent,
                  size: 17,
                ),
                const SizedBox(width: 7),
                Text(
                  lyrics.sheet.synced ? 'SYNCED LYRICS' : 'LYRICS',
                  style: TextStyle(
                    color: widget.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.3,
                  ),
                ),
                const Spacer(),
                Text(
                  lyrics.source.label,
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
        Expanded(
          child: AnimatedSwitcher(
            duration: _motion(context, 390),
            switchInCurve: Curves.easeOutCubic,
            child: _loading
                ? const SizedBox.expand()
                : lyrics != null
                ? LyricLines(
                    key: ObjectKey(lyrics.sheet),
                    music: widget.music,
                    sheet: lyrics.sheet,
                    accent: widget.accent,
                  )
                : _empty(),
          ),
        ),
      ],
    );
  }

  Widget _empty() {
    final demo = widget.track.demo;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(26, 22, 26, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!widget.short) ...[
              Transform.rotate(
                angle: -.065,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black38,
                        blurRadius: 24,
                        offset: Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Cover(widget.track, size: 102, radius: 18),
                ),
              ),
              const SizedBox(height: 28),
            ],
            Text(
              demo
                  ? 'Instrumental'
                  : _failed
                  ? 'Lyrics unavailable'
                  : 'No lyrics yet',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Instrument Serif',
                fontStyle: FontStyle.italic,
                fontSize: 46,
                height: 1.06,
                letterSpacing: -1,
                color: _paper,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              demo
                  ? 'This track has no vocals.'
                  : 'Search LRCLIB for this song or import\nyour own .lrc or .txt file.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 14,
                height: 1.45,
              ),
            ),
            if (!demo) ...[
              const SizedBox(height: 26),
              FilledButton.icon(
                onPressed: _busy ? null : () => _act(_LyricAction.find),
                style: FilledButton.styleFrom(
                  backgroundColor: widget.accent,
                  foregroundColor: surface,
                  minimumSize: const Size(168, 50),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'DM Sans',
                  ),
                ),
                icon: const Icon(Icons.search_rounded, size: 21),
                label: const Text('Find lyrics'),
              ),
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: _busy ? null : () => _act(_LyricAction.importFile),
                icon: const Icon(Icons.file_open_outlined, size: 18),
                label: const Text('Import file'),
                style: TextButton.styleFrom(foregroundColor: _paper),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
