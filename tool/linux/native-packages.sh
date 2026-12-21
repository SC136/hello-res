#!/usr/bin/env bash
# Repackage the system-libmpv archive without rebuilding Flutter or Rust.
set -euo pipefail

if [[ $# != 4 || ! $1 =~ ^(deb|arch)$ || ! $4 =~ ^[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+$ ]]; then
  echo "Usage: $0 deb|arch ARCHIVE OUTPUT_DIR VERSION+BUILD" >&2
  exit 2
fi

archive=$(realpath -e "$2")
mkdir -p "$3"
out=$(realpath "$3")
version=$4
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
umask 022

if [[ $1 == deb ]]; then
  root="$work/hello-res"
  mkdir -p "$root"/{DEBIAN,usr/bin,usr/lib}
  tar -xzf "$archive" -C "$work" hello-res/{hello_res,data,lib,share}
  mkdir "$root/usr/lib/hello-res"
  mv "$root"/{hello_res,data,lib} "$root/usr/lib/hello-res/"
  mv "$root/share" "$root/usr/"
  # The GTK runner looks for its window icon relative to the Flutter bundle.
  ln -s ../../share "$root/usr/lib/hello-res/share"
  ln -s ../lib/hello-res/hello_res "$root/usr/bin/hello_res"
  cat > "$root/DEBIAN/control" <<EOF
Package: hello-res
Version: $version
Architecture: amd64
Section: sound
Priority: optional
Maintainer: Hello Res local build <noreply@localhost>
Homepage: https://github.com/SC136/hello-res
Installed-Size: $(du -sk "$root/usr" | cut -f1)
Depends: libc6 (>= 2.34), libstdc++6, libegl1, libgl1, libgles2, libgtk-3-0t64 | libgtk-3-0, libmpv2, xdg-desktop-portal
Description: Offline music player with synced lyrics and listening history
EOF
  dpkg-deb -Zzstd --root-owner-group --build "$root" "$out"
else
  # Keep the recipe next to the original archive for offline makepkg builds.
  name="hello-res-$version-linux-x86_64.tar.gz"
  if [[ ! "$archive" -ef "$out/$name" ]]; then
    cp "$archive" "$out/$name"
  fi
  cd "$work"
  cat > PKGBUILD <<EOF
pkgname=hello-res-bin
pkgver=${version/+/.}
pkgrel=1
source=('$name')
sha256sums=('$(sha256sum < "$out/$name" | cut -d' ' -f1)')
EOF
  cat >> PKGBUILD <<'EOF'
pkgdesc='Offline music player with synced lyrics and listening history'
arch=('x86_64')
url='https://github.com/SC136/hello-res'
depends=('gtk3' 'libglvnd' 'mpv' 'xdg-desktop-portal')
provides=('hello-res')
conflicts=('hello-res')
options=('!strip' '!debug')

package() {
  cd "$srcdir/hello-res"
  install -d "$pkgdir/usr/bin" "$pkgdir/usr/lib/hello-res"
  cp -R hello_res data lib "$pkgdir/usr/lib/hello-res/"
  cp -R share "$pkgdir/usr/"
  ln -s ../../share "$pkgdir/usr/lib/hello-res/share"
  ln -s ../lib/hello-res/hello_res "$pkgdir/usr/bin/hello_res"
}
EOF
  # The build only copies prebuilt files. Check runtime dependencies at install.
  SRCDEST="$out" PKGDEST="$out" PKGEXT=.pkg.tar.zst makepkg --nodeps --force
  cp PKGBUILD "$out/"
fi
