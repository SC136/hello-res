part of 'now_playing.dart';

const _phone = MethodChannel('dev.swar.hello_res/phone');

Future<Map<String, String>> _readDetails(Track track) async {
  if (defaultTargetPlatform != TargetPlatform.android) return {};
  try {
    final data = await _phone.invokeMapMethod<String, dynamic>('audioDetails', {
      'source': track.source,
      'asset': track.demo,
    });
    if (data == null) return {};
    final bytes = data['bytes'] as int? ?? 0;
    final ms = data['ms'] as int? ?? 0;
    final bps = data['bps'] as int? ?? 0;
    final hz = data['hz'] as int? ?? 0;
    final channels = data['channels'] as int? ?? 0;
    final bits = data['bits'] as int? ?? 0;
    final codec = switch (data['mime']) {
      'audio/mp4a-latm' => 'AAC',
      'audio/mpeg' => 'MP3',
      'audio/raw' => 'PCM',
      'audio/alac' => 'ALAC',
      'audio/opus' => 'Opus',
      'audio/vorbis' => 'Vorbis',
      'audio/flac' => 'FLAC',
      _ => null,
    };
    return {
      'Codec': ?codec,
      if (bps > 0)
        'Bitrate': '${(bps / 1000).round()} kbps'
      else if (bytes > 0 && ms > 0)
        'Bitrate': '≈${(bytes * 8 / ms).round()} kbps',
      if (hz > 0)
        'Sample rate': '${hz % 1000 == 0 ? hz ~/ 1000 : hz / 1000} kHz',
      // Android can report the decoder's PCM precision for lossy files.
      if (bits > 0 && const {'PCM', 'FLAC', 'ALAC'}.contains(codec))
        'Bit depth': '$bits-bit',
      if (channels > 0)
        'Channels': switch (channels) {
          1 => 'Mono',
          2 => 'Stereo',
          _ => '$channels',
        },
      if (bytes > 0) 'File size': '${(bytes / 1000000).toStringAsFixed(2)} MB',
    };
  } on Exception {
    return {};
  }
}
