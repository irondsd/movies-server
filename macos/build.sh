#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
stage=$(mktemp -d "$PWD/build/.stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Movies Server.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$stage/MoviesServer.iconset"
export MACOSX_DEPLOYMENT_TARGET=13.0
xcrun swiftc -O Sources/*.swift -o "$app/Contents/MacOS/MoviesServer"
xcrun swiftc Sources/Mark.swift Tools/Icon.swift -o "$stage/icon"
"$stage/icon" "$stage/MoviesServer.iconset"
iconutil -c icns "$stage/MoviesServer.iconset" -o "$app/Contents/Resources/MoviesServer.icns"
cp Resources/Info.plist "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
rm -rf "build/Movies Server.app"
mv "$app" build/
printf 'Built %s/build/Movies Server.app\n' "$PWD"
