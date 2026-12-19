import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/updates.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.swar.hello_res/updates');
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => '0.7.0');
  });

  test(
    'automatic checks respect the daily limit and opt-out across launches',
    () async {
      var requests = 0;
      AppUpdates launch() => AppUpdates(
        fetch: () async {
          requests++;
          return {'tag_name': 'v0.7.0', 'draft': false, 'prerelease': false};
        },
      );
      final app = launch();
      await Future.wait([app.check(), app.check()]);
      await launch().check();
      expect(requests, 1);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('updates.last', 0);
      await launch().check();
      expect(requests, 2);
      await app.setAutomatic(false);
      await prefs.setInt('updates.last', 0);
      final next = launch();
      await next.check();
      expect(requests, 2);
      await next.check(manual: true);
      expect(requests, 3);
      expect(next.automatic, isFalse);
    },
  );

  test('a failed check leaves manual retry available', () async {
    final app = AppUpdates(
      fetch: () async => throw const SocketException('offline'),
    );
    await app.check();
    expect(app.busy, isFalse);
    expect(app.status, contains('Couldn’t'));
    expect(
      (await SharedPreferences.getInstance()).getInt('updates.last'),
      isNull,
    );
  });
}
