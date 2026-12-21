import 'dart:io';
import 'dart:async';
import 'dart:ui' show AppExitResponse, PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'browse.dart';
import 'player_layer.dart';
import 'home.dart';
import 'music.dart';
import 'linux_audio.dart';
import 'opening.dart';
import 'widgets.dart';
import 'updates.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isLinux) LinuxAudio.register();
  if (Platform.isAndroid) {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'dev.swar.hello_res.playback',
      androidNotificationChannelName: 'Music playback',
      androidNotificationIcon: 'drawable/ic_media_hello_res',
      androidNotificationOngoing: true,
      artDownscaleWidth: 512,
      artDownscaleHeight: 512,
    );
  }
  runApp(HelloRes(initialFile: Platform.isLinux ? args.firstOrNull : null));
}

class HelloRes extends StatelessWidget {
  const HelloRes({super.key, this.initialFile});
  final String? initialFile;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: notices,
    title: 'Hello Res',
    scrollBehavior: const MaterialScrollBehavior().copyWith(
      dragDevices: PointerDeviceKind.values.toSet(),
    ),
    theme: ThemeData(
      brightness: Brightness.dark,
      fontFamily: 'DM Sans',
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xffffae85),
        brightness: Brightness.dark,
        surface: surface,
      ),
      scaffoldBackgroundColor: surface,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      iconTheme: const IconThemeData(color: cream),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Color(0xff383334),
        contentTextStyle: TextStyle(color: cream, fontFamily: 'DM Sans'),
      ),
    ),
    home: Shell(initialFile: initialFile),
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key, this.initialFile});
  final String? initialFile;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  final music = Music();
  int tab = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isWindows || Platform.isLinux) {
      HardwareKeyboard.instance.addHandler(_desktopKey);
    }
    unawaited(_initializeMusic());
    unawaited(_checkUpdates());
  }

  Future<void> _initializeMusic() async {
    await music.init();
    if (!mounted) return;
    final file = widget.initialFile;
    if (file != null) await music.openFile(File(file).absolute.path);
  }

  Future<void> _checkUpdates() async {
    if (!Platform.isAndroid) return;
    final release = await updates.check();
    if (!mounted || release == null) return;
    notices.currentState?.showSnackBar(
      SnackBar(
        content: Text('Hello Res ${release.version} is available'),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'View',
          onPressed: () {
            if (!mounted) return;
            showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Updates'),
                content: const SingleChildScrollView(child: UpdateSettings()),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Close'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  bool _desktopKey(KeyEvent event) {
    if (event is! KeyDownEvent || event.synthesized) return false;
    final focus = FocusManager.instance.primaryFocus?.context;
    if (focus?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return false;
    }
    final keyboard = HardwareKeyboard.instance;
    if (Platform.isLinux &&
        (keyboard.isAltPressed ||
            keyboard.isMetaPressed ||
            keyboard.isShiftPressed)) {
      return false;
    }
    if (Platform.isLinux && keyboard.isControlPressed) {
      switch (event.logicalKey) {
        case LogicalKeyboardKey.arrowLeft:
          music.previous();
        case LogicalKeyboardKey.arrowRight:
          music.next();
        case LogicalKeyboardKey.arrowUp:
        case LogicalKeyboardKey.arrowDown:
          final step = event.logicalKey == LogicalKeyboardKey.arrowUp
              ? .05
              : -.05;
          music.setVolume((music.volume + step).clamp(0.0, 1.0));
        case LogicalKeyboardKey.keyO:
          if (ModalRoute.isCurrentOf(context) != true) return false;
          music.showImport(context);
        default:
          return false;
      }
      return true;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.space:
      case LogicalKeyboardKey.mediaPlayPause:
        music.toggle();
      case LogicalKeyboardKey.mediaPlay:
        if (!music.playing) music.toggle();
      case LogicalKeyboardKey.mediaPause:
        if (music.playing) music.toggle();
      case LogicalKeyboardKey.mediaTrackNext:
        music.next();
      case LogicalKeyboardKey.mediaTrackPrevious:
        music.previous();
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.arrowRight:
        if (!Platform.isLinux ||
            ModalRoute.isCurrentOf(context) != true ||
            focus?.findAncestorWidgetOfExactType<Slider>() != null) {
          return false;
        }
        final seconds = event.logicalKey == LogicalKeyboardKey.arrowLeft
            ? -5
            : 5;
        music.seek(music.playbackPosition + Duration(seconds: seconds));
      default:
        return false;
    }
    return true;
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    if (Platform.isLinux) await music.prepareForExit();
    return AppExitResponse.exit;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      music.refreshOnResume();
      unawaited(_checkUpdates());
    } else {
      music.savePosition();
    }
  }

  @override
  void dispose() {
    if (Platform.isWindows || Platform.isLinux) {
      HardwareKeyboard.instance.removeHandler(_desktopKey);
    }
    WidgetsBinding.instance.removeObserver(this);
    music.dispose();
    super.dispose();
  }

  void select(int i) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => tab = i);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final desktop = desktopLayout(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        systemNavigationBarColor: surface,
      ),
      child: Scaffold(
        body: Opening(
          child: ListenableBuilder(
            listenable: music,
            builder: (context, _) {
              final tabs = [
                HomeTab(music: music, library: () => select(2)),
                SearchTab(music: music),
                LibraryTab(music: music, onSearch: () => select(1)),
              ];
              return PlayerLayer(
                key: music.navigation.rootKey,
                music: music,
                tab: tab,
                select: select,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    for (int i = 0; i < 3; i++)
                      IgnorePointer(
                        ignoring: i != tab,
                        child: ExcludeSemantics(
                          excluding: i != tab,
                          child: AnimatedSlide(
                            offset: desktop
                                ? Offset(0, i == tab ? 0 : .022)
                                : Offset((i - tab) * .06, 0),
                            curve: curve,
                            duration: reduced
                                ? Duration.zero
                                : desktop
                                ? const Duration(milliseconds: 290)
                                : motion,
                            child: AnimatedOpacity(
                              opacity: i == tab ? 1 : 0,
                              curve: curve,
                              duration: reduced
                                  ? Duration.zero
                                  : Duration(milliseconds: desktop ? 190 : 380),
                              child: TickerMode(
                                enabled: i == tab,
                                child: ExcludeFocus(
                                  excluding: i != tab,
                                  child: tabs[i],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
