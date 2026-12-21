import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hello_res/music.dart';

void main() {
  const player = 'org.mpris.MediaPlayer2.Player';
  late Music music;
  late MprisService service;
  setUp(() {
    music = Music()..duration = const Duration(seconds: 60);
    service = MprisService(music);
  });
  tearDown(() {
    service.dispose();
    music.dispose();
  });

  Future<DBusMethodResponse> call(String name, List<DBusValue> args) =>
      service.handleMethodCall(
        DBusMethodCall(
          sender: ':1.5',
          interface: player,
          name: name,
          values: args,
        ),
      );

  test('Desktop metadata and position use the current queue entry', () async {
    final props = service.interfacesAndProperties[player]!;
    final metadata = props['Metadata']!.asStringVariantDict();
    expect(metadata['xesam:title']!.asString(), music.current.title);
    expect(metadata['mpris:length']!.asInt64(), 60000000);
    expect(Uri.parse(metadata['mpris:artUrl']!.asString()).scheme, 'file');
    final id = metadata['mpris:trackid']!;
    await call('SetPosition', [id, DBusInt64(8000000)]);
    expect(music.position.inSeconds, 8);
    await call('Seek', [DBusInt64(-2000000)]);
    expect(music.position.inSeconds, 6);
    music.index = 1;
    await call('SetPosition', [id, DBusInt64(9000000)]);
    expect(music.position.inSeconds, 6);
  });

  test('Only valid desktop settings update the player', () async {
    await service.setProperty(player, 'Rate', DBusDouble(1.25));
    await service.setProperty(player, 'Volume', DBusDouble(.4));
    await service.setProperty(player, 'LoopStatus', DBusString('Track'));
    await service.setProperty(player, 'Shuffle', DBusBoolean(true));
    expect(music.speed, 1.25);
    expect(music.volume, .4);
    expect(music.repeat, 2);
    expect(music.shuffle, isTrue);
    expect(
      await service.setProperty(player, 'Rate', DBusDouble(3)),
      isA<DBusMethodErrorResponse>(),
    );
    expect(
      await service.setProperty(player, 'Volume', DBusString('1')),
      isA<DBusMethodErrorResponse>(),
    );
    expect(music.speed, 1.25);
    expect(music.volume, .4);
  });

  test('OpenUri rejects remote and relative paths', () async {
    for (final uri in [
      'https://example.org/file',
      'file://server/a',
      '../clip',
    ]) {
      expect(
        await call('OpenUri', [DBusString(uri)]),
        isA<DBusMethodErrorResponse>(),
      );
    }
  });
}
