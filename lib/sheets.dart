part of 'music.dart';

Future<T?> _sheet<T>(BuildContext context, Widget child) {
  if (desktopLayout(context)) {
    return _desktopDialog<T>(
      context,
      Padding(padding: const EdgeInsets.fromLTRB(8, 24, 8, 8), child: child),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 620),
    backgroundColor: const Color(0xff231f21),
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: child,
      ),
    ),
  );
}

Future<T?> _desktopDialog<T>(
  BuildContext context,
  Widget child, {
  double width = 540,
}) => showDialog<T>(
  context: context,
  builder: (context) => Dialog(
    backgroundColor: Colors.transparent,
    elevation: 0,
    constraints: BoxConstraints(maxWidth: width, maxHeight: 800),
    child: Frosted(radius: 26, color: const Color(0xda231f21), child: child),
  ),
);

Widget _title(String name) => Padding(
  padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
  child: Text(
    name,
    style: heading(26),
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
  ),
);

Widget _options(
  BuildContext context,
  String title,
  List<(IconData, String, VoidCallback)> actions,
) => SingleChildScrollView(
  padding: const EdgeInsets.only(bottom: 20),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      _title(title),
      for (final (icon, label, action) in actions)
        ListTile(
          leading: Icon(icon),
          title: Text(label),
          onTap: () {
            Navigator.pop(context);
            action();
          },
        ),
    ],
  ),
);

void _importSheet(BuildContext context, Music m) {
  if (m.importing) return;
  _sheet(
    context,
    Builder(
      builder: (ctx) => _options(ctx, 'Import music', [
        if (m.phoneAvailable)
          (
            Icons.manage_search_rounded,
            m.hasAccess ? 'Rescan phone' : 'Allow music access',
            () => m.scanPhone(ask: !m.hasAccess, announce: true),
          ),
        (
          Icons.audio_file_outlined,
          'Choose audio files',
          () => m._import(false),
        ),
        if (Platform.isWindows || Platform.isLinux)
          (Icons.folder_open_rounded, 'Choose a folder', () => m._import(true)),
      ]),
    ),
  );
}

void _menu(BuildContext context, Music m, Track t) {
  final liked = m._likes.contains(t.id);
  _sheet(
    context,
    Builder(
      builder: (ctx) => _options(ctx, t.title, [
        (
          liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          liked ? 'Remove from liked songs' : 'Like song',
          Haptic.like(!liked).wrap(() => m._like(t)),
        ),
        (
          Icons.playlist_play_rounded,
          'Play next',
          () async {
            if (!m._loaded) return;
            final slot = m.index + 1;
            final next = [...m.queue]..insert(slot, t);
            try {
              await m._audio!.insertAudioSource(slot, m._source(t));
              m.queue = List.unmodifiable(next);
              m._change();
              Haptic.confirm.fire();
              m._notice('Playing next · ${t.title}');
            } catch (_) {
              m._notice('Couldn’t add this track to the queue.');
            }
          },
        ),
        (
          Icons.playlist_add_rounded,
          'Add to playlist',
          () => _chooseList(context, m, t),
        ),
        (
          Icons.album_outlined,
          'Go to album',
          () => m.showCollection(
            context,
            t.album,
            m.tracks
                .where((s) => s.album == t.album && s.artist == t.artist)
                .toList(),
          ),
        ),
        (
          Icons.person_outline_rounded,
          'Go to artist',
          () => m.showArtist(context, t.artist),
        ),
      ]),
    ),
  );
}

void _chooseList(BuildContext context, Music m, Track song) {
  _sheet(
    context,
    Builder(
      builder: (ctx) => _options(ctx, 'Add to playlist', [
        (
          Icons.add_rounded,
          'New playlist',
          () => _newList(context, m, initial: song),
        ),
        for (final name in m._lists.keys)
          (
            Icons.queue_music_rounded,
            name,
            () {
              final list = m._lists[name]!;
              if (list.contains(song.id)) {
                m._notice('Already in $name');
                return;
              }
              list.add(song.id);
              Haptic.confirm.fire();
              m._saveLists();
              m._notice('Added to $name');
            },
          ),
      ]),
    ),
  );
}

Future<void> _newList(BuildContext context, Music m, {Track? initial}) async {
  var name = '';
  final result = await _sheet<String>(
    context,
    StatefulBuilder(
      builder: (ctx, update) {
        final taken = [
          'Liked songs',
          ...m._lists.keys,
        ].any((e) => e.toLowerCase() == name.toLowerCase());
        final valid = name.isNotEmpty && !taken;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 2, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('New playlist', style: heading(28)),
              const SizedBox(height: 18),
              TextField(
                autofocus: true,
                maxLength: 64,
                onChanged: (v) => update(() => name = v.trim()),
                onSubmitted: (_) {
                  if (valid) {
                    Haptic.confirm.fire();
                    Navigator.pop(ctx, name);
                  }
                },
                decoration: InputDecoration(
                  hintText: 'Playlist name',
                  errorText: taken ? 'That name is already in use' : null,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: valid
                    ? Haptic.confirm.wrap(() => Navigator.pop(ctx, name))
                    : null,
                child: const Text('Create playlist'),
              ),
            ],
          ),
        );
      },
    ),
  );
  if (result == null) return;
  m._lists[result] = [if (initial != null) initial.id];
  m._saveLists();
  m._notice('Created $result');
}

void _collection(
  BuildContext context,
  Music m,
  String title,
  List<Track> songs, {
  String? playlist,
  bool isQueue = false,
}) {
  _sheet(
    context,
    Builder(
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * .69,
        child: ListenableBuilder(
          listenable: m,
          builder: (_, _) {
            final rows = playlist != null
                ? m._resolve(m._lists[playlist] ?? [])
                : isQueue
                ? m.queue
                : title == 'Liked songs'
                ? m.favorites
                : songs;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title(title),
                if (!isQueue)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                    child: Row(
                      children: [
                        if (rows.isNotEmpty)
                          FilledButton.icon(
                            onPressed: () {
                              Haptic.press.fire();
                              m.play(rows, 0);
                              Navigator.pop(ctx);
                            },
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Play all'),
                          ),
                        if (playlist != null)
                          TextButton.icon(
                            onPressed: () => _pickSongs(ctx, m, playlist),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Add songs'),
                          ),
                      ],
                    ),
                  ),
                if (rows.isEmpty)
                  const Expanded(
                    child: Center(
                      child: Text(
                        'No songs here yet',
                        style: TextStyle(color: muted),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (_, i) {
                        final t = rows[i];
                        final row = TrackRow(
                          music: m,
                          track: t,
                          onTap: () {
                            if (isQueue) {
                              m.playAt(i);
                            } else {
                              m.play(rows, i);
                            }
                            Navigator.pop(ctx);
                          },
                        );
                        if (playlist == null) return row;
                        return Row(
                          children: [
                            Expanded(child: row),
                            IconButton(
                              tooltip: 'Remove from playlist',
                              onPressed: () {
                                Haptic.disable.fire();
                                m._lists[playlist]?.remove(t.id);
                                m._saveLists();
                              },
                              icon: const Icon(
                                Icons.remove_circle_outline_rounded,
                                color: muted,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

void _pickSongs(BuildContext context, Music m, String playlist) {
  final ids = m._lists[playlist]!;
  _sheet(
    context,
    Builder(
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * .7,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: _title('Add songs')),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Done'),
                ),
              ],
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: m,
                builder: (_, _) => ListView.builder(
                  itemCount: m.tracks.length,
                  itemBuilder: (_, i) {
                    final t = m.tracks[i];
                    return CheckboxListTile(
                      secondary: Cover(t),
                      title: Text(t.title),
                      subtitle: Text(t.artist),
                      value: ids.contains(t.id),
                      onChanged: (value) {
                        Haptic.toggle(value == true).fire();
                        if (value == true) {
                          ids.add(t.id);
                        } else {
                          ids.remove(t.id);
                        }
                        m._saveLists();
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
