import 'dart:convert';

/// Local calendar days, with elapsed listening milliseconds per track.
class ListeningLog {
  static const prefix = 'listen.day.';
  final _days = <String, Map<String, int>>{};
  final _dirty = <String>{};
  final _clock = Stopwatch()..start();
  int _start = 0;
  String? _active;

  static String date(DateTime d) => d.toIso8601String().substring(0, 10);

  void restore(String key, String raw) {
    if (!key.startsWith(prefix)) return;
    try {
      final values = jsonDecode(raw);
      if (values is Map<String, dynamic>) {
        _days[key.substring(prefix.length)] = {
          for (final e in values.entries)
            if (e.value is int && e.value > 0) e.key: e.value as int,
        };
      }
    } on FormatException {
      // One damaged day should not hide the rest of the library.
    }
  }

  void change(String? id) {
    final now = _clock.elapsedMilliseconds;
    final previous = _active;
    if (previous != null && now > _start) {
      record(previous, DateTime.now(), now - _start);
    }
    _active = id;
    _start = now;
  }

  void checkpoint() => change(_active);

  void record(String id, DateTime end, int elapsed) {
    var cursor = end.subtract(Duration(milliseconds: elapsed));
    while (cursor.isBefore(end)) {
      final key = date(cursor);
      final next = DateTime(cursor.year, cursor.month, cursor.day + 1);
      final stop = next.isBefore(end) ? next : end;
      final day = _days.putIfAbsent(key, () => {});
      day[id] = (day[id] ?? 0) + stop.difference(cursor).inMilliseconds;
      _dirty.add(key);
      cursor = stop;
    }
  }

  void flush(void Function(String, String) save) {
    for (final key in _dirty) {
      save('$prefix$key', jsonEncode(_days[key]));
    }
    _dirty.clear();
  }

  Map<String, int> totals([Iterable<DateTime>? dates]) {
    final result = <String, int>{};
    for (final key in dates?.map(date) ?? _days.keys) {
      _days[key]?.forEach((id, ms) => result[id] = (result[id] ?? 0) + ms);
    }
    return result;
  }

  List<String> get dates => _days.keys.toList()..sort((a, b) => b.compareTo(a));
  int dayTotal(DateTime day) =>
      _days[date(day)]?.values.fold<int>(0, (sum, v) => sum + v) ?? 0;
}
