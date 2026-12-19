import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/listening.dart';
import 'package:hello_res/recap_data.dart';
import 'package:hello_res/track.dart';

ListeningLog _log(Map<String, Map<String, int>> days) {
  final log = ListeningLog();
  for (final day in days.entries) {
    log.restore('${ListeningLog.prefix}${day.key}', jsonEncode(day.value));
  }
  return log;
}

Track _track(String id, String artist) => Track(
  id: id,
  title: 'Title $id',
  artist: artist,
  album: 'Album $id',
  source: 'assets/audio/$id.mp3',
  artwork: null,
  color: const Color(0xff123456),
);

void main() {
  test('empty log produces an empty recap for every day', () {
    final result = RecapData.fromLog(
      _log({}),
      [_track('a', 'Artist A'), _track('b', 'Artist B')],
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 3),
    );

    expect(result.totalMs, 0);
    expect(result.daily, [0, 0, 0]);
    expect(result.ranked, isEmpty);
    expect(result.topArtist, isNull);
    expect(result.totals, isEmpty);
  });

  test('range covers inclusive local calendar days only', () {
    final log = _log({
      '2025-12-31': {'a': 5000},
      '2026-01-01': {'a': 1000},
      '2026-01-02': {'b': 2000},
      '2026-01-03': {'a': 3000, 'b': 1000},
      '2026-01-04': {'a': 9000},
    });

    // Times of day do not shrink or extend the selected local days.
    final result = RecapData.fromLog(
      log,
      [_track('a', 'Artist A'), _track('b', 'Artist B')],
      DateTime(2026, 1, 1, 18, 30),
      DateTime(2026, 1, 3, 6, 15),
    );

    expect(result.daily, [1000, 2000, 4000]);
    expect(result.totalMs, 7000);
    expect(result.totals, {'a': 4000, 'b': 3000});
    expect(result.ranked.map((t) => t.id).toList(), ['a', 'b']);
    expect(result.topArtist, 'Artist A');
  });

  test('single-day range has one daily bucket', () {
    final log = _log({
      '2026-01-01': {'a': 1200},
      '2026-01-02': {'a': 500},
    });

    final result = RecapData.fromLog(
      log,
      [_track('a', 'Artist A')],
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 1),
    );

    expect(result.daily, [1200]);
    expect(result.totalMs, 1200);
    expect(result.totals, {'a': 1200});
    expect(result.ranked.map((t) => t.id).toList(), ['a']);
    expect(result.topArtist, 'Artist A');
  });

  test('leap February includes February 29 across a month boundary', () {
    final log = _log({
      '2024-02-26': {'a': 9000},
      '2024-02-27': {'a': 100},
      '2024-02-28': {'a': 200},
      '2024-02-29': {'a': 400, 'b': 100},
      '2024-03-01': {'b': 300},
      '2024-03-02': {'a': 600},
      '2024-03-03': {'a': 8000},
    });

    final result = RecapData.fromLog(
      log,
      [_track('a', 'Artist A'), _track('b', 'Artist B')],
      DateTime(2024, 2, 27),
      DateTime(2024, 3, 2),
    );

    expect(result.daily, [100, 200, 500, 300, 600]);
    expect(result.daily.length, 5);
    expect(result.totalMs, 1700);
    expect(result.totals, {'a': 1300, 'b': 400});
    expect(result.ranked.map((t) => t.id).toList(), ['a', 'b']);
    expect(result.topArtist, 'Artist A');
  });

  test('non-leap February ends on the 28th', () {
    final log = _log({
      '2025-02-01': {'a': 100},
      '2025-02-28': {'a': 2800},
      '2025-03-01': {'a': 9000},
    });

    final result = RecapData.fromLog(
      log,
      [_track('a', 'Artist A')],
      DateTime(2025, 2, 1),
      DateTime(2025, 2, 28),
    );

    expect(result.daily.length, 28);
    expect(result.daily.first, 100);
    expect(result.daily.last, 2800);
    expect(result.totalMs, 2900);
    expect(result.daily.fold<int>(0, (sum, ms) => sum + ms), result.totalMs);
  });

  test('ranking orders tracks by elapsed time, not play count', () {
    final log = _log({
      '2026-04-01': {'short': 1000, 'long': 5000},
      '2026-04-02': {'short': 1000, 'mid': 3000},
    });
    final tracks = [
      _track('short', 'Artist S'),
      _track('idle', 'Artist I'),
      _track('mid', 'Artist M'),
      _track('long', 'Artist L'),
    ];

    final result = RecapData.fromLog(
      log,
      tracks,
      DateTime(2026, 4, 1),
      DateTime(2026, 4, 2),
    );

    expect(result.ranked.map((t) => t.id).toList(), ['long', 'mid', 'short']);
    expect(result.totals, {'short': 2000, 'long': 5000, 'mid': 3000});
    expect(result.totals.containsKey('idle'), isFalse);
    expect(result.totalMs, 10000);
    expect(result.daily, [6000, 4000]);
    expect(result.topArtist, 'Artist L');
  });

  test('artist totals combine names differing only by case', () {
    final log = _log({
      '2026-05-01': {'sun': 1000, 'moon': 3000},
      '2026-05-02': {'star': 2000, 'rock': 4000},
    });
    final tracks = [
      _track('sun', 'Nova'),
      _track('moon', 'NOVA'),
      _track('star', 'nova'),
      _track('rock', 'Other'),
    ];

    final result = RecapData.fromLog(
      log,
      tracks,
      DateTime(2026, 5, 1),
      DateTime(2026, 5, 2),
    );

    // Individually every Nova track loses to Other; grouped, Nova wins 6000 to 4000.
    expect(result.topArtist, isNotNull);
    expect(result.topArtist!.toLowerCase(), 'nova');
    expect(result.ranked.map((t) => t.id).toList(), [
      'rock',
      'moon',
      'star',
      'sun',
    ]);
  });

  test('missing track adds to total time but is not ranked', () {
    final log = _log({
      '2026-06-01': {'known': 2000, 'ghost': 5000},
    });

    final result = RecapData.fromLog(
      log,
      [_track('known', 'Known Artist')],
      DateTime(2026, 6, 1),
      DateTime(2026, 6, 1),
    );

    expect(result.totalMs, 7000);
    expect(result.daily, [7000]);
    expect(result.ranked.map((t) => t.id).toList(), ['known']);
    expect(result.topArtist, 'Known Artist');
    expect(result.totals['known'], 2000);
  });
}
