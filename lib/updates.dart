import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const previewBuild = !bool.fromEnvironment('HELLO_RES_PUBLIC');
const _channel = MethodChannel('dev.swar.hello_res/updates');
final updates = AppUpdates();

class AppRelease {
  const AppRelease(this.version, this.url, this.size, this.digest);
  final String version;
  final Uri url;
  final int size;
  final String digest;

  Future<bool> matches(File file) async =>
      await file.exists() &&
      await file.length() == size &&
      (await sha256.bind(file.openRead()).first).toString() == digest;
}

AppRelease? selectRelease(
  Map<String, dynamic> json,
  String installed, {
  required bool preview,
}) {
  if (json['draft'] != false || json['prerelease'] != false) return null;
  final tag = json['tag_name'] as String;
  if (!RegExp(r'^v\d+\.\d+\.\d+$').hasMatch(tag)) return null;
  final version = tag.substring(1);
  final next = version.split('.').map(int.parse).toList();
  final current = installed.split('.').map(int.parse).toList();
  for (var i = 0; i < 3; i++) {
    if (next[i] > current[i]) break;
    if (next[i] < current[i] || i == 2) return null;
  }
  final name = 'Hello-Res-$version-${preview ? "Preview" : "Android"}.apk';
  final url = 'https://github.com/SC136/hello-res/releases/download/$tag/$name';
  for (final asset in json['assets'] as List) {
    if (asset['name'] != name) continue;
    final size = asset['size'];
    final digest = asset['digest'];
    if (asset['browser_download_url'] != url ||
        size is! int ||
        size <= 0 ||
        size > 512 * 1024 * 1024 ||
        digest is! String ||
        !RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest)) {
      throw const FormatException('Invalid release asset');
    }
    return AppRelease(version, Uri.parse(url), size, digest.substring(7));
  }
  return null;
}

Future<HttpClientResponse> _get(HttpClient client, Uri url) async {
  final request = await client.getUrl(url);
  final response = await request.close().timeout(const Duration(seconds: 20));
  if (response.statusCode != 200) throw HttpException('Request failed');
  return response;
}

Future<Map<String, dynamic>> latestRelease() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final response = await _get(
      client,
      Uri.https('api.github.com', '/repos/SC136/hello-res/releases/latest'),
    );
    return jsonDecode(
      await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 10)),
    );
  } finally {
    client.close(force: true);
  }
}

Future<void> downloadRelease(
  AppRelease release,
  File file,
  ValueChanged<double> progress,
) async {
  if (await release.matches(file)) return;
  await file.parent.create(recursive: true);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final response = await _get(client, release.url);
    var received = 0;
    final sink = await file.open(mode: FileMode.write);
    try {
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        received += chunk.length;
        if (received > release.size) throw const FormatException();
        await sink.writeFrom(chunk);
        progress(received / release.size);
      }
    } finally {
      await sink.close();
    }
    if (!await release.matches(file)) throw const FormatException();
  } catch (_) {
    if (await file.exists()) await file.delete();
    rethrow;
  } finally {
    client.close(force: true);
  }
}

class AppUpdates extends ChangeNotifier {
  AppUpdates({this.fetch = latestRelease});
  final Future<Map<String, dynamic>> Function() fetch;
  String? installed;
  bool automatic = true;
  bool busy = false;
  String? status;
  double? progress;
  AppRelease? available;
  bool ready = false;

  Future<void> setAutomatic(bool value) async {
    automatic = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(
      'updates.auto',
      value,
    );
  }

  Future<AppRelease?> check({bool manual = false}) async {
    if (busy) return null;
    busy = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ready) {
        automatic = prefs.getBool('updates.auto') ?? true;
        installed = await _channel.invokeMethod<String>('version');
        ready = true;
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      final age = now - (prefs.getInt('updates.last') ?? 0);
      if (!manual &&
          (!automatic || (age >= 0 && age < Duration.millisecondsPerDay))) {
        return null;
      }
      status = 'Checking GitHub…';
      notifyListeners();
      final release = selectRelease(
        await fetch(),
        installed!,
        preview: previewBuild,
      );
      available = release;
      status = release == null
          ? 'No newer ${previewBuild ? "preview" : "Android"} release available'
          : '${(release.size / 1048576).toStringAsFixed(1)} MB · Confirm installation in Android';
      await prefs.setInt('updates.last', now);
      return manual || automatic ? release : null;
    } catch (_) {
      status = 'Couldn’t check for updates. Try again later.';
      return null;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> install() async {
    final release = available;
    if (busy || release == null) return;
    busy = true;
    status = 'Downloading…';
    notifyListeners();
    try {
      final file = File(
        '${(await getTemporaryDirectory()).path}/updates/update.apk',
      );
      await downloadRelease(release, file, (value) {
        if (progress != null && value - progress! < .01) return;
        progress = value;
        status = 'Downloading · ${(value * 100).round()}%';
        notifyListeners();
      });
      progress = null;
      status = 'Checking package…';
      notifyListeners();
      final opened = await _channel.invokeMethod<bool>(
        'install',
        release.version,
      );
      status = opened == true
          ? 'Tap again to reopen the installer.'
          : 'Allow installs from Hello Res, then return and tap again.';
    } on FormatException {
      status = 'Download failed verification. Tap to retry.';
    } on PlatformException catch (e) {
      status = e.code == 'invalid'
          ? 'Incompatible package or signature. Update blocked.'
          : 'Couldn’t open the installer. Tap to retry.';
    } catch (_) {
      status = 'Download failed. Check your connection and storage.';
    } finally {
      busy = false;
      progress = null;
      notifyListeners();
    }
  }
}

class UpdateSettings extends StatelessWidget {
  const UpdateSettings({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) {
      final release = updates.available;
      return Column(
        children: [
          SwitchListTile.adaptive(
            title: const Text('Automatic update checks'),
            subtitle: const Text(
              'Check GitHub once a day when you open Hello Res.',
            ),
            value: updates.automatic,
            onChanged: updates.ready ? updates.setAutomatic : null,
          ),
          ListTile(
            title: const Text('Check for updates'),
            subtitle: Text(
              'Hello Res ${updates.installed ?? ""}${previewBuild ? " · Preview" : ""}',
            ),
            trailing: const Icon(Icons.refresh),
            onTap: updates.busy ? null : () => updates.check(manual: true),
          ),
          if (release != null || updates.status != null)
            ListTile(
              title: Text(
                release == null
                    ? updates.status!
                    : 'Update to ${release.version}',
              ),
              subtitle: release == null ? null : Text(updates.status!),
              trailing: updates.busy
                  ? SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(
                        value: updates.progress,
                        strokeWidth: 2,
                      ),
                    )
                  : release == null
                  ? null
                  : const Icon(Icons.system_update),
              onTap: updates.busy || release == null ? null : updates.install,
            ),
        ],
      );
    },
  );
}
