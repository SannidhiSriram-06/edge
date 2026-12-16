#!/bin/sh
# Wraps the built app in dist/Edge-<version>-arm64.dmg.
set -eu
cd "$(dirname "$0")"
version=$(cat VERSION)
dmg="dist/Edge-$version-arm64.dmg"
stage=$(mktemp -d)
cp -Rc "dist/Edge.app" "$stage/"
ln -s /Applications "$stage/Applications"
rm -f "$dmg"
hdiutil create -volname "Edge $version" -srcfolder "$stage" -format ULFO -quiet "$dmg"
rm -rf "$stage"
echo "Packaged $(pwd)/$dmg"
