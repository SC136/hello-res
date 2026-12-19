import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/updates.dart';

const _hex = '0123456789abcdef';
final _digest = 'sha256:${_hex * 4}';

String _assetName(String version, {required bool preview}) => preview
    ? 'Hello-Res-$version-Preview.apk'
    : 'Hello-Res-$version-Android.apk';

Map<String, dynamic> _asset(
  String version, {
  bool preview = false,
  String? name,
  int size = 24 * 1024 * 1024,
  String? digest,
  String? url,
}) {
  final assetName = name ?? _assetName(version, preview: preview);
  return {
    'name': assetName,
    'size': size,
    'digest': digest ?? _digest,
    'browser_download_url':
        url ??
        'https://github.com/SC136/hello-res/releases/download/v$version/$assetName',
  };
}

Map<String, dynamic> _release(
  String version, {
  List<Map<String, dynamic>>? assets,
  bool draft = false,
  bool prerelease = false,
}) => {
  'tag_name': 'v$version',
  'draft': draft,
  'prerelease': prerelease,
  'assets': assets ?? [_asset(version)],
};

void main() {
  group('selectRelease', () {
    test('ignores drafts and prereleases', () {
      expect(
        selectRelease(_release('1.0.0', draft: true), '0.9.0', preview: false),
        isNull,
      );
      expect(
        selectRelease(
          _release('1.0.0', prerelease: true),
          '0.9.0',
          preview: false,
        ),
        isNull,
      );
    });
    test('rejects substituted downloads and missing integrity data', () {
      for (final asset in [
        _asset('1.0.0', url: 'https://example.org/app.apk'),
        _asset('1.0.0', digest: ''),
        _asset('1.0.0', size: 0),
      ]) {
        expect(
          () => selectRelease(
            _release('1.0.0', assets: [asset]),
            '0.9.0',
            preview: false,
          ),
          throwsFormatException,
        );
      }
    });
    test('offers a newer stable release', () {
      final result = selectRelease(_release('0.7.1'), '0.7.0', preview: false);

      expect(result, isNotNull);
      expect(result!.version, '0.7.1');
    });

    test('offers a newer preview release', () {
      final result = selectRelease(
        _release('0.8.0', assets: [_asset('0.8.0', preview: true)]),
        '0.7.0',
        preview: true,
      );

      expect(result?.version, '0.8.0');
    });

    test('stays quiet for the installed version', () {
      expect(selectRelease(_release('0.7.0'), '0.7.0', preview: false), isNull);
    });

    test('stays quiet for an older release', () {
      expect(selectRelease(_release('0.6.9'), '0.7.0', preview: false), isNull);
    });

    test('compares version parts numerically, not as text', () {
      final minor = selectRelease(_release('0.10.0'), '0.9.0', preview: false);
      expect(minor?.version, '0.10.0');

      final patch = selectRelease(_release('1.2.10'), '1.2.9', preview: false);
      expect(patch?.version, '1.2.10');

      final older = selectRelease(_release('0.9.9'), '0.10.0', preview: false);
      expect(older, isNull);
    });

    test('ignores a newer tag with only the other channel asset', () {
      final previewOnly = _release(
        '0.8.0',
        assets: [_asset('0.8.0', preview: true)],
      );
      expect(selectRelease(previewOnly, '0.7.0', preview: false), isNull);

      final stableOnly = _release('0.8.0');
      expect(selectRelease(stableOnly, '0.7.0', preview: true), isNull);
    });

    test('keeps both channels working when both assets exist', () {
      final both = _release(
        '0.8.0',
        assets: [_asset('0.8.0', preview: true), _asset('0.8.0')],
      );

      expect(selectRelease(both, '0.7.0', preview: false)?.version, '0.8.0');
      expect(selectRelease(both, '0.7.0', preview: true)?.version, '0.8.0');
    });

    test('requires the asset name to match the release version', () {
      final wrongVersion = _release('0.8.0', assets: [_asset('0.7.0')]);
      expect(selectRelease(wrongVersion, '0.7.0', preview: false), isNull);

      final rightVersion = _release(
        '0.8.0',
        assets: [_asset('0.8.0', preview: true), _asset('0.8.0')],
      );
      expect(
        selectRelease(rightVersion, '0.7.0', preview: false)?.version,
        '0.8.0',
      );
    });

    test('finds the channel asset after unrelated ones', () {
      final release = _release(
        '0.8.0',
        assets: [
          {'name': 'notes.txt', 'size': 12},
          _asset('0.8.0', preview: true),
          _asset('0.8.0'),
        ],
      );

      expect(selectRelease(release, '0.7.0', preview: false)?.version, '0.8.0');
    });
  });
}
