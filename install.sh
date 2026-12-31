#!/usr/bin/env bash
# Download and install the latest wayland-wallpaperengine .deb from GitHub Releases.
set -euo pipefail

REPO="${WWE_DEB_REPO:-ziyue67/wayland-wallpaperengine-deb}"
API="https://api.github.com/repos/${REPO}/releases/latest"
# Optional download accelerator prefix for github.com URLs, e.g. GH_PROXY=https://gh-proxy.com/
GH_PROXY="${GH_PROXY:-}"

command -v curl >/dev/null || { echo "curl is required" >&2; exit 1; }

echo "==> querying latest release of ${REPO}"
deb_url="$(curl -fsSL "$API" \
  | grep -oE '"browser_download_url": *"[^"]+\.deb"' \
  | head -1 | sed -E 's/.*"(https[^"]+)"/\1/')"

if [ -z "$deb_url" ]; then
  echo "no .deb asset found in the latest release; download it manually from" >&2
  echo "  https://github.com/${REPO}/releases" >&2
  exit 1
fi

tmp="$(mktemp -d /tmp/wwe-deb.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
echo "==> downloading $(basename "$deb_url")"
curl -fL --retry 3 -o "$tmp/pkg.deb" "${GH_PROXY}${deb_url}"

echo "==> installing (sudo)"
sudo apt install -y "$tmp/pkg.deb"

cat <<'EOF'

Installed. Next steps:
  1. Log out and back in once so GNOME Shell loads the extension.
  2. Then run:  wwe doctor  /  wwe list  /  wwe set <workshop-id>
  (If your session's XDG_CURRENT_DESKTOP is not GNOME, run: wwe config backend=gnome)
EOF
