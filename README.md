# Hello Res

[Download for Android](https://hello-res-music.vercel.app/) · [Signed releases](https://github.com/SC136/hello-res/releases) · [Website source](https://github.com/SC136/hello-res-website) · [Build from source](#development)

Hello Res is an offline music player for Android and Windows, built with Flutter. Play your own files without an account, follow synced lyrics and explore your listening history.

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
- You can also choose audio files manually with **+** on Home. Android makes private copies of manually selected files so they survive picker cache cleanup. Windows supports files or a folder and plays from the original paths.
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
- Space toggles playback on Windows. Mouse dragging works on the horizontal shelves.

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

### Android website release

The default Android build uses the developer preview ID `dev.swar.hello_res` and the local debug key. Existing preview installations can keep receiving test builds through `flutter run --release`.

For the signed website download, run the following from the project root on the release machine with PowerShell 7, Java 17, Flutter and Android SDK Build Tools 36.1.0 installed.

```powershell
pwsh -File .\tool\build_public_apk.ps1
```

The script reads the version in `pubspec.yaml`, builds `dev.swar.hellores` using `--dart-define=HELLO_RES_PUBLIC=true`, checks the Android manifest and alignment, signs the APK and verifies its signing certificate. Distribute only the versioned APK in `build/public/`. The intermediate Flutter APK is unsigned. Increase the version and build number for updates.

The dedicated release key and Windows DPAPI-encrypted password are under `$HOME\.android\hello-res-release`. Future app updates require the same private key. DPAPI ties the password to this Windows user profile. Keep a secure, independently recoverable backup of the keystore and password before replacing that profile. Keep both outside the project.

The Windows decoder smoke test has a separate entry point. Run `flutter build windows --debug -t tool/windows_smoke.dart` and launch the debug EXE with the Debug directory as working directory. It mutes its own player, tests loading and seeking, writes `playback-check.log`, then exits. Build with `-t lib/main.dart` to restore the normal app.

## Content

The three bundled instrumentals are original short compositions. See [the renderer](tool/demo/render.py) and [the artwork prompts](tool/artwork.md). Font license files are under [assets/fonts](assets/fonts). Imported formats depend on the codecs available on the device. This version does not claim bit-perfect or exclusive-mode playback. It has no streaming service, cloud sync or store publication.
