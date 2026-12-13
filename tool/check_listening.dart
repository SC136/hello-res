import 'dart:io';
import 'package:hello_res/listening.dart';

Future<void> main() async {
  final log = ListeningLog();
  final day = DateTime(2026, 12, 31);
  final next = DateTime(2027, 1, 1, 0, 0, 3);
  log.record('a', next, 5000);
  log.record('b', next, 1000);
  assert(log.dayTotal(day) == 2000);
  assert(log.dayTotal(next) == 4000);
  assert(log.totals([next])['a'] == 3000);
  final saved = <String, String>{};
  log.flush((key, value) => saved[key] = value);
  assert(saved.length == 2);
  log.flush((_, _) => throw StateError('duplicate write'));
  final restored = ListeningLog();
  saved.forEach(restored.restore);
  restored.restore('listen.day.bad', '{');
  assert(restored.totals()['a'] == 5000);
  restored.change('c');
  await Future<void>.delayed(const Duration(milliseconds: 30));
  restored.change(null);
  final before = restored.totals()['c']!;
  assert(before > 0);
  await Future<void>.delayed(const Duration(milliseconds: 30));
  restored.checkpoint();
  assert(restored.totals()['c'] == before);
  stdout.writeln(
    'Passed midnight split, daily totals, storage roundtrip, pause and idle checks.',
  );
}
