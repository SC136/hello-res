import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'lyric_sheet.dart';
import 'track.dart';

enum LyricSource {
  embedded('Embedded'),
  sidecar('LRC file'),
  imported('Imported'),
  lrclib('LRCLIB');

  const LyricSource(this.label);
  final String label;
  bool get saved => this == imported || this == lrclib;
}

typedef SongLyrics = ({LyricSheet sheet, LyricSource source});

const _maxBytes = 512 * 1024;
const _phone = MethodChannel('dev.swar.hello_res/phone');

/// Nothing in this store performs a network lookup. Only explicit selections
/// are stored, separately from the source audio and any adjacent LRC files.
class LyricStore {
  const LyricStore();

  Future<File> _file(String id) async {
    final root = await getApplicationSupportDirectory();
    final key = sha256.convert(utf8.encode(id));
    return File(path.join(root.path, 'lyrics', '$key.json'));
  }

  Future<SongLyrics?> load(Track track) async {
    final saved = await _file(track.id);
    if (await saved.exists()) {
      try {
        final data = jsonDecode(await saved.readAsString()) as Map;
        final sheet = parseLyrics(data['text'] as String);
        if (sheet != null) {
          return (
            sheet: sheet,
            source: data['source'] == 'lrclib'
                ? LyricSource.lrclib
                : LyricSource.imported,
          );
        }
      } catch (_) {
        // A broken local override must not hide embedded lyrics.
      }
    }
    if (track.demo) return null;
    String? audioPath = track.source;
    String? sidecar;
    if (track.fromPhone) {
      final info = await _phone.invokeMapMethod<String, String?>('lyrics', {
        'source': track.source,
      });
      audioPath = info?['path'];
      sidecar = info?['text'];
    }
    final onPhone = track.fromPhone;
    return Isolate.run(() => _readLocal(audioPath, sidecar, onPhone));
  }

  Future<SongLyrics> save(Track track, String text, LyricSource source) async {
    final sheet = parseLyrics(text);
    if (sheet == null || !source.saved) throw const FormatException();
    final file = await _file(track.id);
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(
      jsonEncode({'text': text, 'source': source.name}),
      flush: true,
    );
    await temp.rename(file.path);
    return (sheet: sheet, source: source);
  }

  Future<void> forget(Track track) async {
    final file = await _file(track.id);
    if (await file.exists()) await file.delete();
  }

  Future<String?> pick() async {
    final chosen = await FilePicker.platform.pickFiles(
      dialogTitle: 'Choose lyrics',
      type: Platform.isAndroid ? FileType.any : FileType.custom,
      allowedExtensions: Platform.isAndroid ? null : ['lrc', 'txt'],
    );
    if (chosen == null) return null;
    final selected = chosen.files.single;
    if (selected.path == null ||
        selected.size > _maxBytes ||
        !const ['lrc', 'txt'].contains(selected.extension?.toLowerCase())) {
      throw const FormatException();
    }
    final file = File(selected.path!);
    if (await file.length() > _maxBytes) throw const FormatException();
    return _decode(await file.readAsBytes());
  }
}

String _decode(Uint8List bytes) {
  if (bytes.length >= 2) {
    final data = ByteData.sublistView(bytes);
    final bom = data.getUint16(0);
    if (bom == 0xfeff || bom == 0xfffe) {
      final order = bom == 0xfffe ? Endian.little : Endian.big;
      return String.fromCharCodes([
        for (int i = 2; i + 1 < bytes.length; i += 2) data.getUint16(i, order),
      ]);
    }
  }
  return utf8.decode(bytes);
}

SongLyrics? _readLocal(String? audioPath, String? text, bool fromPhone) {
  if (audioPath != null && !fromPhone) {
    for (final ext in ['.lrc', '.LRC']) {
      try {
        final file = File(path.setExtension(audioPath, ext));
        if (file.existsSync() && file.lengthSync() <= _maxBytes) {
          text = _decode(file.readAsBytesSync());
          break;
        }
      } catch (_) {
        // Embedded lyrics can still be available.
      }
    }
  }
  final adjacent = text == null ? null : parseLyrics(text);
  if (adjacent != null) return (sheet: adjacent, source: LyricSource.sidecar);
  if (audioPath == null) return null;
  try {
    final raw = readMetadata(File(audioPath), getImage: false).lyrics;
    final sheet = raw == null
        ? null
        : parseLyrics(raw.replaceAll('\u0000', ''));
    if (sheet != null) return (sheet: sheet, source: LyricSource.embedded);
  } catch (_) {
    // An unreadable tag must not prevent users from supplying their own file.
  }
  return null;
}
