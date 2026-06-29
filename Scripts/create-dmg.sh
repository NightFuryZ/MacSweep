#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
STAGE="$ROOT/dist/dmg-root"
DMG="$ROOT/dist/MacSweep.dmg"

rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$ROOT/dist/MacSweep.app" "$STAGE/MacSweep.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname MacSweep -srcfolder "$STAGE" -ov -format UDZO "$DMG"
