import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

class Portraits {
  static Future<Uint8List> _fetch(HttpClient client, Uri uri, int limit) async {
    final req = await client.getUrl(uri);
    req.followRedirects = false;
    final res = await req.close();
    if (res.statusCode != 200 || res.contentLength > limit) {
      throw const FormatException();
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in res) {
      if (bytes.length + chunk.length > limit) throw const FormatException();
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }

  static Future<File?> find(String name) async {
    final key = name.trim().toLowerCase();
    if (key.isEmpty ||
        key == 'unknown artist' ||
        key == 'hello res' ||
        key.length > 160) {
      return null;
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/artist-${sha256.convert(utf8.encode(key))}.jpg',
      );
      if (await file.exists() && await file.length() > 0) return file;
      final uri = Uri.https('api.deezer.com', '/search/artist', {
        'q': name,
        'limit': '6',
      });
      final json = jsonDecode(
        utf8.decode(
          await _fetch(client, uri, 256000).timeout(const Duration(seconds: 7)),
        ),
      );
      for (final row in json['data'] as List) {
        if (row['name']?.toString().trim().toLowerCase() != key) continue;
        final url = Uri.tryParse(row['picture_xl'] ?? row['picture_big'] ?? '');
        if (url == null ||
            url.scheme != 'https' ||
            !url.host.endsWith('.dzcdn.net') ||
            !url.path.contains('/images/artist/')) {
          continue;
        }
        final data = await _fetch(
          client,
          url,
          5000000,
        ).timeout(const Duration(seconds: 10));
        if (data.length < 4 || data[0] != 255 || data[1] != 216) continue;
        final tmp = File(
          '${file.path}.${DateTime.now().microsecondsSinceEpoch}',
        );
        await tmp.writeAsBytes(data);
        return tmp.rename(file.path);
      }
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
    return null;
  }
}
