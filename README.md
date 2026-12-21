# Hello Res

[Download for Android](https://hello-res-music.vercel.app/) · [Signed releases](https://github.com/SC136/hello-res/releases) · [Website source](https://github.com/SC136/hello-res-website) · [Build from source](#development)

Hello Res is an offline music player for Android and Windows, with a Linux preview built with Flutter. Play your own files without an account, follow synced lyrics and explore your listening history.

## New in 0.7.0

- Open Studio from Now Playing to switch between Immersive, Cookie and Type, customize colors and fonts, and save presets. Cookie rotates the scalloped frame while the cover stays upright.
- Tap Lyrics to read along without leaving Now Playing. The seek bar and playback controls stay in place.
- Open Listening Stats → Share to preview a Recap card, choose the date range and visible stats, then save a PNG or share it through Android.
- Artist, Listening Stats and Queue now share the main mini-player and its gestures.

## Android updates

On launch or resume, Hello Res checks the latest stable GitHub release once a day. The request contains no music or listening history. Turn this off or check manually in **Settings → Updates**. Tap **Update to…** to download the APK. If Android asks for permission to install from Hello Res, allow it, return and tap the update again. Android asks you to confirm installation.

For releases, increase both the version and Android build number. Publish a stable tag `vX.Y.Z` with `Hello-Res-X.Y.Z-Android.apk` signed by the existing release key. Previews only accept a separate `Hello-Res-X.Y.Z-Preview.apk` on that release with the matching preview package and signature. The app verifies the GitHub asset size and SHA-256 digest before checking the Android package, version and signer.

## Android player

- Open Settings from the gear on Home. Playback speed, the Android equalizer, crossfade, haptics, living backgrounds, word highlighting and privacy preferences are saved locally. Drag the sleep timer dial to set 1–120 minutes. The timer fades app volume over its last 30 seconds.
- The Queue page supports dragging by the handle and swiping left to remove a queued song. The current song stays in the queue. The default playlist uses the native player's gapless support where the files and decoder allow it. Crossfade is optional and skips short clips and repeat-one.
- Artist and Listening stats are full-screen pages. Artist photos are on by default. Opening an artist page sends the artist name to Deezer for an exact-name search and caches a matching photo on this device. Turn off Artist photos in Settings to use local artwork only.
- In Listening stats, slide across the bars to inspect a day. Use the history icon for daily listening time grouped by track. The timeline is based on daily totals rather than exact play timestamps. Recently played is also available in Settings.
- Enhanced LRC lines with word cues such as `[00:01]<00:01>Hello <00:02>there` highlight as each cue passes. Regular LRC files retain line highlighting.
- Use Settings → Home screen widget to ask Android to add the player. You can also add it from the launcher’s Widgets menu.

## Try it

On a fresh launch, the record lifts out of the Hello Res icon and its center opens onto Home. Tap to skip. Returning to the running app keeps your place. The intro respects the system's reduced motion setting.

- **Android** — Install the public APK on Android 7.0 or newer. The developer preview can stay installed alongside it. Each installation has its own permissions, playlists, stats and settings.
- **Windows x64** — Extract the entire ZIP and launch `hello_res.exe`. Keep the DLLs and data folder beside the executable. A machine without the Microsoft Visual C++ 2015–2022 x64 runtime may need it installed.
- On Android, grant **Music and audio** access to find music already on your phone. Hello Res reads Android's media index on launch and resume, and listens for changes while open. These tracks play from their original location. Android must index the files as music. Private streaming downloads, alarms, voice recordings and notification sounds are excluded.
- To check the library again, use **Library → + → Rescan phone**. If you declined access, use **Allow music access** to enable it later. Revoking access in Android settings removes discovered tracks from the app. Manual imports and the three demo tracks stay available.
- You can also choose audio files manually with **+** on Home. Android makes private copies of manually selected files so they survive picker cache cleanup. Windows and Linux support files or a folder and play from the original paths.
- Tap the mini-player or drag it up to open Now Playing. Drag down, tap the chevron or use Android Back to collapse it. Reverse a drag before releasing to stay in the current view. The cover, song details, waveform and controls move with your finger. The system's reduced motion setting skips the settling animation.
- Swipe left on the artwork, song details or mini-player to preview the next song. Swipe right for the previous song. Pull back to cancel, or release after a quarter of the width or a quick flick to switch. Swipes follow shuffle order and keep paused playback paused. The Previous button still restarts the current song after four seconds.
- Drag across the waveform or the thin mini-player seek bar to change position.
- Open **Lyrics** in Now Playing. Hello Res checks your saved choice, a readable matching `.lrc` beside the song, then supported embedded tags. Android may hide neighboring files even when music access is allowed. Use **Import file** to choose a UTF-8 or BOM-marked UTF-16 `.lrc` or `.txt` up to 512 KiB.
- Timed lyrics follow playback. Tap a line to seek. Scroll to browse, then tap **Follow song** to return to the active line. Plain text stays scrollable without highlighting.
- **Find lyrics** sends the current title and artist as a search query to LRCLIB over HTTPS. You can edit the query and search again. The duration helps rank matches locally. Opening Lyrics and changing songs do not trigger an online request. Tap a result to save it privately on this device. The lyrics menu lets you replace or remove this copy without editing the music file.
- A gradual fade behind the dock keeps scrolling rows clear of the system gesture area.
- Tap Home, Search or Library, or slide the highlighted pill along the bottom row. A light tick marks each new tab. Release to switch or slide back before letting go to stay on the current page.
- On Android, playback controls, likes, library selections and playlist changes use the phone's touch feedback. Both seek bars give light ticks as you scrub, with the final seek on release. Touch vibration follows Android settings. Effects vary by device.
- Tap the heart in either player or double-tap the full artwork to like a song. The ripple starts at the touch point and follows the cover palette. Tap the heart again to remove the like.
- Android media panels that show custom playback actions also show a heart. An outline means Like and a filled heart means Unlike. Both controls use the same saved favorites as the app.
- The crossed arrows in Android’s media panel toggle Shuffle for the current queue. A dot below the arrows means Shuffle is on. You can also switch it off in Now Playing.
- On Android, the format button also shows bitrate when available. Tap it for source details including codec, sample rate, bit depth, channels and file size. A leading ≈ marks an estimate from file size and duration. These values describe the source file, and Bluetooth or device output may differ.
- Each of the 37 bars shows the relative audio level of one equal part of the recording. The current bar fills from bottom to top in sync with playback. Its height stays tied to the recording. The app analyzes decoded samples locally on a background worker, then caches the bar heights. A simple progress line remains usable while loading or when the decoder cannot read a track.
- Use the track menu to play next, save to a playlist or browse the album or artist. Open Library, then Playlists, to find your likes and custom playlists.
- Tap the artist name in Now Playing or open an artist from Library or Search. The artist page groups releases by album and ranks top songs by listening time.
- Tap the bar chart on Home for listening stats. Browse seven-day periods or calendar months and select a day for its songs. The app saves daily listening time per track on this device. Totals start with version 0.5.0. Pauses and buffering are excluded. Seeking does not add the skipped time. Abrupt shutdowns can lose up to the last checkpoint (normally ten seconds).

## Desktop player

<details>
<summary>See Home and Now Playing on Linux</summary>

![Home with Spotlight, recent albums, the queue and playback controls](docs/desktop/desktop.png)
![Now Playing with artwork, waveform and transport controls](docs/desktop/nowplaying.png)

</details>

On Windows and Linux, choose **Add music** on Home to import files or a folder. Use the sidebar to open Search, Library, Listening stats, playlists and Settings. Narrowing the window reduces the sidebar to icons, then switches to the compact layout.

- Use the Spotlight arrows to browse songs without interrupting playback. The heart beside **Play now** saves the featured song. The heart in the player bar saves the current song.
- Press **Space** to play or pause. Drag the seek bar to change position, or click the speaker to mute and restore volume. Click the cover or expand button to open Now Playing.
- Open **Play queue** to reorder songs by their handles. Click **×** to remove a queued song. The current song stays in the queue.
- Drag a horizontal shelf to browse more songs. Right-click a cover on the recent shelf to open its track menu.

## Development

Built using Flutter 3.38.8, Dart 3.10, JDK 17-compatible Android tooling and Visual Studio Build Tools 2022. Install Flutter's Android and Windows prerequisites and run `flutter doctor`. Windows plugin linking needs developer symlink support or existing plugin junctions.

```sh
flutter pub get
flutter analyze
flutter test
flutter run -d windows
flutter build windows --release
flutter build apk --release
```

### Linux development preview

Use **Add music** or **Ctrl+O** to import files or an entire folder. Hello Res plays from the original paths, skips duplicate paths and looks for cover or folder images and matching LRC files. You can also open a local song from the file manager or pass its path to `hello_res`.

The Linux player supports queue edits, shuffle, repeat, speed, resume and optional crossfade. With crossfade off, mpv uses gapless playback where the files and output allow it. The bundled Rust decoder analyzes waveforms in the background and caches the 37 bars in the application cache.

| Shortcut | Action |
|---|---|
| Space | Play or pause |
| Left / Right | Seek five seconds |
| Ctrl+Left / Ctrl+Right | Previous / next |
| Ctrl+Up / Ctrl+Down | Raise / lower volume |
| Ctrl+O | Import files or folders |

Hello Res publishes metadata, artwork and playback controls over MPRIS on the session D-Bus. Desktop environments such as GNOME and KDE can route media keys and headset controls to the active player. To check integration, run `playerctl -p hello_res metadata` or `playerctl -p hello_res play-pause` while the app is open.

Install Flutter 3.38.8, Rust 1.85+ with Cargo, Clang, CMake, Make, Ninja, Python 3, pkg-config and the GTK 3 development libraries. Playback needs system libmpv (on Arch/CachyOS install `mpv`, on Ubuntu 24.04 install `libmpv2`). The file picker needs a working XDG Desktop Portal file chooser. The first build downloads the locked Rust dependencies and compiles mimalloc through `media_kit_libs_linux`. Check the Linux toolchain with `flutter doctor`, then run these commands from the project root.

```sh
flutter pub get
flutter run -d linux
```

To build a release preview, run `flutter build linux --release`. On x64, launch `build/linux/x64/release/bundle/hello_res` and keep the entire bundle together. To add a per-user application menu entry, install `desktop-file-utils` and run `build/linux/x64/release/bundle/install-launcher.sh`. The launcher points to that bundle, so rerun the script if you move it. To test waveform decoding separately, run `cargo test --locked --manifest-path linux/rust/Cargo.toml`.

### Linux packages

Build the x86-64 release from the repository root, then select one or more package formats. The script uses the version and build number in `pubspec.yaml` and writes packages and `SHA256SUMS` to `build/linux/dist/`.

```sh
flutter pub get --enforce-lockfile
flutter build linux --release
bash tool/linux/package.sh tar deb appimage flatpak
# On Arch or CachyOS, as a regular user
bash tool/linux/package.sh arch
(cd build/linux/dist && sha256sum --check SHA256SUMS)
```

| Target | Extra build tools | Using the package |
|---|---|---|
| `tar` | GNU tar, gzip, desktop-file-utils | Extract the archive and run `hello-res/hello_res`. Keep the folder together. Requires GTK 3, OpenGL ES 2 and libmpv. |
| `deb` | dpkg-deb with zstd support | Install with `sudo apt install ./hello-res_*_amd64.deb` on Ubuntu 24.04 or compatible systems. |
| `arch` | makepkg, fakeroot, bsdtar, zstd | Install with `sudo pacman -U ./hello-res-bin-*.pkg.tar.zst`. The generated PKGBUILD uses the adjacent tarball and its SHA-256 digest. |
| `appimage` | squashfs-tools | Make the AppImage executable and launch it. Set `APPIMAGE_EXTRACT_AND_RUN=1` if FUSE is unavailable. Requires GTK 3, OpenGL ES 2 and PulseAudio or PipeWire-Pulse. |
| `flatpak` | Flatpak | Install with `flatpak install --user --bundle ./hello-res-*.flatpak` and run `flatpak run dev.swar.hello_res`. Uses GNOME Platform 51 from Flathub. |

Run the installation commands from the output directory. All formats use the desktop portal for file selection. Flatpak grants read access to the Music directory. Select a folder through the picker to include its artwork and lyrics when music lives elsewhere. Network access supports the optional lyric and artist lookups.

The AppImage and Flatpak share a local-file build of libmpv with FFmpeg. Building these formats also requires curl, GCC/G++, Meson 1.3+, Python with Jinja2, and development headers for PulseAudio, FriBidi, HarfBuzz, FreeType, Fontconfig and Vulkan. [The build script](tool/linux/build-audio.sh) pins source archives and includes dependency licenses in the packages. Downloads are verified and cached under `build/linux/downloads`. Use `JOBS=4` to limit parallel builds. Build on the oldest distribution you target because native binaries can require the build host's glibc version.

[Linux CI](.github/workflows/linux.yml) runs analysis, Flutter and Rust tests, builds the release and packages on Ubuntu, checks hashes and exercises AppImage playback and shutdown with a virtual audio sink. The Arch package is built locally. CI uploads build artifacts without publishing releases.

See the [Linux dependency review](linux/THIRD_PARTY.md) for included notices and redistribution checks. [Android and Windows CI](.github/workflows/platforms.yml) builds both existing targets. To benchmark a desktop library import, run `flutter test test/desktop_library_test.dart --dart-define=LIBRARY_SIZE=10000`. The test generates temporary WAV files and reports timing and test-process memory for import, save, reload and duplicate detection.

### Desktop playback check

The smoke test mutes its own player and writes `playback-check.log` in the working directory. It checks the demo playlist, playback controls, queue edits and resume. Linux also checks automatic transitions, repeat and recovery after file errors. Pass optional local audio paths as arguments to test more formats. Run it in a desktop session with an audio output.

```sh
flutter build linux --debug -t tool/desktop_smoke.dart
build/linux/x64/debug/bundle/hello_res
flutter build linux --debug -t lib/main.dart
```

On Windows, build with `flutter build windows --debug -t tool/windows_smoke.dart` and run the debug EXE from its Debug directory. Rebuild with `-t lib/main.dart` to restore the app.

### Android website release

The default Android build uses the developer preview ID `dev.swar.hello_res` and the local debug key. Existing preview installations can keep receiving test builds through `flutter run --release`.

For the signed website download, run the following from the project root on the release machine with PowerShell 7, Java 17, Flutter and Android SDK Build Tools 36.1.0 installed.

```powershell
pwsh -File .\tool\build_public_apk.ps1
```

The script reads the version in `pubspec.yaml`, builds `dev.swar.hellores` using `--dart-define=HELLO_RES_PUBLIC=true`, checks the Android manifest and alignment, signs the APK and verifies its signing certificate. Distribute only the versioned APK in `build/public/`. The intermediate Flutter APK is unsigned. Increase the version and build number for updates.

The dedicated release key and Windows DPAPI-encrypted password are under `$HOME\.android\hello-res-release`. Future app updates require the same private key. DPAPI ties the password to this Windows user profile. Keep a secure, independently recoverable backup of the keystore and password before replacing that profile. Keep both outside the project.

## Content

The three bundled instrumentals are original short compositions. See [the renderer](tool/demo/render.py) and [the artwork prompts](tool/artwork.md). Font license files are under [assets/fonts](assets/fonts). Imported formats depend on the codecs available on the device. This version does not claim bit-perfect or exclusive-mode playback. It has no streaming service, cloud sync or store publication.
