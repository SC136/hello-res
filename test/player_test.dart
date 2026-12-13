import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/music.dart';
import 'package:hello_res/home.dart';
import 'package:hello_res/browse.dart';
import 'package:hello_res/dock.dart';
import 'package:hello_res/now_playing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('Track library metadata round trips', () {
    for (final t in demos) {
      final clone = Track.fromJson(t.toJson());
      expect(clone.toJson(), t.toJson());
      expect(clone.matches(t.title.toUpperCase()), isTrue);
    }
  });
  test('likes stay unique and can be removed', () {
    final m = Music();
    expect(m.liked, isFalse);
    m.toggleLike();
    expect(m.favorites.single.id, 'dusk');
    m.toggleLike();
    expect(m.favorites, isEmpty);
    m.dispose();
  });
  for (final size in [
    const Size(320, 640),
    const Size(412, 870),
    const Size(1150, 740),
  ]) {
    testWidgets('Browse, dock and player at $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final m = Music();
      Future<void> render(Widget w) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(body: w),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await render(
        Stack(
          children: [
            HomeTab(music: m, library: () {}),
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Dock(music: m, tab: 0, select: (_) {}, open: () {}),
            ),
          ],
        ),
      );
      if (size.width >= 355) {
        await tester.tap(find.byTooltip('Like'));
      } else {
        m.toggleLike();
      }
      expect(m.liked, true);
      await render(SearchTab(music: m));
      await tester.enterText(find.byType(TextField), 'slow');
      await tester.pumpAndSettle();
      expect(find.text('Slow Tide'), findsWidgets);
      await render(LibraryTab(music: m));
      await tester.tap(find.text('Playlists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Liked songs'));
      await tester.pumpAndSettle();
      expect(find.text('Dusk'), findsOneWidget);
      Navigator.pop(tester.element(find.text('Dusk')));
      await tester.pumpAndSettle();
      await render(NowPlaying(music: m));
      expect(find.text('Dusk'), findsWidgets);
      await render(const SizedBox());
      m.dispose();
    });
  }
}
