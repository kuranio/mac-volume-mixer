#!/bin/sh
# Builds and signs build/Mac Volume Mixer.app. "./build.sh install" also copies it to /Applications and opens it.
set -eu
cd "$(dirname "$0")"
swift build -c release
APP="build/Mac Volume Mixer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/MacVolumeMixer "$APP/Contents/MacOS/MacVolumeMixer"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/en.lproj Resources/es.lproj "$APP/Contents/Resources/"
if [ ! -f build/AppIcon.icns ]; then
  swift tools/make_icon.swift build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# With a development certificate macOS remembers the audio permission between builds;
# without one the app is signed ad hoc and macOS may ask again after each build.
IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
codesign --force --options runtime --sign "${IDENTITY:--}" "$APP"
codesign --verify --strict "$APP"
if [ "${1:-}" = install ]; then
  pkill -TERM -f '^/Applications/Mac Volume Mixer.app/Contents/MacOS/MacVolumeMixer' || true
  sleep 1
  rm -rf "/Applications/Mac Volume Mixer.app"
  ditto "$APP" "/Applications/Mac Volume Mixer.app"
  open "/Applications/Mac Volume Mixer.app"
fi
echo "Done: $APP"
