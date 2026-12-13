// Run in a separate build to check native decoding without changing system volume.
// flutter build windows --debug -t tool/windows_smoke.dart
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:hello_res/track.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const MaterialApp(
      home: Scaffold(body: Center(child: Text('Testing playback'))),
    ),
  );
  final log = File('playback-check.log');
  void record(String value) =>
      log.writeAsStringSync('$value\n', mode: FileMode.append, flush: true);
  record('Opening native audio player');
  final player = AudioPlayer();
  try {
    await player.setVolume(0);
    await player
        .setAudioSources(demos.map((t) => AudioSource.asset(t.source)).toList())
        .timeout(const Duration(seconds: 16));
    record('Loaded ${player.duration}');
    unawaited(player.play());
    await player.positionStream
        .firstWhere((d) => d.inMilliseconds > 350)
        .timeout(const Duration(seconds: 12));
    record('Playing ${player.position}');
    await player.seek(const Duration(seconds: 8), index: 1);
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    record('Seek ${player.currentIndex} ${player.position}');
    if (player.currentIndex != 1 || player.position.inSeconds < 8) {
      throw StateError('Seek failed');
    }
    await player.pause();
    record('Passed');
  } catch (e, st) {
    record('Error $e $st');
    exitCode = 1;
  }
  await player.dispose();
  exit(exitCode);
}
