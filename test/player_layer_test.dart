import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/dock.dart';
import 'package:hello_res/music.dart';
import 'package:hello_res/player_layer.dart';

void main() {
  final mini = find
      .descendant(of: find.byType(Dock), matching: find.text(demos.first.title))
      .hitTestable();
  final collapse = find.byTooltip('Collapse player').hitTestable();

  Future<Music> mount(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 870);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final music = Music()
      ..duration = const Duration(minutes: 3)
      ..seek(const Duration(seconds: 37))
      ..toggleLike();
    addTearDown(music.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: PlayerLayer(
            music: music,
            tab: 0,
            select: (_) => fail('Changing player size should keep the tab'),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return music;
  }

  void expectExpanded(bool expanded) {
    expect(collapse, expanded ? findsOneWidget : findsNothing);
    expect(mini, expanded ? findsNothing : findsOneWidget);
  }

  testWidgets('Android Back closes inline lyrics before the player', (
    tester,
  ) async {
    final music = await mount(tester);
    await tester.tap(mini);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lyrics').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byTooltip('Back to player'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expectExpanded(true);
    expect(music.position, const Duration(seconds: 37));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expectExpanded(false);
  });

  testWidgets('Chevron and Android back both return to the mini player', (
    tester,
  ) async {
    await mount(tester);
    expectExpanded(false);
    await tester.tap(mini);
    await tester.pumpAndSettle();
    expectExpanded(true);
    await tester.tap(collapse);
    await tester.pumpAndSettle();
    expectExpanded(false);
    await tester.tap(mini);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expectExpanded(false);
  });

  testWidgets('Dragging either way preserves the song and playback state', (
    tester,
  ) async {
    final music = await mount(tester);
    const cover = Offset(206, 180);
    // Move slowly enough to exercise the distance threshold without a fling.
    Future<void> pull(Offset start, List<double> steps) async {
      final finger = await tester.startGesture(start);
      const interval = Duration(milliseconds: 120);
      var elapsed = Duration.zero;
      for (final dy in steps) {
        elapsed += interval;
        await finger.moveBy(Offset(0, dy), timeStamp: elapsed);
        await tester.pump(interval);
      }
      await finger.up(timeStamp: elapsed + interval);
      await tester.pumpAndSettle();
    }

    await pull(tester.getCenter(mini), [-30, -220, -240]);
    expectExpanded(true);
    await pull(cover, [30, 24]);
    expectExpanded(true);
    await pull(cover, [30, 400, -390]);
    expectExpanded(true);
    await pull(cover, [30, 220, 240]);
    expectExpanded(false);
    expect(music.current.id, demos.first.id);
    expect(music.position, const Duration(seconds: 37));
    expect(music.playing, isFalse);
    expect(music.liked, isTrue);
  });

  testWidgets('Reduced motion switches players without waiting for a tween', (
    tester,
  ) async {
    final dispatcher = tester.platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    await mount(tester);
    for (final expanded in [true, false]) {
      await tester.tap(expanded ? mini : collapse);
      await tester.pump();
      await tester.pump();
      expectExpanded(expanded);
    }
  });
}
