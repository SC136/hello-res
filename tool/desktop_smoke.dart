// flutter build linux --debug -t tool/desktop_smoke.dart
// Run the bundled executable with optional local audio paths (at least 1s each).
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hello_res/linux_audio.dart';
import 'package:hello_res/track.dart';
import 'package:just_audio/just_audio.dart';

void _record(String value) => File(
  'playback-check.log',
).writeAsStringSync('$value\n', mode: FileMode.append, flush: true);

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isLinux) LinuxAudio.register();
  runApp(
    const MaterialApp(
      home: Scaffold(body: Center(child: Text('Testing playback'))),
    ),
  );
  _record('Opening native audio player');
  final player = AudioPlayer();
  try {
    await player.setVolume(0);
    await _checkPlayer(player).timeout(const Duration(seconds: 60));
    if (Platform.isLinux) await _checkLinuxTransitions(player);
    for (final path in args) {
      _record('Loading ${File(path).uri.pathSegments.last}');
      await player
          .setFilePath(File(path).absolute.path)
          .timeout(const Duration(seconds: 16));
      await _playUntil(player, 0, 350);
      await player.pause();
    }
    await player.dispose().timeout(const Duration(seconds: 5));
    _record('Passed');
    exit(0);
  } catch (e, st) {
    _record('Error $e $st');
    exit(1);
  }
}

void _check(bool ok, String operation) {
  if (!ok) throw StateError('$operation failed');
  _record(operation);
}

Future<void> _playUntil(AudioPlayer player, int index, int millis) async {
  final reached = player.positionStream.firstWhere(
    (p) => player.currentIndex == index && p.inMilliseconds >= millis,
  );
  await Future.any([
    reached,
    player.play().then((_) => reached),
  ]).timeout(const Duration(seconds: 10));
  _record('Playing ${player.currentIndex} at ${player.position}');
}

List<AudioSource> _demos() => [
  for (final t in demos) AudioSource.asset(t.source, tag: t.id),
];

Future<void> _checkPlayer(AudioPlayer player) async {
  await player.setAudioSources(
    _demos(),
    shuffleOrder: Platform.isLinux ? LinuxShuffleOrder() : null,
  );
  await _playUntil(player, 0, 350);
  await player.seek(const Duration(seconds: 8), index: 1);
  await player.positionStream
      .firstWhere((p) => player.currentIndex == 1 && p.inMilliseconds >= 8350)
      .timeout(const Duration(seconds: 10));
  await player.pause();
  _check(!player.playing && player.volume == 0, 'Paused and muted');
  await player.seekToNext();
  _check(player.currentIndex == 2 && !player.playing, 'Next while paused');
  await player.seekToPrevious();
  _check(player.currentIndex == 1, 'Previous');
  await player.setSpeed(1.5);
  _check(player.speed == 1.5, 'Speed');
  await player.setSpeed(1);
  await player.setLoopMode(LoopMode.one);
  _check(player.nextIndex == player.currentIndex, 'Repeat one');
  await player.setLoopMode(LoopMode.all);
  await player.shuffle();
  await player.setShuffleModeEnabled(true);
  final next = player.nextIndex;
  await player.seekToNext();
  _check(next != 1 && player.currentIndex == next, 'Shuffled next');
  if (Platform.isLinux) {
    final slot = player.currentIndex! + 1;
    await player.insertAudioSource(slot, AudioSource.asset(demos.first.source));
    _check(player.nextIndex == slot, 'Play next during shuffle');
    await player.removeAudioSourceAt(slot);
  }
  await player.setShuffleModeEnabled(false);
  await player.setLoopMode(LoopMode.off);
  await player.seek(Duration.zero, index: 0);
  await player.insertAudioSource(
    1,
    AudioSource.asset(demos.last.source, tag: 'copy'),
  );
  await player.moveAudioSource(1, 3);
  await player.removeAudioSourceAt(1);
  _check(
    player.sequence.map((s) => s.tag).join(',') == 'dusk,orbit,copy' &&
        player.currentIndex == 0,
    'Insert, move and remove',
  );
  await player.seekToNext();
  await _playUntil(player, 1, 350);
  await player.pause();
  await player.setAudioSources(
    _demos(),
    initialIndex: 2,
    initialPosition: const Duration(seconds: 5),
  );
  await _playUntil(player, 2, 5500);
  _check(player.position.inSeconds < 8, 'Resume');
  await player.pause();
}

Future<void> _checkLinuxTransitions(AudioPlayer player) async {
  Future<void> advance(int from, int to) async {
    await player.seek(Duration.zero, index: from);
    final end = player.duration!;
    await player.seek(end - const Duration(milliseconds: 700));
    final advanced = player.positionStream.firstWhere(
      (p) =>
          player.currentIndex == to &&
          p.inSeconds == 0 &&
          p.inMilliseconds > 150 &&
          player.playing,
    );
    unawaited(player.play());
    await advanced.timeout(const Duration(seconds: 6));
    await player.pause();
    _record('Auto-advance $from to $to');
  }

  await advance(0, 1);
  await player.setLoopMode(LoopMode.one);
  await advance(1, 1);
  await player.setLoopMode(LoopMode.all);
  await advance(2, 0);
  await player.setLoopMode(LoopMode.off);
  await player.setAudioSources(
    List.generate(
      120,
      (i) => AudioSource.asset(demos[i % demos.length].source),
    ),
    initialIndex: 67,
    initialPosition: const Duration(seconds: 1),
    shuffleOrder: LinuxShuffleOrder(),
  );
  await player.shuffle();
  await player.setShuffleModeEnabled(true);
  _check(player.currentIndex == 67, 'Keep current item in large shuffle');
  await player.setShuffleModeEnabled(false);
  await player.moveAudioSource(67, 4);
  _check(player.currentIndex == 4, 'Move current item');
  await player.removeAudioSourceAt(0);
  _check(player.currentIndex == 3, 'Remove before current item');
  await _playUntil(player, 3, 1400);
  await player.pause();
  final temp = await Directory.systemTemp.createTemp('hello-res-smoke-');
  try {
    try {
      await player.setFilePath('${temp.path}/missing.flac');
      throw StateError('Missing file was accepted');
    } on PlayerException {
      _record('Missing file rejected');
    }
    final bad = await File(
      '${temp.path}/broken.mp3',
    ).writeAsString('Not audio');
    try {
      await player.setFilePath(bad.path).timeout(const Duration(seconds: 12));
      throw StateError('Invalid MP3 was accepted');
    } on PlayerException {
      _record('Invalid MP3 rejected');
    }
    await player.setAudioSources(_demos());
    await _playUntil(player, 0, 350);
    await player.pause();
  } finally {
    await temp.delete(recursive: true);
  }
}
