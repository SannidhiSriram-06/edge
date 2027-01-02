#!/bin/sh
# Builds release/Edge Native.app: the Swift interface with the service and engine from release/Edge.app.
# Run `bun run build:edge` first.
set -eu
cd "$(dirname "$0")"
source_app=../release/Edge.app/Contents/Resources
app="../release/Edge Native.app"
[ -x "$source_app/edge-service" ] || { echo "Run 'bun run build:edge' first." >&2; exit 1; }
swift build -c release
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/EdgeMac "$app/Contents/MacOS/Edge"
strip -S -x "$app/Contents/MacOS/Edge"
cp Resources/*.woff2 "$app/Contents/Resources/"
for item in edge edge-service edge-command edge-extract desktop-host.node engine electron.icns Magnitude-LICENSE.txt; do
  ditto "$source_app/$item" "$app/Contents/Resources/$item"
done
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>Edge</string>
  <key>CFBundleIdentifier</key><string>dev.edge.native</string>
  <key>CFBundleName</key><string>Edge</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleIconFile</key><string>electron.icns</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PLIST
codesign --force --sign - "$app"
du -sh "$app"
