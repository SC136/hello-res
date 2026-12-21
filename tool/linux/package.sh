#!/usr/bin/env bash
# Package the existing Flutter x64 release without modifying its bundle.
set -euo pipefail
cd "$(dirname "$0")/../.."
source tool/linux/download.sh
root="$PWD/build/linux"
bundle="$root/x64/release/bundle"
dist="$root/dist"
audio="$root/audio/prefix"
id=dev.swar.hello_res
version=$(awk '/^version:/ {print $2}' pubspec.yaml)
name="hello-res-$version-linux-x86_64"
archive="$dist/$name.tar.gz"

[[ $# -gt 0 ]] || set -- tar
for target in "$@"; do
  case "$target" in
    tar|deb|arch|appimage|flatpak) ;;
    *) echo "Usage: $0 [tar] [deb] [arch] [appimage] [flatpak]" >&2; exit 2 ;;
  esac
done
if [[ $(uname -m) != x86_64 || ! -x "$bundle/hello_res" ||
      ! -f "$bundle/lib/libapp.so" || ! -f "$bundle/lib/libhello_res_waveform.so" ]]; then
  echo "Run flutter build linux --release on Linux x86_64 first." >&2
  exit 1
fi
desktop-file-validate "$bundle/share/applications/$id.desktop"
mkdir -p "$dist" "$root/downloads"
work=$(mktemp -d "$root/packaging.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT

make_archive() {
  if [[ ! -d "$work/hello-res" ]]; then
    cp -a "$bundle" "$work/hello-res"
    tar --owner=0 --group=0 -C "$work" -czf "$archive" hello-res
  fi
}

prepare_audio() {
  if [[ ! -f "$audio/lib/libmpv.so.2" || tool/linux/build-audio.sh -nt "$root/audio/.ready" ]]; then
    bash tool/linux/build-audio.sh
    touch "$root/audio/.ready"
  fi
  LD_LIBRARY_PATH="$audio/lib" python3 -c 'import ctypes; ctypes.CDLL("libmpv.so.2")'
}

make_appimage() {
  local app="$work/AppDir" runtime="$root/downloads/runtime-x86_64"
  local image="$dist/$name.AppImage"
  download "$runtime" 2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d \
    https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64
  mkdir -p "$app"
  cp -a "$bundle"/{data,lib,hello_res,share} "$app/"
  cp -a "$audio"/lib/*.so.* "$app/lib/"
  cp -a "$audio/share/licenses" "$app/share/"
  cp "$app/share/applications/$id.desktop" "$app/"
  cp "$app/share/icons/hicolor/192x192/apps/$id.png" "$app/"
  ln -s "$id.png" "$app/.DirIcon"
  cat > "$app/AppRun" <<'EOF'
#!/bin/sh
set -eu
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
export LD_LIBRARY_PATH="$dir/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export LIBMPV_LIBRARY_PATH="$dir/lib/libmpv.so.2"
exec "$dir/hello_res" "$@"
EOF
  chmod 755 "$app/AppRun"
  # A type 2 AppImage is a runtime followed by a SquashFS filesystem.
  mksquashfs "$app" "$work/image" -offset "$(stat -c %s "$runtime")" \
    -noappend -comp gzip -all-root -no-progress -processors "${JOBS:-4}"
  dd if="$runtime" of="$work/image" conv=notrunc status=none
  chmod 755 "$work/image"
  mv "$work/image" "$image"
  "$image" --appimage-offset
}

make_flatpak() {
  local stage="$work/flatpak" files="$work/flatpak/files"
  mkdir -p "$files/bin" "$files/lib/hello-res"
  cp -a "$bundle"/{data,lib,hello_res} "$files/lib/hello-res/"
  cp -a "$bundle/share" "$files/"
  ln -s ../../share "$files/lib/hello-res/share"
  ln -s ../lib/hello-res/hello_res "$files/bin/hello_res"
  cp -a "$audio"/lib/*.so.* "$files/lib/"
  cp -a "$audio/share/licenses" "$files/share/"
  cat > "$stage/metadata" <<EOF
[Application]
name=$id
runtime=org.gnome.Platform/x86_64/51
sdk=org.gnome.Sdk/x86_64/51
EOF
  flatpak build-finish --command=hello_res --share=ipc --share=network \
    --socket=wayland --socket=fallback-x11 --socket=pulseaudio --device=dri \
    --filesystem=xdg-music:ro --own-name=org.mpris.MediaPlayer2.hello_res \
    '--own-name=org.mpris.MediaPlayer2.hello_res.*' "$stage"
  flatpak build-export --no-update-summary "$work/repo" "$stage" stable
  flatpak build-bundle --runtime-repo=https://flathub.org/repo/flathub.flatpakrepo \
    "$work/repo" "$dist/$name.flatpak" "$id" stable
}

for target in "$@"; do
  case "$target" in
    tar) make_archive ;;
    deb|arch)
      make_archive
      bash tool/linux/native-packages.sh "$target" "$archive" "$dist" "$version"
      ;;
    appimage) prepare_audio; make_appimage ;;
    flatpak) prepare_audio; make_flatpak ;;
  esac
done
(cd "$dist" && find . -maxdepth 1 -type f ! -name SHA256SUMS -printf '%f\0' |
  sort -z | xargs -0 sha256sum > SHA256SUMS)
echo "Packages in $dist"
