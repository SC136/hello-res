import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/dock.dart';
import 'package:hello_res/dock_navigation.dart';
import 'package:hello_res/haptics.dart';
import 'package:hello_res/music.dart';
import 'package:hello_res/now_playing.dart';
import 'package:hello_res/player_layer.dart';
import 'package:hello_res/widgets.dart';

class _Player extends Music {
  @override
  Future<void> switchTrack(int at) async {
    index = at;
    progress.value = Duration.zero;
    notifyListeners();
  }
}

void main() {
  final dock = find.byType(Dock);
  Finder inDock(Finder target) => find.descendant(of: dock, matching: target);
  final title = inDock(find.text('Dusk')).hitTestable();
  final collapse = find.byTooltip('Collapse player').hitTestable();

  Future<Music> mount(WidgetTester tester, {double width = 412}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, width < 355 ? 640 : 870);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final music = _Player()
      ..photos = false
      ..duration = const Duration(minutes: 3)
      ..seek(const Duration(seconds: 37));
    addTearDown(music.dispose);
    var tab = 2;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => PlayerLayer(
              key: music.navigation.rootKey,
              music: music,
              tab: tab,
              select: (value) => update(() => tab = value),
              child: Builder(
                builder: (context) => Column(
                  children: [
                    Text('Root tab $tab'),
                    TextButton(
                      onPressed: () => music.showArtist(context, 'Hello Res'),
                      child: const Text('Artist'),
                    ),
                    TextButton(
                      onPressed: () => music.showStats(context),
                      child: const Text('Stats'),
                    ),
                    TextButton(
                      onPressed: () => music.settings(context),
                      child: const Text('Settings'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return music;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  void expectSharedDock(WidgetTester tester, Rect bounds) {
    expect(dock, findsOneWidget);
    expect(inDock(find.byType(DockNavigation)), findsOneWidget);
    expect(inDock(find.byType(SeekGesture)), findsOneWidget);
    expect(inDock(find.byTooltip('Next track')), findsOneWidget);
    expect(inDock(find.byTooltip('Play')), findsOneWidget);
    expect(title, findsOneWidget);
    expect(tester.getRect(dock), bounds);
  }

  testWidgets('Artist uses the same dock, seeking, likes and track swipe', (
    tester,
  ) async {
    final music = await mount(tester);
    final bounds = tester.getRect(dock);
    await tap(tester, find.text('Artist'));
    expect(find.text('Discography'), findsOneWidget);
    expectSharedDock(tester, bounds);
    await tap(tester, inDock(find.byTooltip('Like')));
    expect(music.liked, isTrue);
    expect(inDock(find.byTooltip('Unlike')), findsOneWidget);
    await tap(tester, inDock(find.byType(SeekGesture)));
    expect(music.position.inSeconds, closeTo(90, 1));
    await tester.drag(title, const Offset(-178, 0));
    await tester.pumpAndSettle();
    expect(music.current, demos[1]);
    expect(inDock(find.text('Slow Tide')), findsOneWidget);
    expect(music.playing, isFalse);
    await back(tester);
    expect(find.text('Root tab 2'), findsOneWidget);
  });

  testWidgets(
    'Artist morph preserves scroll position and Back closes the player first',
    (tester) async {
      final music = await mount(tester, width: 320);
      final bounds = tester.getRect(dock);
      await tap(tester, find.text('Artist'));
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      expectSharedDock(tester, bounds);
      expect(inDock(find.byTooltip('Like')), findsNothing);
      final lastRow = find.byType(TrackRow).last;
      final lastY = tester.getBottomLeft(lastRow).dy;
      expect(lastY, lessThan(bounds.top));
      final drag = await tester.startGesture(tester.getCenter(title));
      await drag.moveBy(const Offset(0, -26));
      await drag.moveBy(const Offset(0, -210));
      await tester.pump();
      final player = tester.widget<NowPlaying>(find.byType(NowPlaying));
      expect(player.dock, isNotNull);
      expect(player.expansion, inExclusiveRange(0, 1));
      await drag.up();
      await tester.pumpAndSettle();
      expect(collapse, findsOneWidget);
      await back(tester);
      expectSharedDock(tester, bounds);
      expect(tester.getBottomLeft(lastRow).dy, lastY);
      expect(music.position.inSeconds, 37);
      await back(tester);
      expect(find.text('Root tab 2'), findsOneWidget);
    },
  );

  testWidgets(
    'Stats and Queue share the player, tab selection exits nested players',
    (tester) async {
      await mount(tester);
      final bounds = tester.getRect(dock);
      await tap(tester, find.text('Stats'));
      expect(find.text('Listening stats'), findsWidgets);
      expectSharedDock(tester, bounds);
      await back(tester);
      await tap(tester, title);
      await tap(tester, find.byTooltip('Queue'));
      expect(find.text('Play queue'), findsOneWidget);
      expectSharedDock(tester, bounds);
      await tap(tester, title);
      await tap(tester, collapse);
      await tap(tester, inDock(find.text('Search')));
      expect(find.text('Root tab 1'), findsOneWidget);
      expect(collapse, findsNothing);
      expectSharedDock(tester, bounds);
    },
  );

  testWidgets(
    'Artist Back restores Now Playing, same-tab tap returns to Library',
    (tester) async {
      await mount(tester);
      await tap(tester, title);
      final artist = find
          .descendant(
            of: find.byType(NowPlaying),
            matching: find.text('Hello Res'),
          )
          .hitTestable();
      await tap(tester, artist);
      expect(title, findsOneWidget);
      await back(tester);
      expect(collapse, findsOneWidget);
      await tap(tester, artist);
      await tap(tester, inDock(find.text('Library')));
      expect(find.text('Root tab 2'), findsOneWidget);
      expect(title, findsOneWidget);
      expect(collapse, findsNothing);
    },
  );

  testWidgets('Dragging the pill on Artist switches tabs only on release', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(bottom: 28);
    addTearDown(tester.view.resetPadding);
    await mount(tester);
    final bounds = tester.getRect(dock);
    await tap(tester, find.text('Artist'));
    expectSharedDock(tester, bounds);
    final start = tester.getCenter(inDock(find.text('Library')));
    final end = tester.getCenter(inDock(find.text('Home')));
    final finger = await tester.startGesture(start);
    await finger.moveBy(const Offset(-24, 0));
    await finger.moveTo(end);
    await tester.pump();
    expect(find.text('Discography'), findsOneWidget);
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.text('Root tab 0'), findsOneWidget);
    expectSharedDock(tester, bounds);
  });

  testWidgets('Queue opened through Settings can return directly to Home', (
    tester,
  ) async {
    await mount(tester);
    await tap(tester, find.text('Settings'));
    await tap(tester, find.text('Play queue'));
    expect(inDock(find.text('Home')), findsOneWidget);
    await tap(tester, inDock(find.text('Home')));
    expect(find.text('Root tab 0'), findsOneWidget);
    expect(title, findsOneWidget);
  });
}
