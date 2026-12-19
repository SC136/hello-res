import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/music.dart';
import 'package:hello_res/studio_design.dart';
import 'package:hello_res/now_playing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const sizes = [Size(320, 640), Size(412, 870)];

  Future<Music> mount(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final m = Music();
    addTearDown(m.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(body: NowPlaying(music: m)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    return m;
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    final target = finder.hitTestable();
    expect(target, findsOneWidget);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Custom color and independent fonts survive a preset round trip',
    (tester) async {
      final m = await mount(tester, sizes.last);
      await tapVisible(tester, find.bySemanticsLabel('Open Studio'));
      await tapVisible(tester, find.text('Type'));
      await tapVisible(tester, find.text('Color'));
      await tapVisible(tester, find.textContaining('#'));
      await tester.enterText(find.byType(TextFormField), '284ACC');
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Apply'));
      await tapVisible(tester, find.text('Fonts'));
      await tapVisible(tester, find.text('Bold').first);
      await tester.ensureVisible(find.text('Signature').last);
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Signature').last);
      await tapVisible(tester, find.text('Presets'));
      await tapVisible(tester, find.text('Save current look'));
      await tester.enterText(find.byType(TextField), 'Blue');
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Add'));
      await tapVisible(tester, find.text('Original player'));
      await tapVisible(tester, find.text('Blue'));
      await tapVisible(tester, find.text('Save'));
      final prefs = await SharedPreferences.getInstance();
      final library = StudioLibrary.decode(prefs.getString('studio.v1'));
      expect(library.active.style, ArtStyle.type);
      expect(library.active.color, const Color(0xff284acc));
      expect(library.active.title, StudioFont.bold);
      expect(library.active.artist, StudioFont.signature);
      expect(library.presets['Blue']!.toJson(), library.active.toJson());
      expect(m.current.id, 'dusk');
    },
  );
  testWidgets(
    'Only the Cookie mask rotates during playback and respects reduced motion',
    (tester) async {
      final m = Music();
      addTearDown(m.dispose);
      m.studio.style = ArtStyle.cookie;
      Future<void> render({bool reduced = false}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: Scaffold(body: NowPlaying(music: m)),
            ),
          ),
        );
      }

      await render();
      final mask = find
          .ancestor(of: find.byType(Image), matching: find.byType(ClipPath))
          .first;
      final image = find
          .descendant(of: mask, matching: find.byType(Image))
          .first;
      final origin = tester.getTopLeft(image);
      // Half a scallop passes the rightmost point each second.
      bool atPeak() {
        final path = tester
            .widget<ClipPath>(mask)
            .clipper!
            .getClip(const Size.square(100));
        return path.contains(const Offset(97, 50));
      }

      expect(atPeak(), isTrue);
      m.playing = true;
      await render();
      await tester.pump(const Duration(seconds: 1));
      expect(atPeak(), isFalse);
      expect(tester.getTopLeft(image), origin);
      m.playing = false;
      await render();
      await tester.pump(const Duration(seconds: 1));
      expect(atPeak(), isFalse);
      m.playing = true;
      await render(reduced: true);
      await tester.pump(const Duration(seconds: 1));
      expect(atPeak(), isFalse);
      await render();
      await tester.pump(const Duration(seconds: 1));
      expect(atPeak(), isTrue);
      expect(tester.getTopLeft(image), origin);
    },
  );
  for (final size in sizes) {
    testWidgets('Studio editor saves Cookie on $size', (tester) async {
      final m = await mount(tester, size);
      expect(m.studio.style.name, 'immersive');

      await tapVisible(tester, find.bySemanticsLabel('Open Studio'));
      expect(find.text('Cookie').hitTestable(), findsOneWidget);
      expect(find.text('Type').hitTestable(), findsOneWidget);

      await tapVisible(tester, find.text('Cookie'));
      await tapVisible(tester, find.text('Save'));
      expect(tester.takeException(), isNull);
      expect(m.studio.style.name, 'cookie');
    });

    testWidgets('Studio editor saves Type on $size', (tester) async {
      final m = await mount(tester, size);
      expect(m.studio.style.name, 'immersive');

      await tapVisible(tester, find.bySemanticsLabel('Open Studio'));
      expect(find.text('Cookie').hitTestable(), findsOneWidget);
      expect(find.text('Type').hitTestable(), findsOneWidget);

      await tapVisible(tester, find.text('Type'));
      await tapVisible(tester, find.text('Save'));
      expect(tester.takeException(), isNull);
      expect(m.studio.style.name, 'type');
    });

    testWidgets('Studio editor system Back discards changes on $size', (
      tester,
    ) async {
      final m = await mount(tester, size);
      expect(m.studio.style.name, 'immersive');

      await tapVisible(tester, find.bySemanticsLabel('Open Studio'));
      await tapVisible(tester, find.text('Cookie'));
      await systemBack(tester);
      expect(tester.takeException(), isNull);
      expect(m.studio.style.name, 'immersive');

      // The editor still works after discarding an edit.
      await tapVisible(tester, find.bySemanticsLabel('Open Studio'));
      await tapVisible(tester, find.text('Type'));
      await tapVisible(tester, find.text('Save'));
      expect(m.studio.style.name, 'type');

      // Back discards a later edit of a saved value as well.
      await tapVisible(tester, find.bySemanticsLabel('Open Studio'));
      await tapVisible(tester, find.text('Cookie'));
      await systemBack(tester);
      expect(m.studio.style.name, 'type');
    });
  }
}
