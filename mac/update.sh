#!/bin/sh
# Updates Edge to the latest GitHub release:
#   curl -fsSL https://raw.githubusercontent.com/SannidhiSriram-06/edge/main/mac/update.sh | sh
# Models and chats live in ~/.magnitude and are not touched.
# EDGE_APP and EDGE_RELEASE_URL name another app and release description (used to test this script).
set -eu

app="${EDGE_APP:-/Applications/Edge.app}"
release="${EDGE_RELEASE_URL:-https://api.github.com/repos/SannidhiSriram-06/edge/releases/latest}"

fail() { echo "Edge update: $*" >&2; exit 1; }

[ "$(uname -sm)" = "Darwin arm64" ] || fail "Edge runs on Apple silicon Macs only."
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || fail "Edge needs macOS 15 or later."

work=$(mktemp -d)
staged="$app.new"
cleanup() {
  [ -d "$work/volume" ] && hdiutil detach -quiet "$work/volume" 2>/dev/null || true
  rm -rf "$work" "$staged"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

curl -fsSL "$release" -o "$work/release.json" || fail "could not reach GitHub."
field() { plutil -extract "$1" raw -o - "$work/release.json" 2>/dev/null; }

latest=$(field tag_name) || fail "GitHub's answer has no release."
latest=${latest#v}
current=$(defaults read "$app/Contents/Info" CFBundleShortVersionString 2>/dev/null || echo none)
if [ "$current" = "$latest" ]; then
  echo "Edge $current is already the latest version."
  exit 0
fi

name="Edge-$latest-arm64.dmg"
index=0
while found=$(field "assets.$index.name"); do
  [ "$found" = "$name" ] && break
  index=$((index + 1))
done
[ "${found:-}" = "$name" ] || fail "release $latest has no $name."
url=$(field "assets.$index.browser_download_url")
digest=$(field "assets.$index.digest") || fail "release $latest publishes no checksum for $name."

echo "Updating Edge $current to $latest..."
curl -fL --progress-bar "$url" -o "$work/$name" || fail "the download failed."
[ "sha256:$(shasum -a 256 "$work/$name" | cut -d' ' -f1)" = "$digest" ] ||
  fail "the download does not match the release's checksum."

hdiutil attach -quiet -nobrowse -readonly -mountpoint "$work/volume" "$work/$name" || fail "could not open the disk image."
rm -rf "$staged"
cp -R "$work/volume/Edge.app" "$staged" || fail "could not copy the new app next to $app."
codesign --verify --deep "$staged" || fail "the new app's signature is broken."

# Quit Edge, and the service it started, before replacing them.
running=
if pgrep -f "^$app/Contents/" >/dev/null; then
  running=1
  osascript -e "tell application \"$app\" to quit"
  for _ in $(seq 30); do
    pgrep -f "^$app/Contents/" >/dev/null || break
    sleep 1
  done
  pgrep -f "^$app/Contents/" >/dev/null && fail "Edge did not quit. Quit it and run this again."
fi

# Keep the old app until the new one is in its place.
if [ -d "$app" ]; then mv "$app" "$work/previous.app"; fi
if ! mv "$staged" "$app"; then
  [ -d "$work/previous.app" ] && mv "$work/previous.app" "$app"
  fail "could not install the new app; the old one is unchanged."
fi

echo "Edge $latest is installed."
[ -z "$running" ] || open "$app"
