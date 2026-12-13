import 'dart:convert';
import 'dart:math' as math;

class LyricLine {
  const LyricLine(this.text, [this.time, this.words = const []]);
  final List<(Duration, String)> words;
  final String text;
  final Duration? time;
}

class LyricSheet {
  LyricSheet._(Iterable<LyricLine> rows) : lines = List.unmodifiable(rows);
  final List<LyricLine> lines;
  bool get synced => lines.first.time != null;

  /// The most recent cue, including an exact hit after a seek.
  int activeIndex(Duration position) {
    if (!synced) return -1;
    var low = 0;
    var high = lines.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (lines[mid].time! <= position) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low - 1;
  }
}

const _maxChars = 512 * 1024;
const _maxRows = 4096;
final _stamp = RegExp(r'\[(\d{1,4}):([0-5]?\d)(?:[.:](\d{1,3}))?\]\s*');
final _wordStamp = RegExp(r'<\d{1,4}:[0-5]?\d(?:[.:]\d{1,3})?>');
final _offset = RegExp(
  r'^\[offset:\s*([+-]?\d{1,8})\s*\]$',
  caseSensitive: false,
);
final _metadata = RegExp(
  r'^\[(?:ar|al|ti|au|by|length|re|ve|offset|la|id|tool|kana):',
  caseSensitive: false,
);
final _brokenStamp = RegExp(r'^\[\d+:');
final _binary = RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]');

/// Parse line-timed LRC (including repeated choruses) or untimed lyrics.
/// Limit expanded text too: one long line may carry thousands of timestamps.
LyricSheet? parseLyrics(String raw) {
  if (raw.length > _maxChars || _binary.hasMatch(raw)) return null;
  final timed = <int, Set<String>>{};
  final enhanced = <int, List<(int, String)>>{};
  final plain = <LyricLine>[];
  var offset = 0;
  var expanded = 0;
  var cues = 0;
  var stanza = false;
  for (final row in LineSplitter.split(raw)) {
    final line = row.trim();
    if (line.isEmpty) {
      stanza = plain.isNotEmpty;
      continue;
    }
    if (_metadata.hasMatch(line)) {
      final shift = _offset.firstMatch(line);
      if (shift != null) offset = int.parse(shift[1]!);
      continue;
    }

    final times = <int>[];
    var start = 0;
    while (true) {
      final match = _stamp.matchAsPrefix(line, start);
      if (match == null) break;
      if (++cues > _maxRows) return null;
      final seconds = int.parse(match[1]!) * 60 + int.parse(match[2]!);
      final ms = int.parse((match[3] ?? '').padRight(3, '0'));
      times.add(seconds * 1000 + ms);
      start = match.end;
    }
    final text = line.substring(start).replaceAll(_wordStamp, '').trim();
    if (text.isEmpty || _brokenStamp.hasMatch(text)) continue;
    if (times.isEmpty) {
      if (stanza) plain.add(const LyricLine(''));
      stanza = false;
      plain.add(LyricLine(text));
      if (plain.length > _maxRows) return null;
      continue;
    }
    final body = line.substring(start);
    final markers = _wordStamp.allMatches(body).toList();
    if (markers.isNotEmpty && markers.first.start == 0 && times.length == 1) {
      final words = <(int, String)>[];
      for (var j = 0; j < markers.length; j++) {
        final marker = markers[j];
        final part = body.substring(
          marker.end,
          j + 1 == markers.length ? body.length : markers[j + 1].start,
        );
        if (part.isEmpty) continue;
        final stamp = _stamp.firstMatch(
          '[${body.substring(marker.start + 1, marker.end - 1)}]',
        )!;
        final millis =
            (int.parse(stamp[1]!) * 60 + int.parse(stamp[2]!)) * 1000 +
            int.parse((stamp[3] ?? '').padRight(3, '0'));
        words.add((millis, part));
      }
      enhanced[times.first] = words;
    }
    expanded += text.length * times.length;
    if (expanded > _maxChars) return null;
    for (final time in times) {
      (timed[time] ??= {}).add(text);
    }
  }
  if (timed.isEmpty) return plain.isEmpty ? null : LyricSheet._(plain);

  // A positive LRC offset advances the lyrics. Apply it to the entire song,
  // even if the tag follows the cues. Keep translations together in file order.
  final ordered = timed.keys.toList()..sort();
  final rows = <int, Set<String>>{};
  final cuesByLine = <int, List<(Duration, String)>>{};
  for (final time in ordered) {
    final adjusted = math.max(0, time - offset);
    (rows[adjusted] ??= {}).addAll(timed[time]!);
    if (enhanced[time] case final words?) {
      cuesByLine[adjusted] = [
        for (final w in words)
          (Duration(milliseconds: math.max(0, w.$1 - offset)), w.$2),
      ];
    }
  }
  return LyricSheet._(
    rows.entries.map(
      (row) => LyricLine(
        row.value.join('\n'),
        Duration(milliseconds: row.key),
        row.value.length == 1 ? cuesByLine[row.key] ?? const [] : const [],
      ),
    ),
  );
}
