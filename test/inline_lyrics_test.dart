import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/music.dart';
import 'package:hello_res/lyric_sheet.dart';
import 'package:hello_res/lyric_store.dart';
import 'package:hello_res/now_playing.dart';
import 'package:hello_res/studio_design.dart';

class SampleLyrics extends LyricStore {
  @override
  Future<SongLyrics?> load(Track track) async => (
    sheet: parseLyrics(
      '[00:00]Streetlights\n[00:10]On the river\n[00:20]Through the rain\n[00:30]All the way home\n[00:40]Under the bridge',
    )!,
    source: LyricSource.imported,
  );
}

void main() {
  for (final style in ArtStyle.values) {
    for (final size in [
      const Size(320, 640),
      const Size(412, 870),
      const Size(900, 630),
    ]) {
      testWidgets('Inline lyrics retain controls on ${style.name} at $size', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final music = Music()..duration = const Duration(minutes: 2);
        music.studio.style = style;
        addTearDown(music.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: NowPlaying(music: music, lyricStore: SampleLyrics()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final play = find.byTooltip('Play');
        final element = tester.element(play);
        final center = tester.getCenter(play);
        void verify() {
          expect(tester.element(play), same(element));
          expect(tester.getCenter(play).dy, closeTo(center.dy, .1));
          expect(find.byType(Scaffold), findsOneWidget);
          expect(find.text('Dusk'), findsOneWidget);
        }

        final lyrics = find.text('Lyrics');
        await tester.tap(lyrics);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        verify();
        await tester.tap(lyrics);
        await tester.pumpAndSettle();
        verify();
        await tester.tap(lyrics);
        await tester.pumpAndSettle();
        verify();
        expect(find.text('Streetlights'), findsOneWidget);
        await tester.tap(find.text('On the river'));
        await tester.pumpAndSettle();
        expect(music.position, const Duration(seconds: 10));
        await tester.tap(find.byTooltip('Back to player'));
        await tester.pumpAndSettle();
        verify();
        expect(find.text('Streetlights'), findsNothing);
      });
    }
  }
}
