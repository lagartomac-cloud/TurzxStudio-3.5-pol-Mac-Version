#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Releases
app="$(cat Build/latest)"
codesign --verify --deep --strict "$app"
tmp=$(mktemp -d /private/tmp/ts2pack.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/volume"
ditto --norsrc "$app" "$tmp/volume/Turzx Studio.app"
ln -s /Applications "$tmp/volume/Applications"
ditto -c -k --keepParent --norsrc "$app" "$tmp/app.zip"
mv "$tmp/app.zip" "Releases/Turzx-Studio-2.1.zip"
hdiutil makehybrid -hfs -hfs-volume-name "Turzx Studio 2.1" -o "$tmp/image.dmg" "$tmp/volume"
hdiutil convert "$tmp/image.dmg" -format UDZO -o "$tmp/final.dmg"
hdiutil verify "$tmp/final.dmg"
mv "$tmp/final.dmg" "Releases/Turzx-Studio-2.1.dmg"
cd Releases
shasum -a 256 Turzx-Studio-2.1.{dmg,zip} > SHA256.txt
shasum -a 256 -c SHA256.txt
