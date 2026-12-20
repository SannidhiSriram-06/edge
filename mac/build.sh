#!/bin/sh
# Builds dist/Edge.app with the Command Line Tools (no Xcode needed). The app carries its own copy of the
# service and inference engine, taken from an existing Edge app: EDGE_RESOURCES, by default the installed one.
set -eu
cd "$(dirname "$0")"
version=$(cat VERSION)
engine="${EDGE_RESOURCES:-/Applications/Edge.app/Contents/Resources}"
[ -x "$engine/magnitude-service" ] || { echo "No Edge service in $engine; set EDGE_RESOURCES." >&2; exit 1; }
# Keep the builder's home folder out of the binary.
swift build -c release -Xswiftc -file-prefix-map -Xswiftc "$(cd .. && pwd)=."
rm -rf "dist/Edge.app"
app="dist/Edge.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
cp .build/release/EdgeMac "$app/MacOS/Edge"
strip -S "$app/MacOS/Edge"
for item in magnitude-service magnitude magnitude-command magnitude-extract desktop-host.node inference Magnitude-LICENSE.txt; do
  cp -Rc "$engine/$item" "$app/Resources/"
done
cp ../LICENSE ../NOTICE "$app/Resources/"
# The engine binaries were compiled with this machine's paths in them. Blank the home folder with a
# filler of the same length, then sign again, keeping each binary's entitlements.
find "$app/Resources" -type f -perm +111 | while read -r binary; do
  if LC_ALL=C grep -qF "$HOME" "$binary"; then
    HOME_PATH="$HOME" LC_ALL=C perl -pi -e '
      BEGIN { $from = $ENV{HOME_PATH}; $to = "/Users/" . ("_" x (length($from) - 7)) }
      s/\Q$from\E/$to/g' "$binary"
    codesign --force -s - --preserve-metadata=entitlements "$binary"
  fi
done
icon="$engine/AppIcon.icns"
[ -f "$icon" ] || icon="$engine/electron.icns"
cp "$icon" "$app/Resources/AppIcon.icns"
fonts=../node_modules
cp $fonts/@fontsource/instrument-serif/files/instrument-serif-latin-400-normal.woff2 \
   $fonts/@fontsource/instrument-serif/files/instrument-serif-latin-400-italic.woff2 \
   $fonts/@fontsource-variable/inter/files/inter-latin-wght-normal.woff2 \
   $fonts/@fontsource-variable/geist-mono/files/geist-mono-latin-wght-normal.woff2 "$app/Resources/"
cat > "$app/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Edge</string>
<key>CFBundleIdentifier</key><string>dev.edge.desktop</string>
<key>CFBundleName</key><string>Edge</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PLIST
codesign --force -s - "dist/Edge.app"
echo "Built $(pwd)/dist/Edge.app"
