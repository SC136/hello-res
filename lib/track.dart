import 'dart:io';
import 'package:flutter/material.dart';

Uri sessionCover(List<String> parts) => Uri(
  scheme: 'content',
  host: const bool.fromEnvironment('HELLO_RES_PUBLIC')
      ? 'dev.swar.hellores.covers'
      : 'dev.swar.hello_res.covers',
  pathSegments: parts,
);

/// Shared by tracks from a single phone album. Artwork is loaded on demand.
class DeviceArt {
  DeviceArt(this.sessionUri, this.load);
  final Uri sessionUri;
  final Future<void> Function(DeviceArt) load;
  bool _requested = false;
  String? file;
  Color? color;
  void request() {
    if (_requested) return;
    _requested = true;
    load(this);
  }
}

class Track {
  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.source,
    required String? artwork,
    required Color color,
    this.deviceArt,
    this.format = '',
    this.modified = 0,
    this.genre = '',
    this.demo = false,
  }) : _artwork = artwork,
       _color = color;
  final String id, title, artist, album, source, genre;
  final String? _artwork;
  final Color _color;
  final String format;
  final int modified;
  final DeviceArt? deviceArt;
  bool get fromPhone => source.startsWith('content://');
  String? get artwork => deviceArt?.file ?? _artwork;
  Color get color => deviceArt?.color ?? _color;
  final bool demo;
  ImageProvider? get image {
    deviceArt?.request();
    if (artwork == null) return null;
    if (demo) return AssetImage(artwork!);
    return FileImage(File(artwork!));
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'album': album,
    'source': source,
    'artwork': artwork,
    'color': color.toARGB32(),
    'genre': genre,
    'demo': demo,
  };
  factory Track.fromJson(Map<String, dynamic> m) => Track(
    id: m['id'],
    title: m['title'],
    artist: m['artist'],
    album: m['album'],
    source: m['source'],
    artwork: m['artwork'],
    color: Color(m['color']),
    genre: m['genre'] ?? '',
    demo: m['demo'] ?? false,
  );
  bool matches(String query) => [
    title,
    artist,
    album,
    genre,
  ].any((s) => s.toLowerCase().contains(query.trim().toLowerCase()));
}

const demos = [
  Track(
    id: 'dusk',
    title: 'Dusk',
    artist: 'Hello Res',
    album: 'Dusk',
    genre: 'Neo-soul',
    source: 'assets/audio/dusk.mp3',
    artwork: 'assets/covers/dusk.png',
    color: Color(0xffffac80),
    demo: true,
  ),
  Track(
    id: 'tide',
    title: 'Slow Tide',
    artist: 'Hello Res',
    album: 'Slow Tide',
    genre: 'Ambient',
    source: 'assets/audio/tide.mp3',
    artwork: 'assets/covers/tide.png',
    color: Color(0xff8acbfe),
    demo: true,
  ),
  Track(
    id: 'orbit',
    title: 'Orbit',
    artist: 'Hello Res',
    album: 'Orbit',
    genre: 'Electronic',
    source: 'assets/audio/orbit.mp3',
    artwork: 'assets/covers/orbit.png',
    color: Color(0xffd1afff),
    demo: true,
  ),
];
