import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/lyric_sheet.dart';

void main() {
  test('sorts repeated timestamps and keeps translated lines together', () {
    final lyrics = parseLyrics(
      '\ufeff[ar:Artist]\r\n[ti:Title]\r\n'
      '[01:03.125][00:01.2] <00:01.20>One <00:01.82>two\n'
      '[00:01.200]One two\n[00:01.20]Un deux\n'
      '[00:20]Next\n[00:25:07]Final\n[00:32.00]',
    )!;
    expect(lyrics.synced, isTrue);
    expect(lyrics.lines.map((line) => line.text), [
      'One two\nUn deux',
      'Next',
      'Final',
      'One two',
    ]);
    expect(lyrics.lines.map((line) => line.time!.inMilliseconds), [
      1200,
      20000,
      25070,
      63125,
    ]);
    expect(lyrics.activeIndex(Duration.zero), -1);
    expect(lyrics.activeIndex(const Duration(milliseconds: 1200)), 0);
    expect(lyrics.activeIndex(const Duration(seconds: 25)), 1);
    expect(lyrics.activeIndex(const Duration(minutes: 3)), 3);
    expect(lyrics.activeIndex(const Duration(milliseconds: 1199)), -1);
  });

  test('global timestamp offsets work in either direction', () {
    final early = parseLyrics(
      '[00:00.05]First\n[00:01.55]Second\n[OFFSET: +150]',
    )!;
    expect(early.lines.first.time, Duration.zero);
    expect(early.lines.last.time, const Duration(milliseconds: 1400));
    final late = parseLyrics('[offset:-125]\n[00:10]Late')!;
    expect(late.lines.single.time, const Duration(milliseconds: 10125));
  });

  test('plain text preserves stanzas and has no seek targets', () {
    final lyrics = parseLyrics('\ufeff[Verse 1]\rHello\r\n\r\n\n 世界 \n')!;
    expect(lyrics.synced, isFalse);
    expect(lyrics.lines.map((line) => line.text), [
      '[Verse 1]',
      'Hello',
      '',
      '世界',
    ]);
    expect(lyrics.lines.every((line) => line.time == null), isTrue);
    expect(lyrics.activeIndex(const Duration(seconds: 42)), -1);
  });

  test('rejects empty, malformed, binary and oversized input', () {
    for (final raw in [
      '',
      '\n[al:Album]\n[00:01]',
      '[01:97.10]Oops',
      'bad\u0000text',
      'a' * (512 * 1024 + 1),
      '[00:01]' * 4097 + 'Hello',
      '[00:01]' * 1000 + 'Hello' * 110,
    ]) {
      expect(parseLyrics(raw), isNull);
    }
  });
}
