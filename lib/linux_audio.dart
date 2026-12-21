import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' show DefaultShuffleOrder;
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:media_kit/media_kit.dart';
import 'package:synchronized/synchronized.dart';

/// A "Play next" insertion should follow its predecessor even in shuffle
/// mode. The initial order is randomized by just_audio when it loads.
class LinuxShuffleOrder extends DefaultShuffleOrder {
  @override
  void insert(int index, int count) {
    if (indices.isEmpty) {
      indices.addAll(List.generate(count, (i) => i));
      return;
    }
    final slot = indices.indexOf(index - 1) + 1;
    for (var i = 0; i < indices.length; i++) {
      if (indices[i] >= index) indices[i] += count;
    }
    indices.insertAll(slot, List.generate(count, (i) => index + i));
  }
}

/// Linux implementation for Hello Res's flat playlists of local files.
/// Keep just_audio's order authoritative, including when tracks are repeated.
class LinuxAudio extends JustAudioPlatform {
  static void register() {
    JustAudioPlatform.instance = LinuxAudio();
  }

  final _players = <String, _LinuxPlayer>{};

  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async {
    MediaKit.ensureInitialized();
    final player = _LinuxPlayer(request.id);
    try {
      await player.configure();
    } catch (_) {
      await player.close();
      rethrow;
    }
    _players[request.id] = player;
    return player;
  }

  @override
  Future<DisposePlayerResponse> disposePlayer(
    DisposePlayerRequest request,
  ) async {
    await _players.remove(request.id)?.close();
    return DisposePlayerResponse();
  }

  @override
  Future<DisposeAllPlayersResponse> disposeAllPlayers(
    DisposeAllPlayersRequest request,
  ) async {
    final players = _players.values.toList();
    _players.clear();
    await Future.wait(players.map((p) => p.close()));
    return DisposeAllPlayersResponse();
  }
}

class _LinuxPlayer extends AudioPlayerPlatform {
  _LinuxPlayer(super.id);

  final _player = Player(
    configuration: const PlayerConfiguration(
      title: 'Hello Res',
      protocolWhitelist: ['file'],
    ),
  );
  NativePlayer get _mpv => _player.platform as NativePlayer;
  final _lock = Lock();
  final _events = StreamController<PlaybackEventMessage>.broadcast(sync: true);
  final _songs = <Media>[];
  // Native playlist position -> just_audio queue index.
  List<int> _order = [];
  List<int> _shuffleOrder = [];
  bool _shuffle = false;
  bool _playing = false;
  bool _completed = false;
  bool _changing = false;
  int _index = 0;
  Completer<void>? _opening;
  bool _started = false;

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _events.stream;

  Future<void> configure() async {
    await _mpv.setProperty('gapless-audio', 'yes');
    await _mpv.setProperty('prefetch-playlist', 'yes');
    await _mpv.setProperty('video', 'no');
    final streams = _player.stream;
    streams.position.listen((_) => _emit());
    streams.duration.listen((_) => _emit());
    // mpv reports EOF for each file, even when it is about to continue
    // straight into the next one. Only pause at the end of the whole queue.
    streams.completed.listen((done) {
      _completed =
          done &&
          !_changing &&
          _order.isNotEmpty &&
          _index == _order.last &&
          _player.state.playlistMode == PlaylistMode.none;
      _emit();
    });
    streams.playlist.listen((list) {
      if (_changing || list.index >= _order.length || list.index < 0) return;
      _index = _order[list.index];
      _emit();
    });
    streams.buffering.listen((busy) {
      if (busy) _started = true;
      if (!busy && _started) {
        _opening?.complete();
        _opening = null;
      }
      _emit();
    });
    streams.error.listen((message) {
      final opening = _opening;
      if (opening != null) {
        _opening = null;
        opening.completeError(PlatformException(code: '1', message: message));
      } else {
        _emit(error: message);
      }
    });
  }

  void _emit({String? error, Duration? position, bool loading = false}) {
    if (_events.isClosed || _songs.isEmpty || (_changing && !loading)) return;
    final state = _player.state;
    final status = loading
        ? ProcessingStateMessage.loading
        : _completed
        ? ProcessingStateMessage.completed
        : state.buffering && _playing
        ? ProcessingStateMessage.buffering
        : ProcessingStateMessage.ready;
    _events.add(
      PlaybackEventMessage(
        processingState: status,
        updateTime: DateTime.now(),
        updatePosition: position ?? state.position,
        bufferedPosition: state.buffer,
        duration: loading ? null : state.duration,
        currentIndex: _index,
        icyMetadata: null,
        androidAudioSessionId: null,
        errorCode: error == null ? null : 1,
        errorMessage: error,
      ),
    );
  }

  Media _file(AudioSourceMessage source) {
    final uri = Uri.parse((source as UriAudioSourceMessage).uri);
    // media_kit uses one path per line in its temporary mpv playlist.
    if (!uri.isScheme('file') || uri.toFilePath().contains(RegExp(r'[\r\n]'))) {
      throw PlatformException(code: '1', message: 'Invalid local audio path');
    }
    return Media(uri.toString());
  }

  List<int> get _indices => _shuffle
      ? List.of(_shuffleOrder)
      : List.generate(_songs.length, (i) => i);

  Future<void> _open(
    int index,
    Duration position, {
    bool replace = false,
  }) async {
    _completed = false;
    _index = index;
    _changing = true;
    // During a crossfade the second player must keep playing until the
    // primary player has actually reached the new song.
    if (replace) _emit(loading: true, position: position);
    try {
      await _player.pause();
      if (!await File(_songs[index].uri).exists()) {
        throw PlatformException(code: '1', message: 'Audio file unavailable');
      }
      _started = false;
      final ready = _opening = Completer<void>();
      // A decoder error can arrive before open() returns.
      ready.future.ignore();
      if (replace) {
        _order = _indices;
        final playlist = Playlist([
          for (final i in _order) _songs[i],
        ], index: _order.indexOf(index));
        await _player.open(playlist, play: false);
      } else {
        await _mpv.setProperty(
          'playlist-pos',
          _order.indexOf(index).toString(),
        );
      }
      await ready.future.timeout(const Duration(seconds: 10));
      if (position > Duration.zero || _player.state.completed) {
        await _player.seek(position);
      }
      if (_playing) await _player.play();
    } catch (_) {
      _playing = false;
      await _player.stop();
      _order.clear();
      _changing = false;
      _emit(error: 'Could not open this audio file');
      rethrow;
    } finally {
      _opening = null;
      _changing = false;
      if (_order.isNotEmpty) _emit(position: position);
    }
  }

  @override
  Future<LoadResponse> load(LoadRequest request) =>
      _lock.synchronized(() async {
        final source =
            request.audioSourceMessage as ConcatenatingAudioSourceMessage;
        _songs
          ..clear()
          ..addAll(source.children.map(_file));
        _shuffleOrder = List.of(source.shuffleOrder);
        if (_songs.isEmpty) {
          _order.clear();
          await _player.stop();
          return LoadResponse(duration: null);
        }
        await _open(
          request.initialIndex ?? 0,
          request.initialPosition ?? Duration.zero,
          replace: true,
        );
        return LoadResponse(duration: _player.state.duration);
      });

  @override
  Future<SeekResponse> seek(SeekRequest request) =>
      _lock.synchronized(() async {
        final target = request.position ?? Duration.zero;
        final index = request.index ?? _index;
        if (index != _index || _order.isEmpty) {
          await _open(index, target, replace: _order.isEmpty);
        } else {
          _completed = false;
          await _player.seek(target);
          _emit(position: target);
        }
        return SeekResponse();
      });

  @override
  Future<PlayResponse> play(PlayRequest request) async {
    _playing = true;
    if (_songs.isNotEmpty && !_changing) await _player.play();
    return PlayResponse();
  }

  @override
  Future<PauseResponse> pause(PauseRequest request) async {
    _playing = false;
    await _player.pause();
    return PauseResponse();
  }

  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async {
    // mpv uses cubic volume, just_audio expects a linear amplitude.
    await _player.setVolume(math.pow(request.volume, 1 / 3).toDouble() * 100);
    return SetVolumeResponse();
  }

  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async {
    await _player.setRate(request.speed);
    return SetSpeedResponse();
  }

  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async {
    await _player.setPlaylistMode(switch (request.loopMode) {
      LoopModeMessage.off => PlaylistMode.none,
      LoopModeMessage.one => PlaylistMode.single,
      LoopModeMessage.all => PlaylistMode.loop,
    });
    return SetLoopModeResponse();
  }

  @override
  Future<SetShuffleModeResponse> setShuffleMode(
    SetShuffleModeRequest request,
  ) => _lock.synchronized(() async {
    _shuffle = request.shuffleMode == ShuffleModeMessage.all;
    if (_order.isNotEmpty) await _applyShuffle();
    return SetShuffleModeResponse();
  });

  @override
  Future<SetShuffleOrderResponse> setShuffleOrder(
    SetShuffleOrderRequest request,
  ) => _lock.synchronized(() async {
    final source =
        request.audioSourceMessage as ConcatenatingAudioSourceMessage;
    _shuffleOrder = List.of(source.shuffleOrder);
    if (_shuffle && _order.isNotEmpty) await _applyShuffle();
    return SetShuffleOrderResponse();
  });

  Future<void> _applyShuffle() async {
    // media_kit copies its playlist on each move. For large libraries, load
    // the entire new order once instead of doing thousands of copies.
    if (_songs.length > 100) {
      await _open(_index, _player.state.position, replace: true);
    } else {
      await _reorder();
    }
  }

  // Reorder in place so edits never restart the current decoder. Compare
  // source objects by identity because distinct entries may share a URI.
  Future<void> _reorder({Media? moved}) async {
    final order = _indices;
    final native = List.of(_player.state.playlist.medias);
    final current = native[_order.indexOf(_index)];
    _changing = true;
    try {
      if (moved != null) {
        final from = native.indexWhere((m) => identical(m, moved));
        final to = order.indexWhere((i) => identical(_songs[i], moved));
        if (from != to) {
          // mpv's destination is a slot in the list before the move.
          await _player.move(from, from < to ? to + 1 : to);
          native.insert(to, native.removeAt(from));
        }
      }
      final retained = Set<Media>.identity()..addAll(_songs);
      for (var i = native.length - 1; i >= 0; i--) {
        if (!retained.contains(native[i])) {
          await _player.remove(i);
          native.removeAt(i);
        }
      }
      for (var i = 0; i < order.length; i++) {
        final song = _songs[order[i]];
        var from = native.indexWhere((m) => identical(m, song), i);
        if (from < 0) {
          await _player.add(song);
          from = native.length;
          native.add(song);
        }
        if (from != i) {
          await _player.move(from, i);
          native.insert(i, native.removeAt(from));
        }
      }
      _order = order;
      _index = _songs.indexWhere((m) => identical(m, current));
    } finally {
      _changing = false;
    }
    _emit();
  }

  @override
  Future<ConcatenatingInsertAllResponse> concatenatingInsertAll(
    ConcatenatingInsertAllRequest request,
  ) => _lock.synchronized(() async {
    _songs.insertAll(request.index, request.children.map(_file));
    _shuffleOrder = List.of(request.shuffleOrder);
    await _reorder();
    return ConcatenatingInsertAllResponse();
  });

  @override
  Future<ConcatenatingMoveResponse> concatenatingMove(
    ConcatenatingMoveRequest request,
  ) => _lock.synchronized(() async {
    final moved = _songs.removeAt(request.currentIndex);
    _songs.insert(request.newIndex, moved);
    _shuffleOrder = List.of(request.shuffleOrder);
    await _reorder(moved: moved);
    return ConcatenatingMoveResponse();
  });

  @override
  Future<ConcatenatingRemoveRangeResponse> concatenatingRemoveRange(
    ConcatenatingRemoveRangeRequest request,
  ) => _lock.synchronized(() async {
    _songs.removeRange(request.startIndex, request.endIndex);
    _shuffleOrder = List.of(request.shuffleOrder);
    await _reorder();
    return ConcatenatingRemoveRangeResponse();
  });

  Future<void> close() => _lock.synchronized(() async {
    await _events.close();
    await _player.dispose();
  });
}
