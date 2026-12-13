import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/dock.dart';
import 'package:hello_res/music.dart';

void main() {
  Finder tab(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.selected != null,
    ),
  );

  late ValueChanged<int> selectExternally;

  Future<List<int>> mount(WidgetTester tester) async {
    final music = Music();
    addTearDown(music.dispose);
    final selections = <int>[];
    var current = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 390,
            child: StatefulBuilder(
              builder: (context, setState) {
                selectExternally = (index) => setState(() => current = index);
                return Dock(
                  music: music,
                  tab: current,
                  select: (index) {
                    selections.add(index);
                    selectExternally(index);
                  },
                  open: () => fail('Navigation must leave the player closed'),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return selections;
  }

  testWidgets('Dragging across tabs commits only the release target', (
    tester,
  ) async {
    final selections = await mount(tester);
    final finger = await tester.startGesture(tester.getCenter(tab('Home')));
    await finger.moveBy(const Offset(24, 0));
    for (final label in ['Search', 'Library']) {
      await finger.moveTo(tester.getCenter(tab(label)));
      await tester.pump();
      expect(selections, isEmpty);
    }
    await finger.up();
    await tester.pumpAndSettle();
    expect(selections, [2]);
    expect(
      tester.widget<Semantics>(tab('Library')).properties.selected,
      isTrue,
    );
  });

  testWidgets('Cancel keeps the external selection and taps still work', (
    tester,
  ) async {
    final selections = await mount(tester);
    selectExternally(2);
    await tester.pumpAndSettle();
    final finger = await tester.startGesture(tester.getCenter(tab('Library')));
    await finger.moveBy(const Offset(-24, 0));
    await finger.moveTo(tester.getCenter(tab('Home')));
    await tester.pump();
    await finger.cancel();
    await tester.pumpAndSettle();
    expect(selections, isEmpty);
    expect(
      tester.widget<Semantics>(tab('Library')).properties.selected,
      isTrue,
    );

    await tester.tap(tab('Search'));
    await tester.pumpAndSettle();
    expect(selections, [1]);
    expect(tester.widget<Semantics>(tab('Search')).properties.selected, isTrue);
  });
}
