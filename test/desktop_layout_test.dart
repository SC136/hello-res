import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/desktop.dart';
import 'package:hello_res/dock.dart';
import 'package:hello_res/home.dart';
import 'package:hello_res/music.dart';
import 'package:hello_res/player_layer.dart';

void main() {
  Future<Music> mount(
    WidgetTester tester, {
    double scale = 1,
    bool reduced = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 820);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final music = Music()..duration = const Duration(minutes: 3);
    addTearDown(music.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduced,
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: music,
            builder: (_, _) => PlayerLayer(
              key: music.navigation.rootKey,
              music: music,
              tab: 0,
              select: (_) {},
              child: HomeTab(music: music, library: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return music;
  }

  Future<void> press(WidgetTester tester, String tooltip) async {
    await tester.tap(find.byTooltip(tooltip).hitTestable());
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Spotlight likes target the displayed song without changing playback',
    (tester) async {
      final music = await mount(tester, reduced: true);
      await press(tester, 'Next spotlight');
      await press(tester, 'Like Slow Tide');
      expect(music.favorites.single.id, demos[1].id);
      expect(music.current.id, demos.first.id);
      await press(tester, 'Previous spotlight');
      expect(find.byTooltip('Like Dusk'), findsOneWidget);
      await tester.tap(find.text('Liked songs').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Play all'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    },
  );

  testWidgets('Queue toggle returns to the same song and home screen', (
    tester,
  ) async {
    final music = await mount(tester);
    await press(tester, 'Play queue');
    expect(
      find.byTooltip('Remove from queue'),
      findsNWidgets(music.queue.length - 1),
    );
    await press(tester, 'Close queue');
    expect(find.text('For you'), findsOneWidget);
    expect(music.current.id, demos.first.id);
  });

  testWidgets(
    'Desktop player restores volume and preserves position through resizing',
    (tester) async {
      final music = await mount(tester);
      music.setVolume(.42);
      await tester.pump();
      await press(tester, 'Mute');
      expect(music.volume, 0);
      await press(tester, 'Unmute');
      expect(music.volume, .42);
      await tester.tap(find.byType(Slider).first);
      await tester.pumpAndSettle();
      expect(music.position.inSeconds, closeTo(90, 1));
      await press(tester, 'Expand player');
      tester.view.physicalSize = const Size(850, 620);
      await tester.pumpAndSettle();
      await press(tester, 'Collapse player');
      expect(music.position.inSeconds, closeTo(90, 1));
      for (final size in const [
        Size(760, 440),
        Size(1024, 640),
        Size(1366, 768),
        Size(1600, 900),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(find.byType(DesktopRail), findsOneWidget);
        expect(find.byTooltip('Expand player').hitTestable(), findsOneWidget);
        expect(find.text('Play now').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      tester.view.physicalSize = const Size(460, 810);
      await tester.pumpAndSettle();
      expect(find.byType(DesktopPlayer), findsNothing);
      expect(find.byType(Dock), findsOneWidget);
      expect(music.position.inSeconds, closeTo(90, 1));
    },
  );

  testWidgets(
    'Large text and long song titles fit the compact desktop layout',
    (tester) async {
      final music = await mount(tester, scale: 1.5);
      const long = Track(
        id: 'long',
        title: 'A very long song title (live at the Royal Albert Hall)',
        artist: 'The very long artist and orchestra name',
        album: '',
        source: '',
        artwork: null,
        color: Colors.green,
      );
      music.tracks = music.queue = [long, ...demos];
      tester.view.physicalSize = const Size(760, 480);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await press(tester, 'Expand player');
      expect(find.byTooltip('Collapse player').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
