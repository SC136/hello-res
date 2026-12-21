import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'linux_waveform.dart';
import 'track.dart';

const waveformBarCount = 37;

/// Every bar covers the same fraction of the recording. We split intervals
/// across boundaries so a short transient never disappears between two bars.
List<double> waveformLevels(List<double> energy) {
  if (energy.isEmpty) throw const FormatException('No decoded audio');
  final averages = List<double>.filled(waveformBarCount, 0);
  final length = energy.length;
  var peak = 0.0;
  for (var i = 0; i < waveformBarCount; i++) {
    // Integer weights avoid rounding off the final interval.
    final start = i * length;
    final end = start + length;
    var total = 0.0;
    for (var j = start ~/ waveformBarCount; j * waveformBarCount < end; j++) {
      final left = math.max(start, j * waveformBarCount);
      final right = math.min(end, (j + 1) * waveformBarCount);
      final sample = energy[j];
      if (sample.isFinite && sample > 0) total += sample * (right - left);
    }
    averages[i] = total / length;
    peak = math.max(peak, averages[i]);
  }
  if (peak < 1e-12) return List.filled(waveformBarCount, 0.0);
  // Reference the strongest interval in this recording. Blend RMS with
  // energy for contrast on mastered music while retaining quieter passages.
  return [
    for (final power in averages)
      0.35 * math.sqrt(power / peak) + 0.65 * (power / peak),
  ];
}

class Waveform extends ValueNotifier<List<double>?> {
  Waveform({Future<Directory> Function()? cacheDirectory})
    : _cacheDirectory =
          cacheDirectory ??
          (Platform.isLinux
              ? getApplicationCacheDirectory
              : getTemporaryDirectory),
      super(null);

  static const _bridge = MethodChannel('dev.swar.hello_res/waveform');
  final _linux = Platform.isLinux ? LinuxWaveform() : null;
  final Future<Directory> Function() _cacheDirectory;
  static int _serial = 0;
  int? _active;
  Track? _track;
  bool _closed = false;

  void select(Track track) {
    if (_closed || identical(track, _track)) return;
    _track = track;
    _cancel();
    value = null;
    final id = _active = ++_serial;
    unawaited(_analyze(track, id));
  }

  void _cancel() {
    final id = _active;
    _active = null;
    if (_linux != null) {
      _linux.cancel();
    } else if (id != null) {
      unawaited(
        _bridge
            .invokeMethod<void>('cancel', {'request': id})
            .catchError((Object _) {}),
      );
    }
  }

  Future<File?> _cache(Track track, String path) async {
    try {
      // Imported Android tracks have immutable content IDs. Include the file
      // stamp too, since a desktop user may replace audio at the same path.
      final stamp = track.demo
          ? 'demo-1'
          : track.fromPhone
          ? track.modified
          : (await File(path).stat()).modified.microsecondsSinceEpoch;
      final key = sha256.convert(utf8.encode('v1|${track.id}|$stamp'));
      return File(
        p.join((await _cacheDirectory()).path, 'waveforms', '$key.json'),
      );
    } on Exception {
      return null;
    }
  }

  Future<void> _analyze(Track track, int id) async {
    try {
      final path = track.demo && (Platform.isWindows || Platform.isLinux)
          ? p.join(
              p.dirname(Platform.resolvedExecutable),
              'data',
              'flutter_assets',
              p.normalize(track.source),
            )
          : track.source;
      final cache = await _cache(track, path);
      if (_active != id) return;
      if (cache != null && await cache.exists()) {
        try {
          final data = jsonDecode(await cache.readAsString());
          if (data is List &&
              data.length == waveformBarCount &&
              data.every((v) => v is num && v.isFinite && v >= 0 && v <= 1)) {
            if (_active == id) {
              value = [for (final v in data) (v as num).toDouble()];
            }
            return;
          }
        } on Exception {
          // An interrupted cache write is safe to replace.
        }
      }
      if (_active != id) return;
      final energy = _linux != null
          ? await _linux.analyze(path)
          : await _bridge.invokeMethod<Float64List>('analyze', {
              'path': path,
              'asset': track.demo,
              'request': id,
            });
      if (_active != id || energy == null || energy.isEmpty) return;
      final levels = energy.length > 90000
          ? await compute(waveformLevels, energy)
          : waveformLevels(energy);
      if (_active != id) return;
      value = levels;
      if (cache != null) {
        await cache.parent.create(recursive: true);
        await cache.writeAsString(jsonEncode(levels));
      }
    } on Exception catch (error) {
      // Seeking and playback remain available if the decoder rejects a file.
      debugPrint('Waveform unavailable: $error');
    } finally {
      if (_active == id) _active = null;
    }
  }

  @override
  void dispose() {
    _closed = true;
    _cancel();
    super.dispose();
  }
}
