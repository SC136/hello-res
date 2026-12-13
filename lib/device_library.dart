import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'library_io.dart';
import 'track.dart';

/// MediaStore owns the authoritative song list. Only manual imports go into
/// library.json, so a revoked grant cannot resurrect stale library entries.
class DeviceLibrary {
  static const _channel = MethodChannel('dev.swar.hello_res/phone');
  final Map<String, DeviceArt> _art = {};
  Timer? _repaint;
  bool _firstCover = true;
  bool _closed = false;
  late final VoidCallback _onArtwork;

  void listen({
    required VoidCallback onChange,
    required VoidCallback onArtwork,
  }) {
    _onArtwork = onArtwork;
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed' && !_closed) onChange();
    });
  }

  Future<String> status({bool ask = false}) async =>
      await _channel.invokeMethod<String>(ask ? 'request' : 'status') ??
      'denied';

  Future<List<Track>> scan(List<Track> manual) async {
    final rows = await _channel.invokeListMethod<dynamic>('scan', {
      'imported': {for (final track in manual) track.id: track.source},
    });
    if (rows == null) {
      throw const FormatException('No response from MediaStore');
    }
    final seen = <String>{};
    final result = <Track>[];
    for (final row in rows) {
      final key = row['artKey'] as String;
      final source = row['source'] as String;
      seen.add(key);
      final art = _art.putIfAbsent(
        key,
        () => DeviceArt(
          sessionCover(['phone', key, source]),
          (art) => _loadArt(art, source, key),
        ),
      );
      result.add(
        Track(
          id: row['id'],
          title: row['title'],
          artist: row['artist'],
          album: row['album'],
          genre: row['genre'] ?? '',
          source: source,
          modified: row['modified'] ?? 0,
          format: row['format'] ?? '',
          deviceArt: art,
          artwork: null,
          color: const Color(0xffffac7f),
        ),
      );
    }
    _art.removeWhere((key, _) => !seen.contains(key));
    return result;
  }

  Future<void> _loadArt(DeviceArt art, String source, String key) async {
    if (_closed) return;
    try {
      final path = await _channel.invokeMethod<String>('artwork', {
        'source': source,
        'key': key,
      });
      if (path == null || _closed) return;
      art.file = path;
      if (_firstCover) {
        _firstCover = false;
        _onArtwork();
      }
      final color = await coverColor(path);
      if (color == null || _closed) return;
      art.color = color;
      _repaint ??= Timer(const Duration(milliseconds: 85), () {
        _repaint = null;
        if (!_closed) _onArtwork();
      });
    } on Exception {
      // An embedded cover is optional. Keep the fallback artwork.
    }
  }

  void dispose() {
    _closed = true;
    _repaint?.cancel();
    if (Platform.isAndroid) _channel.setMethodCallHandler(null);
  }
}
