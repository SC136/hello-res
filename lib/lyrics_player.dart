part of 'now_playing.dart';

enum _LyricAction { find, importFile, remove }

class _LyricsBody extends StatefulWidget {
  const _LyricsBody({
    super.key,
    required this.music,
    required this.track,
    required this.store,
    required this.accent,
  });
  final Music music;
  final Track track;
  final LyricStore store;
  final Color accent;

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
    final lyrics = _lyrics;
    return Column(
      children: [
        if (lyrics != null)
          Row(
            children: [
              Expanded(
                child: Text(
                  lyrics.sheet.synced ? 'SYNCED LYRICS' : 'LYRICS',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.3,
                  ),
                ),
              ),
              _options(),
            ],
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

  Widget _options() => PopupMenuButton<_LyricAction>(
    tooltip: 'Lyrics options',
    enabled: !_busy && !_loading,
    onSelected: _act,
    child: SizedBox(
      height: 48,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _lyrics?.source.label ?? 'Lyrics options',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: Colors.white70,
          ),
        ],
      ),
    ),
    itemBuilder: (_) => [
      const PopupMenuItem(
        value: _LyricAction.find,
        child: Text('Find lyrics on LRCLIB'),
      ),
      const PopupMenuItem(
        value: _LyricAction.importFile,
        child: Text('Import .lrc or .txt'),
      ),
      if (_lyrics?.source.saved == true)
        const PopupMenuItem(
          value: _LyricAction.remove,
          child: Text('Remove saved lyrics'),
        ),
    ],
  );

  Widget _empty() {
    final demo = widget.track.demo;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
                fontSize: 36,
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
            if (demo)
              _options()
            else ...[
              const SizedBox(height: 16),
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
