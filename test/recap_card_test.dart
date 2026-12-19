import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/recap_data.dart';
import 'package:hello_res/listening.dart';
import 'package:hello_res/track.dart';
import 'package:hello_res/recap_card.dart';

void main() {
  testWidgets('Hidden track and artist details leave no identifying pixels', (
    tester,
  ) async {
    await tester.runAsync(() async {
      Future<Uint8List> anonymized(Track track) {
        final day = DateTime(2026, 12, 18);
        final log = ListeningLog()
          ..record(track.id, day.add(const Duration(hours: 12)), 10000);
        return RecapCard(
          RecapData.fromLog(log, [track], day, day),
          albumColor: false,
          showArtist: false,
          showTracks: false,
        ).render();
      }

      final a = await anonymized(demos.first);
      final b = await anonymized(
        const Track(
          id: 'another',
          title: 'Different',
          artist: 'Someone else',
          album: 'Private',
          source: 'other',
          artwork: null,
          color: Color(0xff003333),
        ),
      );
      expect(a, orderedEquals(b));
    });
  });
  testWidgets('All layouts export a PNG at the selected size', (tester) async {
    await tester.runAsync(() async {
      for (final e in {
        'Bricolage': 'bricolage',
        'Instrument Serif': 'instrument-italic',
        'DM Sans': 'dm-sans',
      }.entries) {
        final font = FontLoader(e.key)
          ..addFont(rootBundle.load('assets/fonts/${e.value}.ttf'));
        await font.load();
      }
      final log = ListeningLog();
      for (final (i, n) in [69, 122, 104, 84, 191, 142, 112].indexed) {
        log.record(demos[i % 3].id, DateTime(2026, 12, 12 + i, 18), n * 60000);
      }
      final data = RecapData.fromLog(
        log,
        demos,
        DateTime(2026, 12, 12),
        DateTime(2026, 12, 18),
      );
      for (final style in RecapStyle.values) {
        for (final size in RecapSize.values) {
          final card = RecapCard(data, style: style, size: size);
          final bytes = await card.render();
          final header = ByteData.sublistView(bytes);
          expect(header.getUint32(0), 0x89504e47);
          expect(header.getUint32(16), 1080);
          expect(header.getUint32(20), [1350, 1920, 1080][size.index]);
        }
      }
    });
  });
}
