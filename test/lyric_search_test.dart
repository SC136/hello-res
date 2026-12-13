import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/lyric_search.dart';

void main() {
  const target = Duration(minutes: 3);
  const base = {
    'trackName': 'First light',
    'artistName': 'Example',
    'duration': 180,
    'plainLyrics': 'Morning light',
  };
  List<LyricMatch> decode(Object rows) =>
      decodeLyricMatches(utf8.encode(jsonEncode(rows)), target);

  test(
    'Prefer synced matches with similar duration, keeping raw timestamps',
    () {
      const timed = '[00:04.50]Morning light';
      final matches = decode([
        {...base, 'syncedLyrics': timed, 'duration': 216},
        base,
        {...base, 'syncedLyrics': timed, 'duration': 181.5},
      ]);
      expect(matches.map((m) => m.duration.inMilliseconds), [
        181500,
        180000,
        216000,
      ]);
      expect(matches.first.text, timed);
      expect(matches.first.synced, isTrue);
      expect(matches[1].synced, isFalse);
    },
  );

  test('Skip instrumentals, malformed rows and missing lyrics', () {
    final matches = decode([
      null,
      {...base, 'instrumental': true},
      {...base, 'plainLyrics': '  '},
      {...base, 'artistName': false},
      {...base, 'syncedLyrics': '[00:00.00]'},
    ]);
    expect(matches.single.text, 'Morning light');
    expect(() => decode({'error': 'unavailable'}), throwsFormatException);
  });
}
