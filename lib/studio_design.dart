import 'dart:convert';
import 'package:flutter/material.dart';

enum ArtStyle { immersive, cookie, type }

enum StudioFont {
  editorial('Editorial', 'Instrument Serif'),
  modern('Modern', 'DM Sans'),
  bold('Bold', 'Bricolage'),
  signature('Signature', 'Allison'),
  mono('Mono', 'monospace');

  const StudioFont(this.label, this.family);
  final String label, family;
  TextStyle apply(TextStyle base) => base.copyWith(
    fontFamily: family,
    fontStyle: this == editorial ? FontStyle.italic : FontStyle.normal,
    fontWeight: this == bold
        ? FontWeight.w900
        : this == signature || this == editorial
        ? FontWeight.normal
        : base.fontWeight,
    fontSize:
        base.fontSize! *
        (this == signature
            ? 1.25
            : this == mono
            ? .87
            : 1),
  );
}

class StudioDesign {
  StudioDesign({
    this.style = ArtStyle.immersive,
    this.color,
    this.title = StudioFont.editorial,
    this.artist = StudioFont.modern,
  });
  ArtStyle style;
  Color? color;
  StudioFont title, artist;
  StudioDesign copy() =>
      StudioDesign(style: style, color: color, title: title, artist: artist);
  Map<String, dynamic> toJson() => {
    'style': style.name,
    'color': color?.toARGB32(),
    'title': title.name,
    'artist': artist.name,
  };
  factory StudioDesign.read(Map data) {
    final rgb = data['color'];
    return StudioDesign(
      style: ArtStyle.values.asNameMap()[data['style']] ?? ArtStyle.immersive,
      color: rgb is int ? Color(rgb | 0xff000000) : null,
      title:
          StudioFont.values.asNameMap()[data['title']] ?? StudioFont.editorial,
      artist:
          StudioFont.values.asNameMap()[data['artist']] ?? StudioFont.modern,
    );
  }
}

class StudioLibrary {
  StudioDesign active = StudioDesign();
  final presets = <String, StudioDesign>{};
  String encode() => jsonEncode({'active': active, 'presets': presets});
  factory StudioLibrary.decode(String? raw) {
    final library = StudioLibrary();
    if (raw == null) return library;
    try {
      final data = jsonDecode(raw);
      if (data is Map) {
        if (data['active'] case final Map design) {
          library.active = StudioDesign.read(design);
        }
        if (data['presets'] case final Map presets) {
          for (final entry in presets.entries) {
            if (entry.value is Map) {
              library.presets[entry.key] = StudioDesign.read(entry.value);
            }
          }
        }
      }
    } on FormatException {
      return library;
    }
    return library;
  }
  StudioLibrary();
}
