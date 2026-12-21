import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'track.dart';

const _extensions = [
  'mp3',
  'flac',
  'm4a',
  'aac',
  'wav',
  'ogg',
  'opus',
  'oga',
  'm4b',
  'webm',
];

class LibraryIO {
  Future<File> get _index async => File(
    p.join((await getApplicationSupportDirectory()).path, 'library.json'),
  );

  Future<List<Track>> load() async {
    final file = await _index;
    if (!await file.exists()) return [];
    return Isolate.run(() => _readIndex(file.path));
  }

  Future<void> save(List<Track> tracks) async {
    final index = await _index;
    final local = tracks.where((t) => !t.demo && !t.fromPhone).toList();
    await Isolate.run(() => _writeIndex(index.path, local));
  }

  /// Returns only newly imported tracks. The caller owns the library order.
  Future<List<Track>> importTracks(
    List<Track> existing, {
    bool folder = false,
  }) async {
    final picker = FilePicker.platform;
    final mobile = Platform.isAndroid;
    final files = <String>[];
    String? directory;
    if (folder && !mobile) {
      directory = await picker.getDirectoryPath(
        dialogTitle: 'Add music folder',
      );
      if (directory == null) return [];
    } else {
      final result = await picker.pickFiles(
        dialogTitle: 'Add music',
        type: mobile ? FileType.audio : FileType.custom,
        allowedExtensions: mobile ? null : _extensions,
        allowMultiple: true,
      );
      if (result == null) return [];
      files.addAll(result.paths.nonNulls);
      if (files.isEmpty) {
        throw const FileSystemException('Cannot read these files');
      }
    }
    try {
      return await _import(existing, files, directory);
    } finally {
      // Android's picker copies each selection into its own temporary cache.
      // The permanent copies live under application support, outside that cache.
      if (mobile) {
        try {
          await picker.clearTemporaryFiles();
        } on Exception {
          // Android can also evict cached selections later.
        }
      }
    }
  }

  /// Open a local file supplied by the desktop without showing a picker.
  Future<List<Track>> importFile(List<Track> existing, String path) =>
      _import(existing, [p.absolute(path)], null);

  Future<List<Track>> _import(
    List<Track> existing,
    List<String> files,
    String? directory,
  ) async {
    final root = (await getApplicationSupportDirectory()).path;
    final known = existing.map((t) => t.id).toSet();
    final songs = await Isolate.run(() => _scan(files, directory, root, known));
    final colors = <String, Color?>{
      for (final track in existing)
        if (!track.demo && track.artwork != null) track.artwork!: track.color,
    };
    final imported = <Track>[];
    for (final song in songs) {
      final cover = song.cover;
      if (cover != null && !colors.containsKey(cover)) {
        colors[cover] = await coverColor(cover);
      }
      final seed = colors[cover];
      imported.add(
        Track(
          id: song.id,
          title: song.title,
          artist: song.artist,
          album: song.album,
          genre: song.genre,
          source: song.path,
          artwork: seed == null ? null : cover,
          color: seed ?? const Color(0xFFFFAC7F),
        ),
      );
    }
    return imported;
  }
}

List<Track> _readIndex(String path) {
  final rows = jsonDecode(File(path).readAsStringSync()) as List;
  return [for (final row in rows) Track.fromJson(row as Map<String, dynamic>)];
}

void _writeIndex(String path, List<Track> tracks) {
  final temp = File('$path.${DateTime.now().microsecondsSinceEpoch}.tmp');
  temp.parent.createSync(recursive: true);
  temp.writeAsStringSync(jsonEncode(tracks), flush: true);
  temp.renameSync(path);
}

typedef _Song = ({
  String id,
  String path,
  String title,
  String artist,
  String album,
  String genre,
  String? cover,
});

bool _supported(String path) {
  final suffix = p.extension(path);
  return suffix.isNotEmpty &&
      _extensions.contains(suffix.substring(1).toLowerCase());
}

/// Run directory traversal, hashing, tag parsing and cover writes off the UI
/// isolate. Only paths and text cross isolates, even for large embedded artwork.
Future<List<_Song>> _scan(
  List<String> files,
  String? directory,
  String root,
  Set<String> known,
) async {
  var failed = false;
  var foundExisting = false;
  final covers = <String, String>{};
  if (directory != null) {
    // Keep readable albums even if a nested folder is inaccessible. Avoid
    // following symlinks outside the directory selected in the picker.
    final entries = Directory(directory)
        .list(recursive: true, followLinks: false)
        .handleError((Object _) {
          failed = true;
        }, test: (error) => error is FileSystemException);
    await for (final file in entries) {
      if (file is! File) continue;
      if (_supported(file.path)) {
        files.add(file.path);
      } else if (_coverName.hasMatch(p.basename(file.path))) {
        final folder = file.parent.path;
        final previous = covers[folder];
        if (previous == null ||
            file.path.toLowerCase().compareTo(previous.toLowerCase()) < 0) {
          covers[folder] = file.path;
        }
      }
    }
    files.sort();
  }
  final songs = <_Song>[];
  final artwork = Directory(p.join(root, 'covers'))
    ..createSync(recursive: true);
  final audio = Directory(p.join(root, 'audio'));
  if (Platform.isAndroid) audio.createSync(recursive: true);
  for (final path in files) {
    if (!_supported(path)) {
      failed = true;
      continue;
    }
    final file = File(path);
    try {
      if (file.lengthSync() == 0) {
        failed = true;
        continue;
      }
      // Picker cache paths change on every Android import. Desktop references
      // keep pointing to the original file and require no second audio copy.
      final digest = Platform.isAndroid
          ? await sha256.bind(file.openRead()).first
          : sha256.convert(utf8.encode(p.canonicalize(path)));
      final id = 'local-$digest';
      if (known.contains(id)) {
        foundExisting = true;
        continue;
      }
      var source = file;
      if (Platform.isAndroid) {
        final dest = p.join(
          audio.path,
          '$id${p.extension(path).toLowerCase()}',
        );
        source = file.copySync('$dest.partial').renameSync(dest);
      }
      final tags = _tags(source);
      final stem = p.basenameWithoutExtension(path);
      final split = stem.indexOf(' - ');
      final name = split > 0 ? stem.substring(split + 3).trim() : stem;
      final by = split > 0 ? stem.substring(0, split).trim() : 'Unknown artist';
      songs.add((
        id: id,
        path: source.path,
        title: _clean(tags?.title) ?? name,
        artist: _clean(tags?.artist) ?? _clean(tags?.albumArtist) ?? by,
        album:
            _clean(tags?.album) ??
            (directory == null
                ? 'Unknown album'
                : p.basename(file.parent.path)),
        genre: _clean(tags?.genres.firstOrNull) ?? '',
        cover: _cover(tags, artwork) ?? covers[file.parent.path],
      ));
      known.add(id);
    } on FileSystemException {
      failed = true;
    }
  }
  if (failed && songs.isEmpty && !foundExisting) {
    throw const FileSystemException(
      'No readable audio files could be imported',
    );
  }
  return songs;
}

String? _clean(String? value) {
  final text = value?.replaceAll('\u0000', '').trim();
  return text == null || text.isEmpty ? null : text;
}

AudioMetadata? _tags(File source) {
  try {
    return readMetadata(source, getImage: true);
  } catch (_) {
    // A damaged tag or unsupported container can still contain playable audio.
    return null;
  }
}

final _coverName = RegExp(
  r'^(cover|folder)\.(jpe?g|png|webp)$',
  caseSensitive: false,
);

String? _cover(AudioMetadata? tags, Directory artwork) {
  final pictures = tags?.pictures;
  try {
    if (pictures != null && pictures.isNotEmpty) {
      final image = pictures.firstWhere(
        (picture) => picture.pictureType == PictureType.coverFront,
        orElse: () => pictures.first,
      );
      final suffix = switch (image.mimetype.toLowerCase()) {
        'image/png' => 'png',
        'image/webp' => 'webp',
        _ => 'jpg',
      };
      final file = File(
        p.join(artwork.path, '${sha256.convert(image.bytes)}.$suffix'),
      );
      if (!file.existsSync()) file.writeAsBytesSync(image.bytes);
      return file.path;
    }
  } on FileSystemException {
    return null;
  }
  return null;
}

/// Flutter's codecs are available on the UI isolate. Decode just a thumbnail
/// and use saturation-weighted hue bins to suppress borders and text.
Future<Color?> coverColor(String file) async {
  ui.Codec? codec;
  ui.Image? thumbnail;
  try {
    codec = await ui.instantiateImageCodec(
      await File(file).readAsBytes(),
      targetWidth: 28,
      targetHeight: 28,
    );
    thumbnail = (await codec.getNextFrame()).image;
    final pixels = await thumbnail.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    return pixels == null ? null : _accent(pixels);
  } catch (_) {
    return null;
  } finally {
    thumbnail?.dispose();
    codec?.dispose();
  }
}

Color _accent(ByteData pixels) {
  final weights = List.filled(18, 0.0);
  final hues = List.filled(18, 0.0);
  for (var i = 0; i < pixels.lengthInBytes; i += 4) {
    if (pixels.getUint8(i + 3) < 160) continue;
    final rgb = Color.fromARGB(
      255,
      pixels.getUint8(i),
      pixels.getUint8(i + 1),
      pixels.getUint8(i + 2),
    );
    final hsl = HSLColor.fromColor(rgb);
    if (hsl.saturation < .12 || hsl.lightness < .1 || hsl.lightness > .92) {
      continue;
    }
    final bin = (hsl.hue ~/ 20) % 18;
    final weight = hsl.saturation * (1 - (hsl.lightness - .5).abs());
    hues[bin] += hsl.hue * weight;
    weights[bin] += weight;
  }
  var winner = 0;
  for (var i = 1; i < weights.length; i++) {
    if (weights[i] > weights[winner]) winner = i;
  }
  if (weights[winner] < 1) return const Color(0xFFD6D3DD);
  return HSLColor.fromAHSL(
    1,
    hues[winner] / weights[winner],
    .81,
    .74,
  ).toColor();
}
