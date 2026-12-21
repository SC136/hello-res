part of 'music.dart';

extension _PlaybackTools on Music {
  Future<void> _restoreEq() async {
    try {
      final params = await eq.parameters.timeout(const Duration(seconds: 5));
      for (final band in params.bands) {
        final gain = _prefs?.getDouble('band.${band.index}');
        if (gain != null) {
          await band.setGain(
            gain.clamp(params.minDecibels, params.maxDecibels),
          );
        }
      }
      if (eqEnabled) await eq.setEnabled(true);
    } on Exception {
      eqEnabled = false;
    }
  }

  void _setTimer(int minutes) {
    _sleep?.cancel();
    _gain = 1;
    _cancelMix();
    _audio?.setVolume(_volume);
    bedtime = minutes == 0
        ? null
        : DateTime.now().add(Duration(minutes: minutes));
    _change();
    if (minutes == 0) return;
    _sleep = Timer.periodic(const Duration(seconds: 1), (timer) async {
      final left = bedtime!.difference(DateTime.now()).inMilliseconds;
      if (left > 30000) return;
      _cancelMix();
      _gain = (left / 30000).clamp(0.0, 1.0);
      _applyVolume();
      if (left <= 0) {
        timer.cancel();
        bedtime = null;
        await _audio?.pause();
        _gain = 1;
        await _audio?.setVolume(_volume);
        _change();
      }
    });
  }

  Future<void> _edit(int from, int? to) async {
    final player = _audio;
    if (player == null ||
        _editing ||
        _loadingQueue ||
        from == to ||
        from >= queue.length ||
        to == null && from == index) {
      return;
    }
    _editing = true;
    _cancelMix();
    try {
      if (to == null) {
        await player.removeAudioSourceAt(from);
      } else {
        await player.moveAudioSource(from, to);
      }
      Haptic.select.fire();
    } catch (_) {
      _notice('Couldn’t update the queue.');
    } finally {
      final items = player.sequence
          .map((s) => _catalog[(s.tag as MediaItem).id])
          .whereType<Track>()
          .toList();
      if (items.isNotEmpty && items.length == player.sequence.length) {
        queue = List.unmodifiable(items);
        index = (player.currentIndex ?? 0).clamp(0, queue.length - 1);
        waveform.select(current);
        _syncListening();
        savePosition();
      }
      _editing = false;
      _change();
    }
  }

  void _cancelMix() {
    final incoming = _incoming;
    if (incoming == null) return;
    _mix?.cancel();
    _incoming = null;
    _mixFraction = 0;
    _applyVolume();
    unawaited(incoming.dispose());
  }

  Future<void> _prepareMix(Duration elapsed) async {
    final player = _audio;
    if (player == null ||
        _incoming != null ||
        _editing ||
        repeat == 2 ||
        _gain < 1 ||
        queue.length < 2 ||
        !(Platform.isAndroid || Platform.isLinux)) {
      return;
    }
    final next = player.nextIndex;
    final remaining = (duration - elapsed).inMilliseconds / speed;
    final span = crossfade * 1000;
    if (next == null ||
        next >= queue.length ||
        next == index ||
        remaining > span + 1800 ||
        remaining < 800 ||
        duration.inMilliseconds < 2 * span * speed) {
      return;
    }
    final pair = (current.id, queue[next].id);
    if (_skipOverlap == pair) return;
    final incoming = _incoming = AudioPlayer(
      handleAudioSessionActivation: false,
      handleInterruptions: false,
    );
    try {
      await incoming.setVolume(0);
      await incoming.setSpeed(speed);
      final length = await incoming.setAudioSource(_source(queue[next]));
      if (_incoming != incoming) return;
      if (length == null || length.inMilliseconds < 2 * span * speed) {
        _skipOverlap = pair;
        _cancelMix();
        return;
      }
      var started = false;
      _mix = Timer.periodic(const Duration(milliseconds: 40), (tick) {
        if (_incoming != incoming) {
          tick.cancel();
          return;
        }
        final left = (duration - player.position).inMilliseconds / speed;
        if (!player.playing || player.nextIndex != next || left > span + 2200) {
          _cancelMix();
          return;
        }
        if (left > span) return;
        if (!started) {
          started = true;
          unawaited(
            incoming.play().catchError((Object _) {
              if (_incoming == incoming) _cancelMix();
            }),
          );
        }
        _mixFraction = (1 - left / span).clamp(0.0, 1.0);
        _applyVolume();
        // mpv starts the next file while its output buffer still contains
        // the end of this one. Hand off before the native playlist advances.
        if (left <= (Platform.isLinux ? 360 : 140)) {
          tick.cancel();
          final at = incoming.position;
          // Keep the outgoing track muted until the primary decoder seeks.
          if (player.nextIndex == next && player.playing) {
            unawaited(
              player
                  .seek(at, index: next)
                  .catchError((Object error) {
                    if (_incoming == incoming) {
                      _skipOverlap = pair;
                      debugPrint('Crossfade: $error');
                    }
                  })
                  .whenComplete(() {
                    if (_incoming == incoming) _cancelMix();
                  }),
            );
          } else {
            _cancelMix();
          }
        }
      });
    } catch (_) {
      if (_incoming == incoming) {
        _skipOverlap = pair;
        _cancelMix();
      }
    }
  }
}
