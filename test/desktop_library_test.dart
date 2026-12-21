import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/library_io.dart';
import 'package:hello_res/lyric_store.dart';
import 'package:path/path.dart' as p;

class _FolderPicker extends FilePicker {
  _FolderPicker(this.directory);
  final String directory;

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    bool lockParentWindow = false,
    String? initialDirectory,
  }) async => directory;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String support;
  late String music;
  setUp(() async {
    final root = await Directory.systemTemp.createTemp('hello-res-folder-');
    addTearDown(() => root.delete(recursive: true));
    support = p.join(root.path, 'support');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => support);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    music = p.join(root.path, 'Music');
    FilePicker.platform = _FolderPicker(music);
  });

  test(
    'Desktop scans albums in place and finds adjacent artwork and lyrics',
    () async {
      final album = p.join(music, '音 #1');
      await Directory(album).create(recursive: true);
      final song = p.join(album, 'Dusk.MP3');
      final cover = p.join(album, 'Cover.PNG');
      await File('assets/audio/dusk.mp3').copy(song);
      await File('assets/covers/dusk.png').copy(cover);
      await File(p.join(album, 'Dusk.LRC')).writeAsString('[00:01]Sunset');
      await File(p.join(album, 'empty.flac')).create();
      if (Platform.isLinux) {
        await Link(p.join(album, 'cycle')).create(music);
      }

      final library = LibraryIO();
      final tracks = await library.importTracks([], folder: true);
      expect(tracks.single.source, song);
      expect(tracks.single.artwork, cover);
      expect(await Directory(p.join(support, 'audio')).exists(), isFalse);
      await library.save(tracks);
      final restored = await library.load();
      expect(await library.importTracks(restored, folder: true), isEmpty);
      expect(await library.importFile(restored, song), isEmpty);
      final lyrics = await const LyricStore().load(restored.single);
      expect(lyrics?.source, LyricSource.sidecar);
      expect(lyrics?.sheet.lines.single.text, 'Sunset');
    },
  );

  // flutter test test/desktop_library_test.dart --dart-define=LIBRARY_SIZE=10000
  test(
    'Desktop library preserves every path across reload and rescan',
    () async {
      const count = int.fromEnvironment('LIBRARY_SIZE', defaultValue: 256);
      // Valid 100 ms, 8 kHz, 8-bit mono WAV files with identical PCM payloads.
      final wav = Uint8List.fromList([
        ...base64Decode(
          'UklGRkQDAABXQVZFZm10IBAAAAABAAEAQB8AAEAfAAABAAgAZGF0YSADAAA=',
        ),
        ...List.filled(800, 128),
      ]);
      for (var i = 0; i < count; i++) {
        final album = Directory(p.join(music, 'Album ${i ~/ 20}'));
        if (i % 20 == 0) album.createSync(recursive: true);
        File(p.join(album.path, 'Artist - Song $i.wav')).writeAsBytesSync(wav);
      }

      final library = LibraryIO();
      final initial = ProcessInfo.currentRss;
      final timer = Stopwatch()..start();
      final tracks = await library.importTracks([], folder: true);
      final imported = timer.elapsedMilliseconds;
      await library.save(tracks);
      final saved = timer.elapsedMilliseconds;
      final restored = await library.load();
      final loaded = timer.elapsedMilliseconds;
      final duplicates = await library.importTracks(restored, folder: true);
      final rescanned = timer.elapsedMilliseconds;
      if (const bool.hasEnvironment('LIBRARY_SIZE')) {
        debugPrint(
          '$count tracks, import ${imported}ms, save ${saved - imported}ms, '
          'load ${loaded - saved}ms, rescan ${rescanned - loaded}ms, '
          'test process RSS ${initial >> 20} MiB before import, '
          '${ProcessInfo.maxRss >> 20} MiB peak',
        );
      }
      expect(tracks.map((t) => t.id).toSet(), hasLength(count));
      expect(restored.map((t) => t.source), tracks.map((t) => t.source));
      expect(duplicates, isEmpty);
      expect(Directory(p.join(support, 'audio')).existsSync(), isFalse);
    },
  );
}
