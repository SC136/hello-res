import 'listening.dart';
import 'track.dart';

class RecapData {
  final DateTime start, end;
  final List<int> daily;
  final List<Track> ranked;
  final String? topArtist;
  final Map<String, int> totals;
  final Track? album;
  int get totalMs => totals.values.fold(0, (a, b) => a + b);
  RecapData._(
    this.start,
    this.end,
    this.daily,
    this.ranked,
    this.topArtist,
    this.totals,
    this.album,
  );

  factory RecapData.fromLog(
    ListeningLog log,
    Iterable<Track> tracks,
    DateTime start,
    DateTime end,
  ) {
    final days = <DateTime>[];
    for (
      var d = DateTime(start.year, start.month, start.day);
      !d.isAfter(end);
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      days.add(d);
    }
    if (days.isEmpty) throw ArgumentError('Invalid date range');
    final totals = log.totals(days);
    final ranked = tracks.where((t) => totals.containsKey(t.id)).toList()
      ..sort((a, b) => totals[b.id]!.compareTo(totals[a.id]!));
    Track? best(String Function(Track) key) {
      final sums = <String, int>{};
      Track? first;
      for (final track in ranked) {
        final id = key(track);
        sums[id] = (sums[id] ?? 0) + totals[track.id]!;
        if (first == null || sums[id]! > sums[key(first)]!) first = track;
      }
      return first == null
          ? null
          : ranked.firstWhere((t) => key(t) == key(first!));
    }

    return RecapData._(
      days.first,
      days.last,
      days.map(log.dayTotal).toList(),
      ranked,
      best((t) => t.artist.toLowerCase())?.artist,
      totals,
      best((t) => '${t.artist.toLowerCase()}\u0000${t.album.toLowerCase()}'),
    );
  }
}
