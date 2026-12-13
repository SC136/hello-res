import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/music.dart';
import 'package:hello_res/now_playing.dart';

class _SwipeMusic extends Music {
  final switches = <int>[];

  @override
  Future<void> switchTrack(int at) async {
    switches.add(at);
    changeFromPlayer(at);
  }

  void changeFromPlayer(int at) {
    index = at;
    progress.value = Duration.zero;
    notifyListeners();
  }
}

void main() {
  const elapsed = Duration(seconds: 37);

  Future<_SwipeMusic> mount(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 870);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final music = _SwipeMusic()
      ..duration = const Duration(minutes: 3)
      ..seek(elapsed);
    addTearDown(music.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(body: NowPlaying(music: music)),
      ),
    );
    await tester.pumpAndSettle();
    return music;
  }

  // Slow, timestamped moves test the distance threshold independently of flings.
  Future<TestGesture> drag(WidgetTester tester, double dx) async {
    final finger = await tester.startGesture(Offset(dx < 0 ? 344 : 68, 200));
    final slop = 24 * dx.sign;
    await finger.moveBy(
      Offset(slop, 0),
      timeStamp: const Duration(milliseconds: 110),
    );
    await tester.pump(const Duration(milliseconds: 110));
    await finger.moveBy(
      Offset(dx - slop, 0),
      timeStamp: const Duration(milliseconds: 340),
    );
    await tester.pump(const Duration(milliseconds: 230));
    return finger;
  }

  testWidgets(
    'Preview follows the drag and commits one adjacent song on release',
    (tester) async {
      final music = await mount(tester);
      final left = await drag(tester, -240);
      expect(find.text(demos[0].title), findsWidgets);
      expect(find.text(demos[1].title), findsWidgets);
      expect(music.switches, isEmpty);
      expect(music.position, elapsed);
      await left.up(timeStamp: const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(music.switches, [1]);
      expect(music.current, demos[1]);
      expect(music.playing, isFalse);

      // A right swipe selects the previous song even past the button's restart threshold.
      music.seek(elapsed);
      final right = await drag(tester, 240);
      expect(find.text(demos.first.title), findsWidgets);
      expect(music.switches, [1]);
      await right.up(timeStamp: const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(music.switches, [1, 0]);
      expect(music.current, demos.first);
    },
  );

  testWidgets(
    'Short, reversed and cancelled swipes preserve the current position',
    (tester) async {
      final music = await mount(tester);
      final short = await drag(tester, -40);
      await short.up(timeStamp: const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      final reversed = await drag(tester, -240);
      await reversed.moveBy(
        const Offset(236, 0),
        timeStamp: const Duration(milliseconds: 760),
      );
      await tester.pump(const Duration(milliseconds: 420));
      await reversed.up(timeStamp: const Duration(milliseconds: 940));
      await tester.pumpAndSettle();

      final cancelled = await drag(tester, -240);
      await cancelled.cancel();
      await tester.pumpAndSettle();
      expect(music.switches, isEmpty);
      expect(music.current, demos.first);
      expect(music.position, elapsed);
      expect(find.text(demos.first.title), findsWidgets);
      expect(find.text(demos[1].title), findsNothing);
    },
  );

  testWidgets('An external track change invalidates a pending preview', (
    tester,
  ) async {
    final music = await mount(tester);
    final finger = await drag(tester, -240);
    music.changeFromPlayer(2);
    await tester.pump();
    await finger.up(timeStamp: const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(music.switches, isEmpty);
    expect(music.current, demos[2]);
    expect(find.text(demos[2].title), findsWidgets);
    expect(find.text(demos[1].title), findsNothing);
  });
}
