#!/bin/sh
# Installs Edge on Linux, or updates it to the latest GitHub release:
#   curl -fsSL https://raw.githubusercontent.com/SannidhiSriram-06/edge/main/linux/install.sh | sh
# Models and chats live in ~/.magnitude and are not touched.
# EDGE_RELEASE_URL names another release description (used by install.test.sh).
set -eu

release="${EDGE_RELEASE_URL:-https://api.github.com/repos/SannidhiSriram-06/edge/releases/latest}"

fail() { echo "Edge install: $*" >&2; exit 1; }
installed() { dpkg-query -W -f '${Status}' "$1" 2>/dev/null | grep -q ' installed$'; }

[ "$(uname -s)" = Linux ] || fail "this script installs Edge on Linux only."
case "$(uname -m)" in
  x86_64) deb_arch=amd64 rpm_arch=x86_64 ;;
  aarch64 | arm64) deb_arch=arm64 rpm_arch=aarch64 ;;
  *) fail "Edge is built for x64 and arm64, not $(uname -m)." ;;
esac

if command -v apt-get >/dev/null 2>&1; then
  format=deb
  pattern="^edge-local_.*_$deb_arch\\.deb\$"
  if installed magnitude-desktop; then other=1; else other=; fi
  current=$(if installed edge-local; then dpkg-query -W -f '${Version}' edge-local; fi)
elif command -v dnf >/dev/null 2>&1; then
  format=rpm
  pattern="^edge-local-.*\\.$rpm_arch\\.rpm\$"
  if rpm -q magnitude-desktop >/dev/null 2>&1; then other=1; else other=; fi
  current=$(rpm -q --qf '%{VERSION}-%{RELEASE}' edge-local 2>/dev/null) || current=
else
  fail "Edge needs apt (Ubuntu, Debian) or dnf (Fedora)."
fi

[ -z "$other" ] ||
  fail "Magnitude is installed, and Edge cannot be installed beside it. Remove it first (the magnitude-desktop package); your models are kept."

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
trap 'exit 1' INT TERM
# apt reads the package as its own unprivileged user.
chmod 755 "$work"

curl -fsSL "$release" -o "$work/release.json" || fail "could not reach GitHub."

# GitHub lists each asset's name, then its digest, then its download address.
found=$(awk -v pattern="$pattern" '
  function value(line) { sub(/^[^:]*: *"/, "", line); sub(/",? *$/, "", line); return line }
  /^ *"name":/ { name = value($0); digest = "" }
  /^ *"digest":/ { digest = value($0) }
  /^ *"browser_download_url":/ && name ~ pattern { print name, value($0), digest; exit }
' "$work/release.json")
[ -n "$found" ] || fail "the latest release has no .$format package for this computer."
read -r name url digest <<FOUND
$found
FOUND
case "$digest" in sha256:*) ;; *) fail "the release publishes no checksum for $name." ;; esac

case "$format" in
  deb) latest=${name#edge-local_} latest=${latest%_*} ;;
  rpm) latest=${name#edge-local-} latest=${latest%."$rpm_arch".rpm} ;;
esac
if [ "$current" = "$latest" ]; then
  echo "Edge $current is already the latest version."
  exit 0
fi

echo "Installing Edge $latest..."
curl -fL --progress-bar "$url" -o "$work/$name" || fail "the download failed."
[ "sha256:$(sha256sum "$work/$name" | cut -d' ' -f1)" = "$digest" ] ||
  fail "the download does not match the release's checksum."

sudo=
[ "$(id -u)" = 0 ] || sudo=sudo
case "$format" in
  deb) $sudo apt-get install -y "$work/$name" ;;
  rpm) $sudo dnf install -y "$work/$name" ;;
esac || fail "the package manager could not install $name."

echo "Edge $latest is installed. Start it from your applications menu, or run: edge-local"
