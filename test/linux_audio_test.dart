import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/linux_audio.dart';

void main() {
  test('Play next follows the selected song in a shuffled queue', () {
    final order = LinuxShuffleOrder()..indices.addAll([3, 1, 0, 2]);
    order.insert(2, 1);
    expect(order.indices, [4, 1, 2, 0, 3]);
    order.removeRange(2, 3);
    expect(order.indices, [3, 1, 0, 2]);
  });

  test('Insertions at either end preserve the shuffled song identities', () {
    final order = LinuxShuffleOrder()..indices.addAll([2, 0, 1]);
    order.insert(3, 2);
    expect(order.indices, [2, 3, 4, 0, 1]);
    order.insert(0, 1);
    expect(order.indices, [0, 3, 4, 5, 1, 2]);
  });

  test('Initial shuffle keeps the restored queue slot first', () {
    final order = LinuxShuffleOrder()
      ..insert(0, 120)
      ..shuffle(initialIndex: 67);
    expect(order.indices.first, 67);
    expect(order.indices, unorderedEquals(List.generate(120, (i) => i)));
  });
}
