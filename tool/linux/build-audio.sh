#!/usr/bin/env bash
# Build the shared audio libraries used in the AppImage and Flatpak only.
set -euo pipefail
cd "$(dirname "$0")/../.."
source tool/linux/download.sh
root="$PWD/build/linux/audio"
cache="$PWD/build/linux/downloads"
prefix="$root/prefix"
jobs=${JOBS:-8}
export PKG_CONFIG_PATH="$prefix/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
mkdir -p "$cache" "$root"
cd "$root"

source_archive() {
  local archive="$cache/$2.tar.gz"
  download "$archive" "$3" "https://codeload.github.com/$1/tar.gz/refs/tags/$2"
  tar -xf "$archive"
}

source_archive FFmpeg/FFmpeg n8.1.4 accaca88bdcfa2ee534ab8fbd49c8d6ec204067f203e4113e02dc9c8cb8446b0
source_archive libass/libass 0.17.4 c287d180d93dc9c9021872574b618ac49027e84cc90e1289318b1ee68bb42251
source_archive fastfloat/fast_float v7.0.0 d2a08e722f461fe699ba61392cd29e6b23be013d0f56e50c7786d0954bffcb17
source_archive haasn/libplacebo v7.351.0 716954501d9b76e6906fddda66febc5886493d0673dd265ec1e6e52f4e5cd7c6
source_archive mpv-player/mpv v0.41.0 ee21092a5ee427353392360929dc64645c54479aefdb5babc5cfbb5fad626209

# Match LibraryIO's local audio formats. No network protocols or external codecs.
(
  mkdir -p ffmpeg-build
  cd ffmpeg-build
  ../FFmpeg-n8.1.4/configure --prefix="$prefix" --disable-static --enable-shared \
    --disable-x86asm --disable-network --disable-programs --disable-doc \
    --disable-debug --disable-avdevice --disable-autodetect --disable-everything \
    --enable-protocol=file,pipe,fd --enable-demuxer=aac,flac,matroska,mov,mp3,ogg,wav \
    --enable-decoder=aac,aac_fixed,alac,flac,mp3,mp3float,vorbis,opus,'pcm_*',adpcm_ms,adpcm_ima_wav \
    --enable-parser=aac,flac,mpegaudio,opus,vorbis \
    --enable-filter=abuffer,abuffersink,aformat,aresample,atempo,pan,volume,anull,asplit,atrim,format,scale,buffer,buffersink
  make -j"$jobs"
  make install
)

build_meson() {
  local src=$1
  shift
  meson setup --reconfigure "$src-build" "$src" --prefix="$prefix" --libdir=lib \
    --buildtype=release --default-library=shared --strip --wrap-mode=nodownload -Dauto_features=disabled "$@"
  meson compile -C "$src-build" -j "$jobs"
  meson install -C "$src-build"
}
build_meson libass-0.17.4 -Dfontconfig=enabled
build_meson libplacebo-7.351.0 -Ddemos=false -Dcpp_args="-I$root/fast_float-7.0.0/include"
build_meson mpv-0.41.0 -Dgpl=false -Dlibmpv=true -Dcplayer=false -Dlua=disabled -Dgl=disabled -Dpulse=enabled

licenses="$prefix/share/licenses/hello-res-audio"
mkdir -p "$licenses"
install -m644 FFmpeg-n8.1.4/COPYING.LGPLv2.1 "$licenses/FFmpeg.txt"
install -m644 libass-0.17.4/COPYING "$licenses/libass.txt"
install -m644 libplacebo-7.351.0/LICENSE "$licenses/libplacebo.txt"
install -m644 fast_float-7.0.0/LICENSE-MIT "$licenses/fast_float.txt"
install -m644 mpv-0.41.0/LICENSE.LGPL "$licenses/mpv.txt"
