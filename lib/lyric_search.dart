import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'lyric_sheet.dart';

class LyricMatch {
  const LyricMatch({
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.text,
    required this.synced,
  });

  final String title, artist, album, text;
  final Duration duration;
  final bool synced;
}

/// Only called on a user-initiated search. Duration is used locally for ranking.
Future<List<LyricMatch>> searchLyrics(
  String query,
  Duration targetDuration,
) async {
  final term = query.trim();
  if (term.isEmpty) return const [];
  final client = HttpClient()
    ..userAgent = 'HelloRes/0.2 (local music player)'
    ..connectionTimeout = const Duration(seconds: 6);
  try {
    final bytes = await _request(
      client,
      term,
    ).timeout(const Duration(seconds: 12));
    return await Isolate.run(() => decodeLyricMatches(bytes, targetDuration));
  } finally {
    client.close(force: true);
  }
}

Future<Uint8List> _request(HttpClient client, String term) async {
  final uri = Uri.https('lrclib.net', '/api/search', {'q': term});
  final request = await client.getUrl(uri);
  request.followRedirects = false;
  request.headers.set(HttpHeaders.acceptHeader, 'application/json');
  final response = await request.close();
  if (response.statusCode != HttpStatus.ok) {
    throw HttpException('LRCLIB returned HTTP ${response.statusCode}');
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response) {
    if (bytes.length + chunk.length > 2 * 1024 * 1024) {
      throw const FormatException('Lyrics response too large');
    }
    bytes.add(chunk);
  }
  return bytes.takeBytes();
}

List<LyricMatch> decodeLyricMatches(List<int> bytes, Duration targetDuration) {
  final rows = jsonDecode(utf8.decode(bytes));
  if (rows is! List) throw const FormatException('Invalid lyrics response');
  final matches = <LyricMatch>[];
  String field(Object? value) => value is String ? value.trim() : '';
  for (final row in rows) {
    if (row is! Map || row['instrumental'] == true) continue;
    final title = field(row['trackName']);
    final artist = field(row['artistName']);
    final seconds = row['duration'];
    if (title.isEmpty || artist.isEmpty) continue;
    final duration = seconds is num && seconds > 0 && seconds <= 86400
        ? Duration(milliseconds: (seconds * 1000).round())
        : Duration.zero;
    for (final key in ['syncedLyrics', 'plainLyrics']) {
      final text = field(row[key]);
      if (text.isEmpty) continue;
      final sheet = parseLyrics(text);
      if (sheet == null || (key == 'syncedLyrics' && !sheet.synced)) continue;
      matches.add(
        LyricMatch(
          title: title,
          artist: artist,
          album: field(row['albumName']),
          duration: duration,
          text: text,
          synced: sheet.synced,
        ),
      );
      break;
    }
  }

  // A different edit of a song can have entirely different timing.
  int difference(LyricMatch item) {
    if (targetDuration == Duration.zero) return 0;
    if (item.duration == Duration.zero) return 86400000;
    return (item.duration - targetDuration).inMilliseconds.abs();
  }

  int rank(LyricMatch item) =>
      (difference(item) <= 3000 ? 0 : 2) + (item.synced ? 0 : 1);
  matches.sort((a, b) {
    final byRank = rank(a).compareTo(rank(b));
    return byRank != 0 ? byRank : difference(a).compareTo(difference(b));
  });
  return matches;
}
