# Linux dependency review

Scope covers the Linux changes to Hello Res 0.7.0+23. The dependency versions come from [pubspec.lock](../pubspec.lock), [Cargo.lock](rust/Cargo.lock) and the [packaging scripts](../tool/linux/). Recheck the corresponding license files when updating them.

## Every Linux build

Flutter includes the following package notices in `data/flutter_assets/NOTICES.Z`. The list includes packages promoted from transitive to direct dependencies.

| License | Dart packages |
|---|---|
| MIT | archive, image, just_audio_platform_interface, media_kit, media_kit_libs_linux, posix, safe_local_storage, synchronized, universal_platform, uri_parser |
| BSD-3-Clause | ffi |
| MPL-2.0 | [dbus 0.7.15](https://pub.dev/packages/dbus/versions/0.7.15) |

The four font notices ship in `data/flutter_assets/assets/fonts/*-OFL.txt`. The Linux runner also links [mimalloc 2.1.2](https://github.com/microsoft/mimalloc/tree/v2.1.2) (MIT) through the media_kit Linux plugin.

The Rust waveform library uses [Symphonia 0.6.1](https://crates.io/crates/symphonia/0.6.1) and [symphonia-opus 0.1.3](https://crates.io/crates/symphonia-opus/0.1.3) (MPL-2.0). All other crates in the lockfile offer MIT terms. The build dependency `unicode-ident` also specifies Unicode-3.0. This inventory includes build dependencies even when their code does not ship.

[The collector](../tool/linux/collect-licenses.py) uses Python 3 and offline Cargo metadata to include the exact crate and mimalloc license texts in `share/licenses/hello-res/native-notices.txt`.

## Audio and packaging

The tarball, Debian and Arch packages load system libmpv. AppImage and Flatpak bundle shared libraries built by [build-audio.sh](../tool/linux/build-audio.sh). Their license files ship under `share/licenses/hello-res-audio/`.

| Component | License and build detail |
|---|---|
| FFmpeg 8.1.4 | LGPL-2.1-or-later. The build disables GPL, nonfree and version 3 components. |
| mpv 0.41.0 | LGPL-2.1-or-later configuration with `-Dgpl=false`. Check the file exclusions in upstream `Copyright` and the linked libraries on each update. |
| libplacebo 7.351.0 | LGPL-2.1-or-later |
| libass 0.17.4 | ISC |
| fast_float 7.0.0 | MIT option |

The [AppImage runtime](https://github.com/AppImage/type2-runtime/tree/20251108) is a separate prebuilt executable. Run the AppImage with `--appimage-help` to see the runtime's references for musl, libfuse, squashfuse, libzstd and zlib.

## Before publishing binaries

- Confirm the project's distribution terms with the maintainer. The repository has no top-level application license. The vendored package and font licenses cover their respective components.
- Make exact sources and build instructions available for the MPL and LGPL components, including changes. Keep the pinned input archives with the release and review the AppImage runtime's bundled components separately.
