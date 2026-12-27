#!/bin/sh
# Builds dist/Mac-Volume-Mixer.dmg, the download published in GitHub Releases (Apple silicon and Intel).
# Signed ad hoc: without a Developer ID, macOS blocks the first launch until the user allows it.
set -eu
cd "$(dirname "$0")/.."
swift build -c release --arch arm64 --arch x86_64 -Xswiftc -gnone
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/Mac Volume Mixer.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build dist
cp "$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/MacVolumeMixer" "$APP/Contents/MacOS/"
strip -S -x "$APP/Contents/MacOS/MacVolumeMixer"
cp Resources/Info.plist "$APP/Contents/"
cp -R Resources/en.lproj Resources/es.lproj "$APP/Contents/Resources/"
if [ ! -f build/AppIcon.icns ]; then
  swift tools/make_icon.swift build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/"
cp LICENSE.md NOTICE "$APP/Contents/Resources/"
codesign --force --options runtime --sign - "$APP"
codesign --verify --strict "$APP"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -ov -volname "Mac Volume Mixer" -srcfolder "$STAGE" -format UDZO dist/Mac-Volume-Mixer.dmg
echo "Done: dist/Mac-Volume-Mixer.dmg"
