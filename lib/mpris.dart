part of 'music.dart';

/// Expose the existing controller to desktop shells and media keys. A missing
/// session bus (for example in a headless session) must not prevent playback.
class MprisService extends DBusObject {
  MprisService(this.music) : super(DBusObjectPath('/org/mpris/MediaPlayer2'));

  static const _root = 'org.mpris.MediaPlayer2';
  static const _player = '$_root.Player';
  static const _loops = ['None', 'Playlist', 'Track'];
  static const _writable = {'Volume', 'Rate', 'LoopStatus', 'Shuffle'};
  static const _methods = {
    _root: {'Raise': '', 'Quit': ''},
    _player: {
      'Play': '',
      'Pause': '',
      'PlayPause': '',
      'Stop': '',
      'Next': '',
      'Previous': '',
      'Seek': 'x',
      'SetPosition': 'ox',
      'OpenUri': 's',
    },
  };

  final Music music;
  bool _stopped = false;
  bool _closed = false;
  Map<String, DBusValue> _last = {};

  Future<void> start() async {
    try {
      final bus = DBusClient.session();
      await bus.registerObject(this);
      if (_closed) return;
      const flags = {DBusRequestNameFlag.doNotQueue};
      const name = '$_root.hello_res';
      final result = await bus.requestName(name, flags: flags);
      if (result == DBusRequestNameReply.exists) {
        await bus.requestName('$name.instance$pid', flags: flags);
      }
      if (_closed) return;
      _last = _properties;
      music.addListener(_changed);
    } catch (error) {
      debugPrint('Desktop media controls unavailable: $error');
      dispose();
    }
  }

  void dispose() {
    if (_closed) return;
    _closed = true;
    music.removeListener(_changed);
    client?.close().ignore();
  }

  static final _identity = <String, DBusValue>{
    'CanQuit': DBusBoolean(true),
    'CanRaise': DBusBoolean(true),
    'HasTrackList': DBusBoolean(false),
    'Identity': DBusString('Hello Res'),
    'DesktopEntry': DBusString('dev.swar.hello_res'),
    'SupportedUriSchemes': DBusArray.string(['file']),
    'SupportedMimeTypes': DBusArray.string([
      'audio/mpeg',
      'audio/flac',
      'audio/mp4',
      'audio/aac',
      'audio/wav',
      'audio/ogg',
      'audio/opus',
      'audio/webm',
    ]),
  };

  DBusObjectPath get _trackId {
    final id = music.current.id.replaceAll(RegExp('[^a-zA-Z0-9_]'), '_');
    return DBusObjectPath('/org/mpris/MediaPlayer2/track/${music.index}_$id');
  }

  DBusDict get _metadata {
    final track = music.current;
    String url(String path) => Uri.file(
      track.demo
          ? p.join(
              p.dirname(Platform.resolvedExecutable),
              'data',
              'flutter_assets',
              path,
            )
          : path,
    ).toString();
    return DBusDict.stringVariant({
      'mpris:trackid': _trackId,
      'mpris:length': DBusInt64(music.duration.inMicroseconds),
      if (track.artwork case final art?) 'mpris:artUrl': DBusString(url(art)),
      'xesam:url': DBusString(url(track.source)),
      'xesam:title': DBusString(track.title),
      'xesam:artist': DBusArray.string([track.artist]),
      'xesam:album': DBusString(track.album),
      if (track.genre.isNotEmpty)
        'xesam:genre': DBusArray.string([track.genre]),
    });
  }

  Map<String, DBusValue> get _properties => {
    'PlaybackStatus': DBusString(
      music.playing
          ? 'Playing'
          : _stopped || !music._loaded
          ? 'Stopped'
          : 'Paused',
    ),
    'LoopStatus': DBusString(_loops[music.repeat]),
    'Rate': DBusDouble(music.speed),
    'Shuffle': DBusBoolean(music.shuffle),
    'Metadata': _metadata,
    'Volume': DBusDouble(music.volume),
    'Position': DBusInt64(music.playbackPosition.inMicroseconds),
    'MinimumRate': DBusDouble(.5),
    'MaximumRate': DBusDouble(2),
    'CanGoNext': DBusBoolean(music.queue.length > 1),
    'CanGoPrevious': DBusBoolean(music.queue.length > 1),
    'CanPlay': DBusBoolean(true),
    'CanPause': DBusBoolean(true),
    'CanSeek': DBusBoolean(music.duration > Duration.zero),
    'CanControl': DBusBoolean(true),
  };

  void _changed() {
    if (music.playing) _stopped = false;
    final properties = _properties;
    final changed = Map.of(properties)
      ..removeWhere((key, value) => key == 'Position' || _last[key] == value);
    _last = properties;
    if (changed.isNotEmpty) {
      emitPropertiesChanged(_player, changedProperties: changed).ignore();
    }
  }

  void seeked(Duration position) {
    if (!_closed && client != null) {
      emitSignal(_player, 'Seeked', [
        DBusInt64(position.inMicroseconds),
      ]).ignore();
    }
  }

  @override
  Map<String, Map<String, DBusValue>> get interfacesAndProperties => {
    _root: _identity,
    _player: _properties,
  };

  @override
  List<DBusIntrospectInterface> introspect() => [
    for (final entry in interfacesAndProperties.entries)
      DBusIntrospectInterface(
        entry.key,
        methods: [
          for (final method in _methods[entry.key]!.entries)
            DBusIntrospectMethod(
              method.key,
              args: [
                for (final type in method.value.split(''))
                  DBusIntrospectArgument(
                    DBusSignature(type),
                    DBusArgumentDirection.in_,
                  ),
              ],
            ),
        ],
        properties: [
          for (final prop in entry.value.entries)
            DBusIntrospectProperty(
              prop.key,
              prop.value.signature,
              access: _writable.contains(prop.key)
                  ? DBusPropertyAccess.readwrite
                  : DBusPropertyAccess.read,
              annotations: [
                if (prop.key == 'Position' || prop.key == 'CanControl')
                  DBusIntrospectAnnotation(
                    'org.freedesktop.DBus.Property.EmitsChangedSignal',
                    'false',
                  ),
              ],
            ),
        ],
        signals: [
          if (entry.key == _player)
            DBusIntrospectSignal(
              'Seeked',
              args: [
                DBusIntrospectArgument(
                  DBusSignature('x'),
                  DBusArgumentDirection.out,
                  name: 'Position',
                ),
              ],
            ),
        ],
      ),
  ];

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async {
    final properties = interfacesAndProperties[interface];
    if (properties == null) return DBusMethodErrorResponse.unknownInterface();
    return DBusGetAllPropertiesResponse(properties);
  }

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final properties = interfacesAndProperties[interface];
    if (properties == null) return DBusMethodErrorResponse.unknownInterface();
    final value = properties[name];
    if (value == null) return DBusMethodErrorResponse.unknownProperty();
    return DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> setProperty(
    String interface,
    String name,
    DBusValue value,
  ) async {
    final properties = interfacesAndProperties[interface];
    if (properties == null) return DBusMethodErrorResponse.unknownInterface();
    if (!properties.containsKey(name)) {
      return DBusMethodErrorResponse.unknownProperty();
    }
    if (!_writable.contains(name)) {
      return DBusMethodErrorResponse.propertyReadOnly();
    }
    if (value.signature != properties[name]!.signature) {
      return DBusMethodErrorResponse.invalidArgs();
    }
    switch (name) {
      case 'Volume':
        if (!value.asDouble().isFinite) {
          return DBusMethodErrorResponse.invalidArgs();
        }
        music.setVolume(value.asDouble());
      case 'Rate':
        final rate = value.asDouble();
        if (rate == 0) {
          if (music.playing) music.toggle();
        } else if (!rate.isFinite || rate < .5 || rate > 2) {
          return DBusMethodErrorResponse.invalidArgs();
        } else {
          music.setSpeed(rate);
        }
      case 'LoopStatus':
        final mode = _loops.indexOf(value.asString());
        if (mode < 0) return DBusMethodErrorResponse.invalidArgs();
        music._setRepeat(mode);
      case 'Shuffle':
        if (music.shuffle != value.asBoolean()) await music.toggleShuffle();
    }
    return DBusMethodSuccessResponse();
  }

  Future<void> _skip(int step) async {
    if (music.queue.length > 1) {
      await music.switchTrack(music.adjacentIndex(step));
    }
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall methodCall) async {
    final methods = _methods[methodCall.interface];
    if (methods == null) return DBusMethodErrorResponse.unknownInterface();
    final signature = methods[methodCall.name];
    if (signature == null) return DBusMethodErrorResponse.unknownMethod();
    if (signature != methodCall.signature.value) {
      return DBusMethodErrorResponse.invalidArgs();
    }
    if (_closed) return DBusMethodErrorResponse.failed();
    try {
      switch (methodCall.name) {
        case 'Raise':
          await const MethodChannel(
            'dev.swar.hello_res/desktop',
          ).invokeMethod<void>('raise');
        case 'Quit':
          await music.savePosition();
          // Reply on the bus before Flutter tears down the application.
          Timer.run(
            () => ServicesBinding.instance.exitApplication(
              AppExitType.cancelable,
            ),
          );
        case 'Play':
          if (!music.playing) music.toggle();
        case 'Pause':
          if (music.playing) music.toggle();
        case 'PlayPause':
          music.toggle();
        case 'Stop':
          await music._audio?.pause();
          music.seek(Duration.zero);
          _stopped = true;
          _changed();
        case 'Next':
          await _skip(1);
        case 'Previous':
          await _skip(-1);
        case 'Seek':
          final offset = methodCall.values.single.asInt64();
          final now = music.playbackPosition.inMicroseconds;
          if (offset > music.duration.inMicroseconds - now) {
            await _skip(1);
          } else {
            music.seek(Duration(microseconds: math.max(0, now + offset)));
          }
        case 'SetPosition':
          final at = Duration(microseconds: methodCall.values.last.asInt64());
          if (methodCall.values.first == _trackId &&
              at >= Duration.zero &&
              at <= music.duration) {
            music.seek(at);
          }
        case 'OpenUri':
          final uri = Uri.tryParse(methodCall.values.single.asString());
          if (uri == null ||
              !uri.isScheme('file') ||
              uri.host.isNotEmpty ||
              !uri.path.startsWith('/') ||
              uri.hasQuery ||
              uri.hasFragment) {
            return DBusMethodErrorResponse.invalidArgs();
          }
          if (!await music.openFile(uri.toFilePath())) {
            return DBusMethodErrorResponse.failed('Cannot open audio file');
          }
      }
      return DBusMethodSuccessResponse();
    } catch (e) {
      debugPrint('Desktop media control: $e');
      return DBusMethodErrorResponse.failed();
    }
  }
}
