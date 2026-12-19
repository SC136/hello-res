import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/updates.dart';

void main() {
  test(
    'rejects corrupt and oversized APKs and reuses only verified bytes',
    () async {
      final dir = await Directory.systemTemp.createTemp('hello-update');
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() async {
        await server.close(force: true);
        await dir.delete(recursive: true);
      });
      var requests = 0;
      var bytes = [3, 2, 1];
      server.listen((request) async {
        requests++;
        request.response.add(bytes);
        await request.response.close();
      });
      final apk = File('${dir.path}/update.apk');
      final release = AppRelease(
        '1.0.0',
        Uri.parse('http://127.0.0.1:${server.port}/apk'),
        3,
        sha256.convert([1, 2, 3]).toString(),
      );
      Future<void> download() => downloadRelease(release, apk, (_) {});
      await expectLater(download(), throwsFormatException);
      expect(await apk.exists(), isFalse);
      bytes = [1, 2, 3, 4];
      await expectLater(download(), throwsFormatException);
      expect(await apk.exists(), isFalse);
      bytes = [1, 2, 3];
      await download();
      await download();
      expect(requests, 3);
      expect(await apk.readAsBytes(), bytes);
    },
  );
}
