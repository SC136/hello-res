import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'music.dart';
import 'haptics.dart';
import 'widgets.dart';

const _ink = Color(0xfffff9f3);
const _muted = Color(0xffb3abad);
const _peach = Color(0xffffe2d3);
const _sides = EdgeInsets.symmetric(horizontal: 20);
const _titleStyle = TextStyle(
  fontFamily: 'Bricolage',
  fontSize: 36,
  fontWeight: FontWeight.w700,
  letterSpacing: -1.45,
  height: 1.15,
  color: _ink,
);

String _count(int n) => n == 1 ? '1 song' : '$n songs';

enum _Kind { album, artist, genre, playlist, favorites, song }

class _Group {
  _Group(this.key, this.kind, this.name, this.tracks);
  final String key;
  final _Kind kind;
  final String name;
  final List<Track> tracks;

  String get subtitle => switch (kind) {
    _Kind.song || _Kind.album => tracks.first.artist,
    _Kind.artist => 'Artist · ${_count(tracks.length)}',
    _Kind.genre => 'Genre · ${_count(tracks.length)}',
    _ => _count(tracks.length),
  };

  void open(BuildContext context, Music music) {
    if (kind == _Kind.song) {
      Haptic.press.fire();
      music.play(tracks, 0);
    } else if (kind == _Kind.artist) {
      Haptic.select.fire();
      music.showArtist(context, name);
    } else {
      Haptic.select.fire();
      music.showCollection(
        context,
        name,
        tracks,
        playlist: kind == _Kind.playlist ? name : null,
      );
    }
  }
}

List<_Group> _playlists(Music music) => [
  _Group('likes', _Kind.favorites, 'Liked songs', music.favorites),
  for (final list in music.playlists.entries)
    _Group('p:${list.key}', _Kind.playlist, list.key, list.value),
];

/// Search and Library share the same index. Music replaces its track list
/// on import, so transport state changes never need to regroup the library.
final _indexes = Expando<_Index>();
_Index _index(Music music) => _indexes[music.tracks] ??= _Index(music.tracks);

class _Index {
  final albums = <String, _Group>{};
  final artists = <String, _Group>{};
  final genres = <String, _Group>{};
  final songs = <String, Track>{};
  final searchText = <String>[];
  final List<Track> tracks;

  _Index(this.tracks) {
    for (final track in tracks) {
      final artist = track.artist.toLowerCase();
      final album = track.album.toLowerCase();
      final genre = track.genre.trim().toLowerCase();
      final albumKey = 'a:$artist\u0000$album';
      final artistKey = 'r:$artist';
      (albums[albumKey] ??= _Group(
        albumKey,
        _Kind.album,
        track.album,
        [],
      )).tracks.add(track);
      (artists[artistKey] ??= _Group(
        artistKey,
        _Kind.artist,
        track.artist,
        [],
      )).tracks.add(track);
      if (genre.isNotEmpty) {
        final key = 'g:$genre';
        (genres[key] ??= _Group(
          key,
          _Kind.genre,
          track.genre.trim(),
          [],
        )).tracks.add(track);
      }
      songs['s:${track.id}'] = track;
      searchText.add('${track.title.toLowerCase()}\n$artist\n$album\n$genre');
    }
  }

  late final albumList = albums.values.toList();
  late final artistList = artists.values.toList();
  late final genreList = genres.values.toList();
  late final sortedAlbums = [...albumList]..sort(_byName);
  late final sortedArtists = [...artistList]..sort(_byName);
  late final sortedSongs = [...tracks]
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

  List<Track> matching(String query) => [
    for (var i = 0; i < tracks.length; i++)
      if (searchText[i].contains(query)) tracks[i],
  ];

  _Group? resolve(String key, List<_Group> playlists) {
    final song = songs[key];
    if (song != null) return _Group(key, _Kind.song, song.title, [song]);
    return albums[key] ??
        artists[key] ??
        genres[key] ??
        playlists.where((group) => group.key == key).firstOrNull;
  }
}

int _byName(_Group a, _Group b) =>
    a.name.toLowerCase().compareTo(b.name.toLowerCase());

class SearchTab extends StatefulWidget {
  const SearchTab({super.key, required this.music});
  final Music music;
  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  static const _historyKey = 'browse.searchHistory';
  final _field = TextEditingController();
  final _scroll = ScrollController();
  final _history = <String>[];
  String _query = '';
  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    _prefs = prefs;
    final saved = prefs.getStringList(_historyKey) ?? const <String>[];
    setState(
      () => _history.addAll(
        saved.where((key) => !_history.contains(key)).take(5),
      ),
    );
  }

  void _remember(String key, {bool remove = false}) {
    setState(() {
      _history.remove(key);
      if (!remove) _history.insert(0, key);
      if (_history.length > 5) _history.removeRange(5, _history.length);
    });
    _prefs?.setStringList(_historyKey, [..._history]);
  }

  void _open(_Group group) {
    FocusScope.of(context).unfocus();
    _remember(group.key);
    group.open(context, widget.music);
  }

  void _change(String value) {
    if (_scroll.hasClients && _scroll.offset > 0) _scroll.jumpTo(0);
    setState(() => _query = value.trim().toLowerCase());
  }

  @override
  void dispose() {
    _field.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final music = widget.music;
    final catalog = _index(music);
    final lists = _playlists(music);
    final recents = _history
        .map((key) => catalog.resolve(key, lists))
        .nonNulls
        .toList();
    final content = <Widget>[];
    if (_query.isEmpty) {
      if (recents.isNotEmpty) {
        content.add(_section('Recent searches'));
        content.add(
          _rows(
            recents,
            _open,
            onForget: (group) => _remember(group.key, remove: true),
          ),
        );
      }
      if (catalog.genreList.isNotEmpty) {
        content.add(_section('Browse by genre'));
        content.add(_grid(catalog.genreList, _open, genres: true));
      } else if (music.tracks.isNotEmpty) {
        content.add(_section('Songs'));
        content.add(_songList(music, music.tracks));
      } else {
        content.add(_empty(context, music));
      }
    } else {
      void section(String name, List<_Group> groups) {
        final matches = groups
            .where((entry) => entry.name.toLowerCase().contains(_query))
            .toList();
        if (matches.isNotEmpty) {
          content.add(_section(name));
          content.add(_rows(matches, _open));
        }
      }

      section('Artists', catalog.artistList);
      section('Albums', catalog.albumList);
      section('Playlists', lists);
      section('Genres', catalog.genreList);
      final found = catalog.matching(_query);
      if (found.isNotEmpty) {
        content.add(_section('Songs'));
        content.add(
          _songList(
            music,
            found,
            onSelect: (track) {
              FocusScope.of(context).unfocus();
              _remember('s:${track.id}');
            },
          ),
        );
      }
      if (content.isEmpty) {
        content.add(
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(36),
              child: Text(
                'No matches in your library',
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted),
              ),
            ),
          ),
        );
      }
    }
    return _page(
      context,
      title: 'Search',
      controller: _scroll,
      controls: TextField(
        controller: _field,
        onChanged: _change,
        textInputAction: TextInputAction.search,
        onTapOutside: (_) => FocusScope.of(context).unfocus(),
        style: TextStyle(
          fontSize: desktopLayout(context) ? 18 : 16,
          fontWeight: FontWeight.w500,
          color: _ink,
        ),
        cursorColor: _peach,
        decoration: InputDecoration(
          hintText: 'Songs, artists, albums',
          hintStyle: const TextStyle(color: _muted),
          filled: true,
          fillColor: const Color(0x11ffffff),
          isDense: true,
          prefixIcon: const Icon(
            Icons.search_rounded,
            size: 24,
            color: Color(0xffd8d2d0),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 51),
          suffixIcon: _field.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () {
                    _field.clear();
                    _change('');
                  },
                ),
          contentPadding: const EdgeInsets.symmetric(
            vertical: 15,
            horizontal: 14,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xffffac88)),
          ),
        ),
      ),
      slivers: content,
    );
  }
}

enum _Shelf {
  albums('Albums'),
  playlists('Playlists'),
  artists('Artists'),
  songs('Songs');

  const _Shelf(this.label);
  final String label;
}

class LibraryTab extends StatefulWidget {
  const LibraryTab({super.key, required this.music, this.onSearch});
  final Music music;
  final VoidCallback? onSearch;
  @override
  State<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<LibraryTab> {
  _Shelf _shelf = _Shelf.albums;
  bool _alphabetical = false;
  bool _albumGrid = true;

  Widget _filter(_Shelf shelf) {
    final active = _shelf == shelf;
    return Semantics(
      selected: active,
      button: true,
      child: Padding(
        padding: const EdgeInsets.only(right: 7),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 330),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: active ? _peach : const Color(0x10ffffff),
            borderRadius: BorderRadius.circular(24),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () {
              if (_shelf == shelf) return;
              Haptic.select.fire();
              setState(() => _shelf = shelf);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
              child: Text(
                shelf.label,
                style: TextStyle(
                  fontSize: desktopLayout(context) ? 16 : 13,
                  height: 1.38,
                  fontWeight: FontWeight.w600,
                  color: active ? const Color(0xff351b14) : _ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final music = widget.music;
    final catalog = _index(music);
    final groups = switch (_shelf) {
      _Shelf.albums => _alphabetical ? catalog.sortedAlbums : catalog.albumList,
      _Shelf.artists =>
        _alphabetical ? catalog.sortedArtists : catalog.artistList,
      _Shelf.playlists => _playlists(music),
      _Shelf.songs => const <_Group>[],
    };
    if (_shelf == _Shelf.playlists && _alphabetical) {
      final likes = groups.removeAt(0);
      groups.sort(_byName);
      groups.insert(0, likes);
    }
    void open(_Group group) => group.open(context, music);
    return _page(
      context,
      title: 'Library',
      actions: [
        if (widget.onSearch != null)
          IconButton(
            icon: const Icon(Icons.search_rounded),
            tooltip: 'Search',
            onPressed: Haptic.select.wrap(widget.onSearch!),
          ),
        const SizedBox(width: 4),
        PopupMenuButton<String>(
          tooltip: 'Add to library',
          position: PopupMenuPosition.under,
          color: const Color(0xff30292e),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          onSelected: (value) {
            if (value == 'music') {
              music.showImport(context);
            } else if (value == 'scan') {
              music.scanPhone(ask: !music.hasAccess, announce: true);
            } else {
              music.newPlaylist(context);
            }
          },
          itemBuilder: (_) => [
            if (music.phoneAvailable)
              PopupMenuItem(
                value: 'scan',
                enabled: !music.scanning,
                child: Text(
                  music.scanning
                      ? 'Scanning…'
                      : music.hasAccess
                      ? 'Rescan phone'
                      : 'Allow music access',
                ),
              ),
            PopupMenuItem(
              value: 'music',
              enabled: !music.importing,
              child: Text(music.importing ? 'Importing…' : 'Import music'),
            ),
            const PopupMenuItem(value: 'playlist', child: Text('New playlist')),
          ],
          child: const CircleAvatar(
            radius: 21,
            backgroundColor: Color(0x16ffffff),
            child: Icon(Icons.add_rounded, color: _ink, size: 25),
          ),
        ),
      ],
      controls: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: _Shelf.values.map(_filter).toList()),
          ),
          if (music.needsAccess)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Material(
                color: const Color(0x11ffffff),
                borderRadius: BorderRadius.circular(16),
                child: ListTile(
                  title: const Text(
                    'Find music on this phone',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  subtitle: const Text(
                    'Allow music and audio access to keep your library up to date.',
                    style: TextStyle(color: _muted, fontSize: 13),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => music.scanPhone(ask: true, announce: true),
                ),
              ),
            ),
          SizedBox(
            height: 60,
            child: Row(
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    foregroundColor: const Color(0xffcec8c7),
                    textStyle: const TextStyle(
                      fontFamily: 'DM Sans',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  icon: Icon(
                    _alphabetical
                        ? Icons.sort_by_alpha_rounded
                        : Icons.sort_rounded,
                    size: 19,
                  ),
                  label: Text(_alphabetical ? 'A to Z' : 'Recently added'),
                  onPressed: Haptic.select.wrap(
                    () => setState(() => _alphabetical = !_alphabetical),
                  ),
                ),
                const Spacer(),
                if (music.phoneAvailable &&
                    (music.scanning || music.phoneCount > 0))
                  Flexible(
                    child: Text(
                      music.scanning
                          ? 'Scanning…'
                          : '${music.phoneCount} on phone',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: _muted),
                    ),
                  ),
                if (_shelf == _Shelf.albums)
                  IconButton(
                    tooltip: _albumGrid ? 'List view' : 'Grid view',
                    onPressed: Haptic.select.wrap(
                      () => setState(() => _albumGrid = !_albumGrid),
                    ),
                    icon: Icon(
                      _albumGrid
                          ? Icons.format_list_bulleted_rounded
                          : Icons.grid_view_rounded,
                      size: 20,
                      color: const Color(0xffcec8c7),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      slivers: [
        if (music.tracks.isEmpty && _shelf != _Shelf.playlists)
          _empty(context, music)
        else if (_shelf == _Shelf.songs)
          _songList(music, _alphabetical ? catalog.sortedSongs : music.tracks)
        else if (_shelf == _Shelf.albums && _albumGrid)
          _grid(groups, open)
        else
          _rows(groups, open),
      ],
    );
  }
}

Widget _page(
  BuildContext context, {
  required String title,
  ScrollController? controller,
  List<Widget> actions = const [],
  required Widget controls,
  required List<Widget> slivers,
}) {
  return DecoratedBox(
    decoration: BoxDecoration(
      gradient: desktopLayout(context)
          ? null
          : RadialGradient(
              center: Alignment.topCenter,
              radius: 1.25,
              colors: [
                title == 'Search'
                    ? const Color(0xff392923)
                    : const Color(0xff3b2334),
                surface,
              ],
            ),
    ),
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: desktopLayout(context) ? 14 : 0,
      ),
      child: CustomScrollView(
        controller: controller,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                MediaQuery.paddingOf(context).top + 20,
                20,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: desktopLayout(context)
                              ? heading(40)
                              : _titleStyle,
                        ),
                      ),
                      ...actions,
                    ],
                  ),
                  const SizedBox(height: 22),
                  controls,
                ],
              ),
            ),
          ),
          ...slivers,
          SliverToBoxAdapter(
            child: SizedBox(height: 184 + MediaQuery.paddingOf(context).bottom),
          ),
        ],
      ),
    ),
  );
}

Widget _section(String name) => SliverToBoxAdapter(
  child: Padding(
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
    child: Text(name, style: heading(23)),
  ),
);
Widget _songList(Music m, List<Track> songs, {ValueChanged<Track>? onSelect}) =>
    SliverList.builder(
      itemCount: songs.length,
      itemBuilder: (_, i) => TrackRow(
        music: m,
        track: songs[i],
        onTap: () {
          onSelect?.call(songs[i]);
          m.play(songs, i);
        },
      ),
    );
Widget _rows(
  List<_Group> groups,
  ValueChanged<_Group> open, {
  ValueChanged<_Group>? onForget,
}) => SliverList.builder(
  itemCount: groups.length,
  itemBuilder: (context, i) {
    final desktop = desktopLayout(context);
    final g = groups[i];
    return ListTile(
      contentPadding: _sides,
      onTap: () => open(g),
      leading: g.tracks.isNotEmpty && g.kind != _Kind.favorites
          ? Cover(
              g.tracks.first,
              size: desktop ? 56 : 48,
              radius: g.kind == _Kind.artist ? 28 : 9,
            )
          : CircleAvatar(
              radius: 24,
              backgroundColor: _peach,
              child: Icon(
                g.kind == _Kind.favorites
                    ? Icons.favorite_rounded
                    : Icons.queue_music,
                color: surface,
              ),
            ),
      title: Text(
        g.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: desktop ? 18 : null,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        g.subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: _muted),
      ),
      trailing: onForget == null
          ? const Icon(Icons.chevron_right_rounded, color: _muted)
          : IconButton(
              tooltip: 'Forget',
              onPressed: () => onForget(g),
              icon: const Icon(Icons.close_rounded, size: 20, color: _muted),
            ),
    );
  },
);
Widget _empty(BuildContext context, Music m) => SliverToBoxAdapter(
  child: Center(
    child: TextButton(
      onPressed: () => m.showImport(context),
      child: const Text('Import music'),
    ),
  ),
);
Widget _grid(
  List<_Group> groups,
  ValueChanged<_Group> open, {
  bool genres = false,
}) => SliverPadding(
  padding: _sides,
  sliver: SliverLayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.crossAxisExtent;
      final desktop = desktopLayout(context);
      final count = (width / (desktop ? 225 : 195)).round().clamp(2, 8);
      final side = (width - (count - 1) * 14) / count;
      return SliverGrid.builder(
        itemCount: groups.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: count,
          crossAxisSpacing: 14,
          mainAxisSpacing: 16,
          mainAxisExtent: genres
              ? (desktop ? 140 : 104)
              : desktop
              ? side + 10 + MediaQuery.textScalerOf(context).scale(36) * 1.45
              : side + 54,
        ),
        itemBuilder: (_, i) {
          final group = groups[i];
          final t = group.tracks.first;
          return InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => open(group),
            child: genres
                ? Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: Color.lerp(surface, t.color, .49),
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          right: -8,
                          bottom: -20,
                          child: Transform.rotate(
                            angle: .28,
                            child: Cover(
                              t,
                              size: desktop ? 108 : 86,
                              radius: 8,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            group.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: heading(desktopLayout(context) ? 22 : 18),
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Cover(t, size: side, radius: 14),
                      const SizedBox(height: 8),
                      Text(
                        group.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: desktop ? 18 : 16,
                          letterSpacing: -.5,
                        ),
                      ),
                      Text(
                        t.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: desktop ? 15 : 14,
                          color: _muted,
                        ),
                      ),
                    ],
                  ),
          );
        },
      );
    },
  ),
);
