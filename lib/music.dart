import 'dart:async';
import 'dart:math' as math;
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AppExitType;
import 'package:dbus/dbus.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show PlatformException, MethodChannel, ServicesBinding;
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'recap.dart';
import 'studio_design.dart';
import 'library_io.dart';
import 'linux_audio.dart' show LinuxShuffleOrder;
import 'listening.dart';
import 'portraits.dart';
import 'player_layer.dart' show PlayerNavigation;
import 'haptics.dart';
import 'device_library.dart';
import 'track.dart';
import 'waveform.dart';
import 'widgets.dart';
import 'updates.dart';
export 'track.dart';
part 'sheets.dart';
part 'listening_pages.dart';
part 'settings.dart';
part 'playback_tools.dart';
part 'mpris.dart';

final notices = GlobalKey<ScaffoldMessengerState>();

class Music extends ChangeNotifier {
  StudioLibrary designs = StudioLibrary();
  StudioDesign get studio => designs.active;
  Future<bool> saveStudio(StudioLibrary draft) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      if (!await prefs.setString('studio.v1', draft.encode())) return false;
      designs = draft;
      _change();
      return true;
    } catch (_) {
      return false;
    }
  }

  final navigation = PlayerNavigation();
  final listening = ListeningLog();
  final eq = AndroidEqualizer();
  bool photos = true,
      living = true,
      wordSync = true,
      trackStats = true,
      eqEnabled = false;
  double speed = 1;
  int crossfade = 0;
  DateTime? bedtime;
  Timer? _sleep;
  Timer? _mix;
  (String, String)? _skipOverlap;
  AudioPlayer? _incoming;

  bool _editing = false;
  double _gain = 1;
  double _volume = 1;
  double _mixFraction = 0;
  MprisService? _mpris;

  double get volume => _volume;
  void setVolume(double value) {
    if (!value.isFinite) return;
    _volume = value.clamp(0.0, 1.0);
    _applyVolume();
    _change();
  }

  void _applyVolume() {
    _audio?.setVolume(_volume * _gain * (1 - _mixFraction));
    _incoming?.setVolume(_volume * _mixFraction);
  }

  void setSpeed(double value) {
    if (!value.isFinite || value < .5 || value > 2) return;
    _cancelMix();
    speed = value;
    _audio?.setSpeed(value);
    _prefs?.setDouble('speed', value);
    _change();
  }

  void settings(BuildContext context) => _openPage(context, _Settings(this));
  void timeline(BuildContext context) =>
      _openPage(context, _TimelinePage(this));
  void _saveListening() {
    listening.checkpoint();
    listening.flush((key, data) => _prefs?.setString(key, data));
  }

  void _syncListening() {
    final active =
        trackStats &&
        _loaded &&
        !_loadingQueue &&
        _audio?.playing == true &&
        _audio?.processingState == ProcessingState.ready;
    listening.change(active ? current.id : null);
    if (!active) _saveListening();
  }

  final _io = LibraryIO();
  final _device = DeviceLibrary();
  List<Track> _manual = const [], _found = const [];
  bool _ready = false, _scanAgain = false;
  String _access = '';
  bool scanning = false;
  bool get phoneAvailable => Platform.isAndroid;
  bool get hasAccess => _access == 'granted';
  bool get needsAccess =>
      phoneAvailable && (_access == 'denied' || _access == 'settings');
  int get phoneCount => _found.length;
  final progress = ValueNotifier(Duration.zero);
  final waveform = Waveform();
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  AudioPlayer? _audio;
  SharedPreferences? _prefs;
  List<Track> tracks = demos, queue = demos;
  Map<String, Track> _catalog = {for (final t in demos) t.id: t};
  int index = 0, repeat = 0;
  bool shuffle = false, playing = false, busy = false, importing = false;
  Duration duration = Duration.zero;
  Duration get position => progress.value;
  // The normal position stream can be 200 ms apart. The waveform samples
  // the player's clock at paint time without sending frame ticks to lyrics.
  Duration get playbackPosition =>
      _loaded && playing && !busy ? _audio!.position : position;
  final Set<String> _likes = {};
  final List<String> _history = [];
  final Map<String, List<String>> _lists = {};
  Track get current => queue[index];
  bool get liked => isLiked(current);
  bool isLiked(Track track) => _likes.contains(track.id);
  List<Track> _resolve(Iterable<String> ids) =>
      ids.map((id) => _catalog[id]).whereType<Track>().toList();
  List<Track> get favorites => _resolve(_likes.toList().reversed);
  List<Track> get recent => _resolve(_history);
  Map<String, List<Track>> get playlists =>
      _lists.map((name, ids) => MapEntry(name, _resolve(ids)));
  int _request = 0;
  bool _loadingQueue = false, _disposed = false;
  bool _loaded = false;
  Timer? _checkpoint;
  (String, bool, String?)? _widgetState;
  void _change() {
    if (Platform.isAndroid && _ready && !_disposed) {
      final state = (current.id, playing, current.artwork);
      if (state != _widgetState) {
        _widgetState = state;
        current.deviceArt?.request();
        const MethodChannel('dev.swar.hello_res/phone')
            .invokeMethod<void>('widget', {
              'title': current.title,
              'artist': current.artist,
              'playing': playing,
              'cover': current.demo ? null : current.artwork,
            })
            .catchError((Object _) {});
      }
    }
    if (!_disposed) notifyListeners();
  }

  void _notice(String message) {
    notices.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
      );
  }

  void _rebuildCatalog() {
    tracks = [..._manual, ..._found, ...demos];
    _catalog = {for (final track in tracks) track.id: track};
  }

  void refreshOnResume() {
    if (_ready && phoneAvailable && !scanning && !importing) {
      unawaited(scanPhone());
    }
  }

  Future<void> scanPhone({bool ask = false, bool announce = false}) async {
    if (!phoneAvailable || _disposed) return;
    if (scanning) {
      _scanAgain = true;
      return;
    }
    scanning = true;
    if (_ready) _change();
    try {
      _access = await _device.status(ask: ask);
      if (_disposed) return;
      final result = hasAccess ? await _device.scan(_manual) : <Track>[];
      if (_disposed) return;
      _found = result;
      _rebuildCatalog();
      if (_ready) await _syncQueue();
      if (announce && hasAccess) {
        _notice(
          phoneCount == 0
              ? 'No new music found on your phone.'
              : '$phoneCount ${phoneCount == 1 ? 'song' : 'songs'} on your phone',
        );
      }
    } catch (e) {
      if (e is PlatformException && e.code == 'permission') {
        _found = const [];
        _access = 'denied';
        _rebuildCatalog();
        if (_ready) await _syncQueue();
      } else {
        debugPrint('Music discovery: $e');
        _notice('Couldn’t scan your phone. Retry from Library.');
      }
    } finally {
      scanning = false;
      if (_ready) _change();
      if (_scanAgain && !_disposed) {
        _scanAgain = false;
        unawaited(scanPhone());
      }
    }
  }

  Future<void> _syncQueue() async {
    // A library refresh must not interrupt a playing playlist. Replace its
    // sources only if an item disappeared or permission was withdrawn.
    if (_loadingQueue || _disposed) return;
    final kept = _resolve(queue.map((t) => t.id));
    if (kept.length == queue.length) {
      queue = List.unmodifiable(kept);
      return;
    }
    final at = kept.indexWhere((t) => t.id == current.id);
    final canResume = at >= 0;
    if (!canResume) await _audio?.pause();
    await _load(
      kept.isEmpty ? demos : kept,
      canResume ? at : 0,
      autoplay: canResume && playing,
      resume: canResume ? position : Duration.zero,
    );
  }

  Future<void> init() async {
    var resume = Duration.zero;
    _device.listen(
      onChange: () {
        if (_ready) unawaited(scanPhone());
      },
      onArtwork: _change,
    );
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      designs = StudioLibrary.decode(p.getString('studio.v1'));
      photos = p.getBool('photos') ?? true;
      living = p.getBool('living') ?? true;
      trackStats = p.getBool('trackStats') ?? true;
      wordSync = p.getBool('wordSync') ?? true;
      Haptic.enabled = p.getBool('haptics') ?? true;
      eqEnabled = p.getBool('eq') ?? false;
      speed = p.getDouble('speed') ?? 1;
      crossfade = p.getInt('crossfade') ?? 0;
      for (final key in p.getKeys().where(
        (key) => key.startsWith(ListeningLog.prefix),
      )) {
        listening.restore(key, p.getString(key) ?? '{}');
      }
      _manual = await _io.load();
      _rebuildCatalog();
      await scanPhone();
      _likes.addAll(p.getStringList('likes') ?? []);
      _history.addAll(p.getStringList('history') ?? []);
      // Request the covers visible through the opening before offscreen tabs
      // can enqueue their artwork on the same worker.
      tracks.firstOrNull?.deviceArt?.request();
      for (final track in recent.take(3)) {
        track.deviceArt?.request();
      }
      final data =
          jsonDecode(p.getString('lists') ?? '{}') as Map<String, dynamic>;
      for (final e in data.entries) {
        _lists[e.key] = List<String>.from(e.value);
      }
      final saved = _resolve(p.getStringList('queue') ?? []);
      queue = saved.isEmpty ? tracks : saved;
      final id = p.getString('current');
      final slot = p.getInt('queueIndex') ?? -1;
      // Play next can put the same song in the queue more than once.
      final i = slot >= 0 && slot < queue.length && queue[slot].id == id
          ? slot
          : queue.indexWhere((t) => t.id == id);
      if (i >= 0) {
        index = i;
        resume = Duration(milliseconds: p.getInt('position') ?? 0);
      }
    } catch (e) {
      debugPrint('Library restore: $e');
      _notice('Couldn’t restore your library.');
    }
    if (_disposed) return;
    _ready = true;
    if (Platform.isAndroid) {
      JustAudioBackground.isFavorite = _likes.contains;
      JustAudioBackground.setShuffle = (enabled) async {
        if (!_disposed && shuffle != enabled) await toggleShuffle();
      };
      JustAudioBackground.setFavorite = (id, liked) {
        final song = _catalog[id];
        if (!_disposed && song != null && isLiked(song) != liked) _like(song);
      };
    }
    _change();
    if (_access == 'new') unawaited(scanPhone(ask: true, announce: true));
    try {
      final a = _audio = AudioPlayer(
        audioPipeline: AudioPipeline(
          androidAudioEffects: [if (Platform.isAndroid) eq],
        ),
      );
      if (speed != 1) await a.setSpeed(speed);
      _checkpoint = Timer.periodic(const Duration(seconds: 10), (_) {
        _saveListening();
        if (playing && !_loadingQueue) {
          _prefs?.setInt('position', position.inMilliseconds);
        }
      });
      _subscriptions.addAll([
        a.positionStream.listen((value) {
          if (!_loadingQueue) {
            progress.value = value;
            if (crossfade > 0 && playing && !busy && _loaded) {
              _prepareMix(value);
            }
          }
        }),
        a.durationStream.listen((value) {
          duration = value ?? Duration.zero;
          _change();
        }),
        a.currentIndexStream.listen((value) {
          if (_loadingQueue ||
              _editing ||
              value == null ||
              value >= queue.length ||
              value == index) {
            return;
          }
          if (_incoming != null) _cancelMix();
          index = value;
          _syncListening();
          waveform.select(current);
          if (playing) {
            _remember();
          } else {
            _prefs?.setString('current', current.id);
            _prefs?.setInt('position', 0);
          }
          _change();
        }),
        a.playerStateStream.listen((state) {
          _syncListening();
          if (!state.playing ||
              state.processingState != ProcessingState.ready) {
            _cancelMix();
          }
          final wasPlaying = playing;
          playing =
              state.playing &&
              state.processingState != ProcessingState.completed;
          busy =
              state.processingState == ProcessingState.loading ||
              state.processingState == ProcessingState.buffering;
          if (!wasPlaying && playing && !_loadingQueue) _remember();
          if (state.processingState == ProcessingState.completed &&
              state.playing) {
            unawaited(a.pause());
          }
          _change();
        }),
        a.errorStream.listen((error) {
          debugPrint('Audio: $error');
          if (!_loadingQueue) _resetFailedPlayback();
          _notice('Couldn’t play this file. Check its location or format.');
        }),
      ]);
      await _load(queue, index, autoplay: false, resume: resume);
      if (Platform.isAndroid) unawaited(_restoreEq());
      if (Platform.isLinux && !_disposed) {
        final service = _mpris = MprisService(this);
        unawaited(service.start());
        _subscriptions.add(
          a.positionDiscontinuityStream.listen((event) {
            if (event.reason == PositionDiscontinuityReason.seek) {
              service.seeked(event.event.updatePosition);
            }
          }),
        );
      }
    } catch (e) {
      debugPrint('Audio unavailable: $e');
      _notice('Audio is unavailable. Check your output device.');
    }
  }

  AudioSource _source(Track t) {
    final art = t.artwork;
    final tag = MediaItem(
      id: t.id,
      album: t.album,
      title: t.title,
      artist: t.artist,
      genre: t.genre.isEmpty ? null : t.genre,
      // Queue tags are snapshots. Phone covers may still be loading here.
      artUri:
          t.deviceArt?.sessionUri ??
          (art == null
              ? null
              : t.demo
              ? (Platform.isAndroid ? sessionCover(['demo', t.id]) : null)
              : Uri.file(art)),
    );
    if (t.fromPhone) return AudioSource.uri(Uri.parse(t.source), tag: tag);
    return t.demo
        ? AudioSource.asset(t.source, tag: tag)
        : AudioSource.file(t.source, tag: tag);
  }

  Future<void> _load(
    List<Track> items,
    int start, {
    bool autoplay = true,
    Duration resume = Duration.zero,
  }) async {
    final a = _audio;
    if (a == null || items.isEmpty) return;
    _cancelMix();
    final request = ++_request;
    _loadingQueue = true;
    _syncListening();
    _loaded = false;
    queue = List.unmodifiable(items);
    index = start;
    waveform.select(current);
    progress.value = resume;
    duration = Duration.zero;
    busy = true;
    _change();
    try {
      await a.setAudioSources(
        queue.map(_source).toList(),
        initialIndex: start,
        shuffleOrder: Platform.isLinux ? LinuxShuffleOrder() : null,
        initialPosition: resume,
      );
      if (request != _request || _disposed) return;
      _loaded = true;
      _loadingQueue = false;
      _syncListening();
      duration = a.duration ?? Duration.zero;
      _prefs?.setStringList('queue', queue.map((t) => t.id).toList());
      if (autoplay) {
        _remember();
        _start();
      }
    } catch (e) {
      if (request == _request) {
        debugPrint('Track load: $e');
        _resetFailedPlayback();
        _notice('Couldn’t open this track. Try another song.');
      }
    } finally {
      if (request == _request) {
        _loadingQueue = false;
        busy = false;
        _change();
      }
    }
  }

  // A failed mpv open can leave just_audio's play intent set. Force the
  // next Play or Skip to reload the queue instead of resuming a stale source.
  void _resetFailedPlayback() {
    if (!Platform.isLinux || _disposed) return;
    _loaded = false;
    _cancelMix();
    unawaited(
      _audio?.pause().catchError((Object error) {
        debugPrint('Pause after playback error: $error');
      }),
    );
    playing = busy = false;
    progress.value = duration = Duration.zero;
    _syncListening();
    _change();
  }

  void _start() {
    final request = _request;
    unawaited(
      _audio?.play().catchError((Object e) {
        if (request != _request || _disposed) return;
        debugPrint('Playback: $e');
        _resetFailedPlayback();
        _notice('Playback failed. Try another song.');
      }),
    );
  }

  void _remember() {
    _history.remove(current.id);
    _history.insert(0, current.id);
    if (_history.length > 80) _history.removeLast();
    _prefs?.setStringList('history', _history);
    _prefs?.setString('current', current.id);
    _prefs?.setInt('position', 0);
  }

  // Remove libmpv's native callbacks before GTK shuts down the Dart engine.
  Future<void> prepareForExit() async {
    await savePosition();
    _checkpoint?.cancel();
    _sleep?.cancel();
    _mix?.cancel();
    _loaded = false;
    final players = [_audio, _incoming].whereType<AudioPlayer>();
    _audio = _incoming = null;
    await Future.wait(_subscriptions.map((s) => s.cancel()));
    await Future.wait(players.map((player) => player.dispose()));
  }

  Future<void> savePosition() async {
    _saveListening();
    final prefs = _prefs;
    if (!_loaded || _loadingQueue || prefs == null) return;
    final at = playbackPosition;
    try {
      await Future.wait([
        prefs.setString('current', current.id),
        prefs.setInt('queueIndex', index),
        prefs.setStringList('queue', queue.map((t) => t.id).toList()),
        prefs.setInt('position', at >= duration ? 0 : at.inMilliseconds),
      ]);
    } catch (e) {
      debugPrint('Playback checkpoint: $e');
    }
  }

  void play(List<Track> songs, int at) {
    if (songs.isEmpty || at < 0 || at >= songs.length) return;
    if (_loaded &&
        songs.length == queue.length &&
        (identical(songs, queue) ||
            Iterable<int>.generate(
              songs.length,
            ).every((i) => songs[i].id == queue[i].id))) {
      playAt(at);
    } else {
      unawaited(_load(songs, at));
    }
  }

  Future<void> playAt(int at) async {
    _cancelMix();
    if (at < 0 || at >= queue.length) return;
    if (!_loaded) {
      await _load(queue, at);
      return;
    }
    try {
      await _audio!.seek(Duration.zero, index: at);
      _start();
    } catch (e) {
      _resetFailedPlayback();
      _notice('Couldn’t skip to this track.');
    }
  }

  void toggle() {
    final a = _audio;
    if (a == null) return;
    if (!_loaded) {
      unawaited(_load(queue, index));
      return;
    }
    if (playing) {
      a.pause();
      savePosition();
    } else if (a.processingState == ProcessingState.completed) {
      playAt(index);
    } else {
      _start();
    }
  }

  // Explicit skips follow the shuffled order, even when repeat-one would
  // make the decoder's automatic nextIndex refer to the current song.
  int adjacentIndex(int step) {
    final order = shuffle ? _audio?.effectiveIndices : null;
    if (order != null && order.length == queue.length) {
      final slot = order.indexOf(index);
      if (slot >= 0) return order[(slot + step) % order.length];
    }
    return (index + step) % queue.length;
  }

  /// A swipe changes the selection without starting a paused player.
  Future<void> switchTrack(int at) async {
    _cancelMix();
    if (at < 0 || at >= queue.length || at == index || _loadingQueue) return;
    if (!_loaded) {
      await _load(queue, at, autoplay: playing);
      return;
    }
    try {
      await _audio!.seek(Duration.zero, index: at);
    } catch (e) {
      _resetFailedPlayback();
      _notice('Couldn’t skip to this track.');
    }
  }

  void next() => playAt(adjacentIndex(1));
  void previous() {
    if (position.inSeconds >= 4) {
      seek(Duration.zero);
      return;
    }
    playAt(adjacentIndex(-1));
  }

  void seek(Duration value) {
    _cancelMix();
    if (duration <= Duration.zero) return;
    final to = Duration(
      milliseconds: value.inMilliseconds.clamp(0, duration.inMilliseconds),
    );
    progress.value = to;
    final request = _request;
    unawaited(
      _audio?.seek(to).catchError((Object e) {
        if (request != _request || _disposed) return;
        _resetFailedPlayback();
        _notice('Couldn’t seek in this track.');
      }),
    );
    if (!playing && _loaded && !_loadingQueue) savePosition();
  }

  Future<void> toggleShuffle() async {
    _cancelMix();
    shuffle = !shuffle;
    _change();
    if (shuffle) await _audio?.shuffle();
    await _audio?.setShuffleModeEnabled(shuffle);
  }

  void toggleRepeat() => _setRepeat((repeat + 1) % 3);

  void _setRepeat(int value) {
    _cancelMix();
    repeat = value;
    _audio?.setLoopMode([LoopMode.off, LoopMode.all, LoopMode.one][repeat]);
    _change();
  }

  void toggleLike([Track? track]) => _like(track ?? current);
  void _like(Track song) {
    if (!_likes.add(song.id)) _likes.remove(song.id);
    _prefs?.setStringList('likes', _likes.toList());
    if (Platform.isAndroid) JustAudioBackground.refreshFavorite(song.id);
    _change();
  }

  void _saveLists() {
    _prefs?.setString('lists', jsonEncode(_lists));
    _change();
  }

  /// Opens a local desktop file, reusing its existing library entry if present.
  Future<bool> openFile(String path) async {
    if (importing || _disposed) return false;
    importing = true;
    _change();
    try {
      final file = File(path).absolute;
      if (!await file.exists()) return false;
      final added = await _io.importFile(tracks, file.path);
      if (_disposed) return false;
      if (added.isNotEmpty) await _addTracks(added);
      final at = tracks.indexWhere(
        (t) => !t.demo && p.equals(t.source, file.path),
      );
      if (_disposed || at < 0) return false;
      play(tracks, at);
      return true;
    } catch (e) {
      debugPrint('Open file: $e');
      return false;
    } finally {
      importing = false;
      _change();
    }
  }

  Future<void> _addTracks(List<Track> added) async {
    final updated = [...added, ..._manual];
    await _io.save(updated);
    _manual = updated;
    _rebuildCatalog();
    if (hasAccess) await scanPhone();
  }

  Future<void> _import(bool folder) async {
    if (importing) return;
    importing = true;
    _change();
    try {
      final added = await _io.importTracks(tracks, folder: folder);
      if (added.isEmpty) {
        _notice('No new tracks added.');
        return;
      }
      await _addTracks(added);
      _notice(
        'Added ${added.length} ${added.length == 1 ? 'track' : 'tracks'} to Library',
      );
    } catch (e) {
      debugPrint('Import: $e');
      _notice('Import failed. Try a different file or location.');
    } finally {
      importing = false;
      _change();
    }
  }

  void showQueue(BuildContext context) =>
      navigation.push(context, '/queue', this, (_) => _QueuePage(this));
  void showArtist(BuildContext context, String artist) =>
      _listeningPage(context, this, artist: artist);
  void showStats(BuildContext context) => _listeningPage(context, this);
  void showCollection(
    BuildContext context,
    String title,
    List<Track> songs, {
    String? playlist,
  }) => _collection(context, this, title, songs, playlist: playlist);
  void showImport(BuildContext context) => _importSheet(context, this);
  void showMenu(BuildContext context, Track t) => _menu(context, this, t);
  void newPlaylist(BuildContext context) => _newList(context, this);
  @override
  void dispose() {
    listening.change(null);
    _saveListening();
    _disposed = true;
    if (Platform.isAndroid) {
      JustAudioBackground.isFavorite = null;
      JustAudioBackground.setShuffle = null;
      JustAudioBackground.setFavorite = null;
    }
    _mpris?.dispose();
    _device.dispose();
    _checkpoint?.cancel();
    _sleep?.cancel();
    _cancelMix();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _audio?.dispose();
    waveform.dispose();
    progress.dispose();
    super.dispose();
  }
}
