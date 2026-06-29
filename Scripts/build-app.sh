#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
BUILD="$ROOT/.build/release"
APP="$ROOT/dist/MacSweep.app"

cd "$ROOT"
swift build -c release
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BUILD/MacSweep" "$APP/Contents/MacOS/MacSweep"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
swift "$ROOT/Scripts/generate-icon.swift" "$APP/Contents/Resources/MacSweep.icns"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
