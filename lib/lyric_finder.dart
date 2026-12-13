import 'package:flutter/material.dart';

import 'haptics.dart';
import 'lyric_search.dart';
import 'track.dart';
import 'widgets.dart';

/// Only opened by the explicit Find lyrics action.
Future<LyricMatch?> findLyrics(
  BuildContext context,
  Track track,
  Duration duration,
  Color accent,
) => showModalBottomSheet<LyricMatch>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  backgroundColor: const Color(0xff211e21),
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: FractionallySizedBox(
      heightFactor: .86,
      child: _Finder(track: track, duration: duration, accent: accent),
    ),
  ),
);

class _Finder extends StatefulWidget {
  const _Finder({
    required this.track,
    required this.duration,
    required this.accent,
  });
  final Track track;
  final Duration duration;
  final Color accent;
  @override
  State<_Finder> createState() => _FinderState();
}

class _FinderState extends State<_Finder> {
  late final TextEditingController _query;
  late Future<List<LyricMatch>> _results;

  @override
  void initState() {
    super.initState();
    final t = widget.track;
    final artist = t.artist.toLowerCase() == 'unknown artist' ? '' : t.artist;
    _query = TextEditingController(text: '${t.title} $artist'.trim());
    _results = searchLyrics(_query.text, widget.duration);
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search() {
    if (_query.text.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    Haptic.select.fire();
    setState(() => _results = searchLyrics(_query.text, widget.duration));
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 8, 4),
          child: Row(
            children: [
              Expanded(child: Text('Find lyrics', style: heading(27))),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _query,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            cursorColor: widget.accent,
            decoration: InputDecoration(
              hintText: 'Song and artist',
              filled: true,
              fillColor: Colors.white.withValues(alpha: .06),
              border: OutlineInputBorder(
                borderSide: BorderSide.none,
                borderRadius: BorderRadius.circular(18),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 15,
                vertical: 13,
              ),
              suffixIcon: IconButton(
                tooltip: 'Search LRCLIB',
                onPressed: _search,
                icon: Icon(Icons.search_rounded, color: widget.accent),
              ),
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<List<LyricMatch>>(
            future: _results,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: widget.accent,
                  ),
                );
              }
              if (snapshot.hasError) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Couldn’t reach LRCLIB.'),
                      TextButton(
                        onPressed: _search,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                );
              }
              final items = snapshot.data!;
              if (items.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: Text(
                      'No matches found. Try a shorter title or change the artist.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              return ListView.builder(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.only(top: 12, bottom: 24),
                itemCount: items.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return const Padding(
                      padding: EdgeInsets.fromLTRB(23, 5, 20, 10),
                      child: Text(
                        'Choose a match from LRCLIB to save offline.',
                        style: TextStyle(color: muted, fontSize: 13),
                      ),
                    );
                  }
                  final item = items[i - 1];
                  final d = item.duration;
                  final time = d == Duration.zero
                      ? ''
                      : '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 5,
                    ),
                    title: Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        letterSpacing: -.4,
                      ),
                    ),
                    subtitle: Text(
                      [
                        item.artist,
                        if (item.album.isNotEmpty) item.album,
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: muted),
                    ),
                    trailing: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          item.synced ? 'Synced' : 'Plain',
                          style: TextStyle(
                            color: item.synced ? widget.accent : muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (time.isNotEmpty)
                          Text(time, style: const TextStyle(color: muted)),
                      ],
                    ),
                    onTap: () => Navigator.of(context).pop(item),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}
