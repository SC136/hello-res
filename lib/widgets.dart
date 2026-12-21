import 'dart:ui' as ui;
import 'dart:io';
import 'package:flutter/material.dart';
import 'music.dart';
import 'haptics.dart';

bool desktopLayout(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return (Platform.isLinux || Platform.isWindows) &&
      size.width >= 760 &&
      size.height >= 440;
}

const surface = Color(0xff121113);
const muted = Color(0xffbcb6b6);
const cream = Color(0xfffff8f0);
const motion = Duration(milliseconds: 480);
const curve = Cubic(.24, .75, .26, 1);

Duration desktopMotion(BuildContext context, [int ms = 240]) =>
    Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : ms);

/// Keep the transparent material local to controls that sit over artwork or
/// scrolling content. The rest of the library is an opaque reading surface.
class Frosted extends StatelessWidget {
  const Frosted({
    super.key,
    required this.child,
    this.radius = 32,
    this.color = const Color(0x63201a1b),
  });
  final Widget child;
  final double radius;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: const BorderSide(color: Color(0x26ffffff)),
        ),
        child: child,
      ),
    ),
  );
}

double desktopHeaderHeight(BuildContext context) =>
    switch (MediaQuery.sizeOf(context).height) {
      < 730 => 68,
      < 800 => 78,
      _ => 94,
    };

class Cover extends StatelessWidget {
  const Cover(this.track, {super.key, this.size = 48, this.radius = 10});
  final Track track;
  final double size, radius;
  @override
  Widget build(BuildContext context) {
    final image = track.image;
    final fallback = ColoredBox(
      color: Color.lerp(surface, track.color, .45)!,
      child: Center(
        child: Icon(Icons.music_note_rounded, color: cream, size: size * .46),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: image == null
            ? fallback
            : Image(
                image: ResizeImage.resizeIfNeeded(
                  (size * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(
                    72,
                    1024,
                  ),
                  null,
                  image,
                ),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.music,
    required this.track,
    required this.onTap,
  });
  final Music music;
  final Track track;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final active = music.current.id == track.id;
    final desktop = desktopLayout(context);
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 20, right: 8),
      leading: Cover(track, size: desktop ? 56 : 48),
      title: Text(
        track.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: active ? track.color : cream,
          fontSize: desktop ? 18 : 16,
          fontWeight: FontWeight.w700,
          letterSpacing: -.4,
        ),
      ),
      subtitle: Text(
        track.artist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: muted, fontSize: desktop ? 15 : 14),
      ),
      trailing: IconButton(
        tooltip: 'More options',
        onPressed: Haptic.select.wrap(() => music.showMenu(context, track)),
        icon: const Icon(Icons.more_horiz_rounded, color: muted),
      ),
      onTap: Haptic.press.wrap(onTap),
    );
  }
}

TextStyle heading(double size) => TextStyle(
  fontFamily: 'Bricolage',
  fontWeight: FontWeight.w700,
  fontSize: size,
  letterSpacing: -size * .036,
  height: 1.1,
  color: cream,
);
