#!/usr/bin/env bash
# Build a .deb for wayland-wallpaperengine (linux-wallpaperengine + wwe + GNOME extension).
#
# Usage: packaging/build-deb.sh [output-dir]
#
# Inputs (override via env):
#   ENGINE_DIR  installed linux-wallpaperengine prefix  (default ~/.local/opt/linux-wallpaperengine)
#   WWE_SRC     wayland-wallpaperengine checkout        (default ~/.local/share/wayland-wallpaperengine/src)
#   WWE_VERSION wwe version                             (default 0.4.0)
#   ENGINE_REF  upstream linux-wallpaperengine commit   (default b016d7d1fdcf4e5fd2f9c9fa420a8aaa07fee02d)
set -euo pipefail

HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
REPO_DIR="$(dirname "$HERE")"
OUT_DIR="${1:-$REPO_DIR/dist}"
ENGINE_DIR="${ENGINE_DIR:-$HOME/.local/opt/linux-wallpaperengine}"
WWE_SRC="${WWE_SRC:-$HOME/.local/share/wayland-wallpaperengine/src}"
WWE_VERSION="${WWE_VERSION:-0.4.0}"
ENGINE_REF="${ENGINE_REF:-b016d7d1fdcf4e5fd2f9c9fa420a8aaa07fee02d}"
DEB_REV="${DEB_REV:-2}"
ENGINE_SHORT="${ENGINE_REF:0:8}"
PKG="wayland-wallpaperengine"
VERSION="${WWE_VERSION}+eng.${ENGINE_SHORT}-${DEB_REV}"
ARCH="amd64"
UUID="wayland-wallpaperengine@bhuwanjoshi-01.github.io"

[[ -x "$ENGINE_DIR/linux-wallpaperengine" ]] || { echo "engine not found in $ENGINE_DIR (build it first)" >&2; exit 1; }
[[ -f "$WWE_SRC/bin/wwe" ]] || { echo "wwe checkout not found in $WWE_SRC" >&2; exit 1; }
[[ -d "$WWE_SRC/extension/$UUID" ]] || { echo "extension not found in $WWE_SRC/extension/$UUID" >&2; exit 1; }

STAGE="$(mktemp -d /tmp/wwe-deb-stage.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT

echo "==> staging files"
install -d "$STAGE/DEBIAN" \
  "$STAGE/opt" \
  "$STAGE/usr/bin" \
  "$STAGE/usr/lib/systemd/user/graphical-session.target.wants" \
  "$STAGE/usr/share/gnome-shell/extensions" \
  "$STAGE/usr/share/doc/$PKG"

# engine (CEF, resources, locales, bundled libs) -> /opt/linux-wallpaperengine
cp -a "$ENGINE_DIR" "$STAGE/opt/linux-wallpaperengine"
ln -s /opt/linux-wallpaperengine/linux-wallpaperengine "$STAGE/usr/bin/linux-wallpaperengine"

# wwe CLI -> /usr/bin/wwe
install -m 0755 "$WWE_SRC/bin/wwe" "$STAGE/usr/bin/wwe"

# Distro fix: `gnome-extensions info` is localised (zh_CN prints "状态:" instead of
# "State:"), which makes wwe's gnome_extension_state() regex miss the state and
# report the extension as unknown / not enabled. Force the C locale for that call.
python3 - "$STAGE/usr/bin/wwe" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = 'r = subprocess.run(["gnome-extensions", "info", EXTENSION_UUID], capture_output=True, text=True)'
new = ('r = subprocess.run(["gnome-extensions", "info", EXTENSION_UUID], capture_output=True, text=True,\n'
       '                           env={**os.environ, "LC_ALL": "C"})')
if old in s:
    p.write_text(s.replace(old, new, 1))
    print("patched wwe: gnome-extensions info forced to LC_ALL=C")
elif new in s:
    print("wwe already patched")
else:
    sys.exit("wwe patch target not found (upstream changed?)")
PY

# GNOME Shell extension -> /usr/share/gnome-shell/extensions/<uuid>
cp -a "$WWE_SRC/extension/$UUID" "$STAGE/usr/share/gnome-shell/extensions/$UUID"

# systemd user unit (system-wide) + enable link for graphical sessions
install -m 0644 "$HERE/wwe.service" "$STAGE/usr/lib/systemd/user/wwe.service"
ln -s ../wwe.service "$STAGE/usr/lib/systemd/user/graphical-session.target.wants/wwe.service"

# documentation
install -m 0644 "$HERE/copyright" "$STAGE/usr/share/doc/$PKG/copyright"
[[ -f "$REPO_DIR/LICENSE" ]] && install -m 0644 "$REPO_DIR/LICENSE" "$STAGE/usr/share/doc/$PKG/LICENSE"
{
  cat <<EOF
$PKG ($VERSION) unstable; urgency=medium

  * Rebuild: force LC_ALL=C when wwe calls \`gnome-extensions info\`, so the
    extension state is parsed correctly on non-English locales (zh_CN printed
    "状态:" and wwe reported the extension as unknown / not enabled).

 -- ziyue67 <191139726+ziyue67@users.noreply.github.com>  $(date -R)

$PKG ($WWE_VERSION+eng.${ENGINE_SHORT}-1) unstable; urgency=medium

  * Initial packaging: wwe $WWE_VERSION, linux-wallpaperengine $ENGINE_SHORT
    (patched with the wwe Wayland app-id and external control socket patches),
    GNOME Shell extension $UUID and the wwe systemd user unit.

 -- ziyue67 <191139726+ziyue67@users.noreply.github.com>  $(date -R)

EOF
} | gzip -9n > "$STAGE/usr/share/doc/$PKG/changelog.Debian.gz"
chmod 0644 "$STAGE/usr/share/doc/$PKG/changelog.Debian.gz"

# maintainer scripts
cat > "$STAGE/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = "configure" ]; then
  if [ -z "$DPKG_ROOT" ]; then
    cat <<'MSG'
wayland-wallpaperengine installed.

  * Log out and back in once so GNOME Shell can load the desktop-background extension
    (or run `gnome-extensions enable wayland-wallpaperengine@bhuwanjoshi-01.github.io`,
    though a fresh session is the reliable way on GNOME Wayland).
  * Then: `wwe list`, `wwe set <workshop-id>`, or use the wallpaper icon in the top bar.
  * The wwe systemd user service starts automatically with graphical-session.target.
MSG
  fi
fi
exit 0
EOF
chmod 0755 "$STAGE/DEBIAN/postinst"

# md5sums
( cd "$STAGE" && find . -path ./DEBIAN -prune -o -type f -print0 | sort -z | xargs -0 md5sum | sed 's|  \./|  |' ) > "$STAGE/DEBIAN/md5sums"
chmod 0644 "$STAGE/DEBIAN/md5sums"

# installed size (KiB)
INSTALLED_SIZE="$(du -sk --exclude=DEBIAN "$STAGE" | cut -f1)"

cat > "$STAGE/DEBIAN/control" <<EOF
Package: $PKG
Version: $VERSION
Section: graphics
Priority: optional
Architecture: $ARCH
Maintainer: ziyue67 <191139726+ziyue67@users.noreply.github.com>
Installed-Size: $INSTALLED_SIZE
Depends: python3, python3-gi, mpv, zenity, dconf-cli, libglib2.0-bin, libasound2t64, libatk-bridge2.0-0t64, libatk1.0-0t64, libatspi2.0-0t64, libavcodec62, libavformat62, libavutil60, libc6, libcairo2, libcups2t64, libdbus-1-3, libegl1, libexpat1, libfreetype6, libgbm1, libgcc-s1, libgl1, libglew2.2, libglfw3, libglib2.0-0t64, liblz4-1, libmpv2, libnspr4, libnss3, libpango-1.0-0, libpng16-16t64, libpulse0, libsdl2-classic, libstdc++6, libswresample6, libudev1, libwayland-client0, libwayland-cursor0, libwayland-egl1, libx11-6, libxcb1, libxcomposite1, libxdamage1, libxext6, libxfixes3, libxkbcommon0, libxrandr2
Recommends: gnome-shell
Homepage: https://github.com/BhuwanJoshi-01/wayland-wallpaperengine
Description: Wayland wallpaper renderer with Wallpaper Engine workshop support
 Runs Steam Wallpaper Engine workshop items (scene, web, video) and plain
 video files as live wallpapers on Wayland. On GNOME, a Shell extension paints
 the renderer window as the desktop background (mouse interaction,
 desktop-only audio, automatic pausing); on wlr-layer-shell compositors
 (KDE Plasma, Hyprland, Sway, niri, ...) the engine draws on the background
 layer directly.
 .
 This package contains the patched linux-wallpaperengine binary with its
 bundled CEF runtime, the wwe control CLI, the GNOME Shell extension and the
 wwe systemd user service.
 .
 Steam with Wallpaper Engine (and subscribed workshop items) is still
 required for workshop wallpapers; plain video files work without it.
EOF

mkdir -p "$OUT_DIR"
DEB="$OUT_DIR/${PKG}_${VERSION}_${ARCH}.deb"
echo "==> building $DEB"
dpkg-deb --root-owner-group -Zxz --build "$STAGE" "$DEB" >/dev/null
( cd "$OUT_DIR" && sha256sum "$(basename "$DEB")" > "$(basename "$DEB").sha256" )
ls -lh "$DEB"
