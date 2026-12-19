import 'dart:io';
import 'dart:math' as m;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'recap_data.dart';
import 'track.dart';

enum RecapStyle { vinyl, type, collage, minimal }

enum RecapSize { portrait, story, square }

const paper = Color(0xfffff4df), ink = Color(0xff201a19);
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
String recapDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
String recapRange(DateTime a, DateTime b) {
  if (a == b) return recapDate(a);
  final start = a.year != b.year
      ? recapDate(a)
      : a.month == b.month
      ? '${a.day}'
      : '${a.day} ${_months[a.month - 1]}';
  return '$start – ${recapDate(b)}';
}

class RecapCard {
  RecapCard(
    this.data, {
    this.style = RecapStyle.vinyl,
    this.size = RecapSize.portrait,
    this.albumColor = true,
    this.showArtist = true,
    this.showTracks = true,
    this.showTime = true,
    this.showChart = true,
  });
  final RecapData data;
  final RecapStyle style;
  final RecapSize size;
  final bool albumColor, showArtist, showTracks, showTime, showChart;
  late Canvas c;
  final covers = <ui.Image?>[];
  late Color red;
  int get height => switch (size) {
    RecapSize.portrait => 1350,
    RecapSize.square => 1080,
    RecapSize.story => 1920,
  };

  Future<ui.Image?> _decode(Track track) async {
    try {
      await track.deviceArt?.request();
      final path = track.artwork;
      if (path == null) return null;
      final bytes = track.demo
          ? (await rootBundle.load(path)).buffer.asUint8List()
          : await File(path).readAsBytes();
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 720,
        allowUpscaling: false,
      );
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } on Exception {
      return null;
    }
  }

  Future<Uint8List> render() async {
    final recorder = ui.PictureRecorder();
    c = Canvas(recorder);
    try {
      if (showTracks && style != RecapStyle.minimal) {
        for (final track in data.ranked.take(3)) {
          covers.add(await _decode(track));
        }
      }
      if (albumColor) await data.album?.deviceArt?.request();
      final tone = HSLColor.fromColor(
        data.album?.color ?? const Color(0xffde3d1b),
      );
      red = albumColor
          ? tone
                .withLightness(.4)
                .withSaturation(tone.saturation.clamp(.35, .9))
                .toColor()
          : const Color(0xffde3d1b);
      _draw();
      final pic = recorder.endRecording();
      try {
        final im = await pic.toImage(1080, height);
        try {
          return (await im.toByteData(
            format: ui.ImageByteFormat.png,
          ))!.buffer.asUint8List();
        } finally {
          im.dispose();
        }
      } finally {
        pic.dispose();
      }
    } finally {
      for (final image in covers) {
        image?.dispose();
      }
      covers.clear();
    }
  }

  Paint fill(Color color) => Paint()..color = color;
  void circle(double x, double y, double radius, Color col) =>
      c.drawCircle(Offset(x, y), radius, fill(col));
  void line(double y, {double from = 68, double to = 1012}) => c.drawLine(
    Offset(from, y),
    Offset(to, y),
    fill(const Color(0x55201a19))..strokeWidth = 1.6,
  );
  void text(
    String s,
    double x,
    double y,
    double size, {
    String font = 'DM Sans',
    int weight = 600,
    Color color = ink,
    double tracking = 0,
    double anchor = 0,
    double? width,
    double? limit,
  }) {
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: "…",
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: size,
          fontFamily: font,
          fontWeight: FontWeight.values[(weight ~/ 100) - 1],
          fontStyle: font == 'Instrument Serif'
              ? FontStyle.italic
              : FontStyle.normal,
          letterSpacing: tracking,
          color: color,
          fontVariations: [FontVariation('wght', weight.toDouble())],
        ),
      ),
    )..layout(maxWidth: limit ?? double.infinity);
    c.save();
    c.translate(x, y);
    c.scale((width ?? tp.width) / tp.width, 1);
    tp.paint(
      c,
      Offset(
        -anchor * tp.width,
        -tp.computeDistanceToActualBaseline(TextBaseline.alphabetic),
      ),
    );
    c.restore();
    tp.dispose();
  }

  void cover(int i, Rect dest, double radius) {
    c.save();
    c.clipRRect(
      RRect.fromRectAndRadius(dest, Radius.circular(radius)),
      doAntiAlias: true,
    );
    final image = covers[i];
    if (image == null) {
      c.drawRect(dest, fill(red));
      circle(dest.center.dx, dest.center.dy, dest.width * .35, ink);
      circle(dest.center.dx, dest.center.dy, dest.width * .12, paper);
      c.restore();
      return;
    }
    c.drawImageRect(
      image,
      Rect.fromCenter(
        center: Offset(image.width / 2, image.height / 2),
        width: m.min(image.width, image.height).toDouble(),
        height: m.min(image.width, image.height).toDouble(),
      ),
      dest,
      Paint()..filterQuality = FilterQuality.high,
    );
    c.restore();
  }

  void disc() {
    const o = Offset.zero;
    final bounds = Rect.fromCircle(center: o, radius: 243);
    c.drawCircle(
      const Offset(5, 15),
      244,
      fill(const Color(0x66000000))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 13),
    );
    circle(0, 0, 245, ink);
    c.drawCircle(
      o,
      242,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0xff0b090b),
            Color(0xff514846),
            Color(0xff171315),
            Color(0xff100e0e),
            Color(0xff322d2e),
            Color(0xff0a0909),
            Color(0xff514846),
            Color(0xff0d0c0c),
            Color(0xff0b090b),
          ],
          stops: [0, .13, .2, .37, .45, .53, .64, .74, 1],
        ).createShader(bounds),
    );
    for (double r = 94; r < 242; r += 2.4) {
      c.drawCircle(
        o,
        r,
        fill(const Color(0x2efffcef))
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7,
      );
    }
    for (double r in [102, 137, 172, 204, 238]) {
      c.drawCircle(
        o,
        r,
        fill(const Color(0x95000000))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
    circle(0, 0, 87, red);
    circle(0, 0, 82, Color.lerp(red, paper, .18)!);
    circle(0, 0, 47, ink);
    circle(0, 0, 14, paper);
    c.save();
    c.rotate(.4);
    text('HELLO RES', 0, -56, 16, tracking: 2, anchor: .5, weight: 900);
    text('SIDE A', 0, 68, 14, tracking: 3, anchor: .5, weight: 900);
    c.restore();
  }

  void object(double y) {
    c.save();
    c.translate(529, y);
    c.rotate(-.085);
    c.save();
    c.translate(191, 0);
    disc();
    c.restore();
    const sleeve = Rect.fromLTWH(-420, -254, 508, 508);
    c.drawRect(
      sleeve.shift(const Offset(6, 18)),
      fill(const Color(0x66000000))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    c.drawRect(sleeve.shift(const Offset(2, 4)), fill(ink));
    cover(0, sleeve, 2);
    c.drawRect(
      const Rect.fromLTWH(-417, -254, 5, 508),
      fill(const Color(0x44ffcf99)),
    );
    c.drawRect(
      const Rect.fromLTWH(-411, -254, 4, 508),
      fill(const Color(0x44000000)),
    );
    c.restore();
  }

  String elapsed(int ms) => ms < 60000
      ? (ms < 1000 ? '<1 sec' : '${ms ~/ 1000} sec')
      : '${ms ~/ 60000} min';
  void chart(double y) {
    final days = data.daily;
    final peak = days.reduce(m.max);
    final date = data.start;
    final peakDate = DateTime(
      date.year,
      date.month,
      date.day + days.indexOf(peak),
    );
    text(
      'Daily listening',
      68,
      y,
      45,
      font: 'Bricolage',
      weight: 800,
      tracking: -1.7,
    );
    text(
      'Peak  ·  ${peakDate.day} ${_months[peakDate.month - 1]}  /  ${elapsed(peak)}',
      1012,
      y,
      31,
      anchor: 1,
      limit: 570,
    );
    final step = 944 / days.length;
    for (int i = 0; i < days.length; i++) {
      final x = 68 + (i + .5) * step;
      final h = days[i] * 146 / peak;
      final width = m.min(118.0, step * .84);
      if (h > 0) {
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x - width / 2, y + 181 - h, width, h),
            Radius.circular(m.min(width / 3, 12)),
          ),
          fill(days[i] == peak ? red : ink),
        );
      }
      if (days.length <= 7) {
        text(
          [
            'Mon',
            'Tue',
            'Wed',
            'Thu',
            'Fri',
            'Sat',
            'Sun',
          ][(date.weekday - 1 + i) % 7],
          x,
          y + 224,
          28,
          anchor: .5,
          color: days[i] == peak ? red : ink,
        );
      }
    }
    if (days.length > 7) {
      text(recapDate(date), 68, y + 224, 26);
      text(recapDate(data.end), 1012, y + 224, 26, anchor: 1);
    }
  }

  void _draw() {
    final story = size == RecapSize.story;
    final list = showTracks && data.ranked.isNotEmpty;
    final artist = showArtist ? data.topArtist : null;
    final chartVisible = story && showChart && showTime;
    c.drawColor(paper, BlendMode.src);
    final base = chartVisible ? 1640.0 : 1350.0;
    final zoom = m.min(1.0, height / base);
    c.translate((1080 - 1080 * zoom) / 2, (height - base * zoom) / 2);
    c.scale(zoom);
    c.save();
    c.translate(98, 76);
    c.rotate(-.23);
    circle(0, -7, 27, red);
    circle(0, -12, 4, paper);
    c.drawPath(
      Path()
        ..moveTo(-30, 5)
        ..quadraticBezierTo(0, -13, 30, 3)
        ..lineTo(30, 26)
        ..lineTo(-30, 26)
        ..close(),
      fill(ink),
    );
    c.restore();
    text(
      'Hello Res',
      138,
      91,
      48,
      weight: 800,
      font: 'Bricolage',
      tracking: -2.3,
    );
    text(
      recapRange(data.start, data.end).toUpperCase(),
      1012,
      85,
      29,
      anchor: 1,
      tracking: 2,
      weight: 800,
      limit: 620,
    );
    line(132);
    if (showTime) {
      final n = data.totalMs ~/ 60000;
      final value = n == 0 ? '<1' : '$n';
      text(
        value,
        58,
        345,
        251,
        font: 'Bricolage',
        weight: 800,
        tracking: -5,
        width: 457,
      );
      text(
        n == 1 ? 'minute' : 'minutes',
        544,
        342,
        172,
        font: 'Instrument Serif',
        color: red,
        tracking: -5,
        width: 461,
      );
    } else {
      text(
        'My rotation',
        540,
        333,
        192,
        font: 'Instrument Serif',
        color: red,
        anchor: .5,
        limit: 932,
      );
    }
    final center = (!list && !chartVisible) ? 705.0 : 661.0;
    if (!list) {
      c.save();
      c.translate(540, center);
      c.scale(1.12);
      disc();
      c.restore();
    } else {
      switch (style) {
        case RecapStyle.vinyl:
          object(center);
        case RecapStyle.collage:
          for (var i = covers.length - 1; i >= 0; i--) {
            c.save();
            c.translate(540 + (i - (covers.length - 1) / 2) * 259, center);
            c.rotate((i - (covers.length - 1) / 2) * .14);
            const r = Rect.fromLTWH(-212, -212, 424, 424);
            c.drawRect(
              r.shift(const Offset(2, 12)),
              fill(Colors.black38)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
            );
            cover(i, r, 6);
            c.restore();
          }
        case RecapStyle.type:
          final title = data.ranked.first.title.trim().toUpperCase();
          final chars = (title.isEmpty ? '♪' : title).characters;
          final cut = (chars.length / 2).ceil();
          final lines = chars.length < 4
              ? [chars.toString()]
              : [chars.take(cut).toString(), chars.skip(cut).toString()];
          c.saveLayer(const Rect.fromLTWH(60, 355, 960, 610), Paint());
          for (final (i, str) in lines.indexed) {
            text(
              str.trim(),
              540,
              center + (lines.length == 1 ? 100 : i * 254 - 12),
              322,
              anchor: .5,
              font: 'Bricolage',
              weight: 800,
              width: 940,
              tracking: -6,
            );
          }
          c.saveLayer(
            const Rect.fromLTWH(60, 355, 960, 610),
            Paint()..blendMode = BlendMode.srcIn,
          );
          cover(0, Rect.fromLTWH(60, center - 480, 960, 960), 0);
          c.drawColor(red.withValues(alpha: .19), BlendMode.srcOver);
          c.restore();
          c.restore();
        case RecapStyle.minimal:
          text('ON REPEAT', 540, 535, 29, anchor: .5, tracking: 5, color: red);
          text(
            data.ranked.first.title,
            540,
            698,
            144,
            font: 'Instrument Serif',
            anchor: .5,
            limit: 924,
          );
          if (showArtist) {
            text(
              data.ranked.first.artist,
              540,
              789,
              52,
              anchor: .5,
              limit: 920,
            );
          }
      }
    }
    if (chartVisible) chart(1019);
    final y = base - 362;
    line(y - 4);
    if (!list) {
      text(
        artist == null ? 'LISTENING RECAP' : 'TOP ARTIST',
        540,
        y + 98,
        30,
        tracking: 4,
        anchor: .5,
        color: red,
      );
      text(
        artist ?? 'Hello Res',
        540,
        y + 234,
        118,
        anchor: .5,
        font: 'Instrument Serif',
        limit: 932,
      );
      return;
    }
    text(
      'Top tracks',
      68,
      y + 55,
      45,
      font: 'Bricolage',
      weight: 800,
      tracking: -1.6,
    );
    if (artist != null) {
      text('Top artist   /   $artist', 1012, y + 53, 31, anchor: 1, limit: 646);
    }
    for (final (i, t) in data.ranked.take(3).indexed) {
      final row = y + 129 + i * 88;
      text('0${i + 1}', 68, row, 30, weight: 700, color: red);
      if (covers.isNotEmpty) cover(i, Rect.fromLTWH(142, row - 46, 64, 64), 8);
      text(
        t.title,
        covers.isEmpty ? 142 : 229,
        row,
        42,
        weight: 700,
        tracking: -1.4,
        limit: showTime ? 560 : 774,
      );
      if (showTime) {
        text(elapsed(data.totals[t.id]!), 1012, row, 34, anchor: 1, limit: 207);
      }
    }
  }
}
