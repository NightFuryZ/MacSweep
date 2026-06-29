#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
DMG="$ROOT/dist/MacSweep.dmg"
MOUNT="$(mktemp -d /tmp/macsweep-mount.XXXXXX)"

hdiutil attach "$DMG" -mountpoint "$MOUNT" -nobrowse
trap 'hdiutil detach "$MOUNT" >/dev/null 2>&1 || true; rmdir "$MOUNT" >/dev/null 2>&1 || true' EXIT

test -x "$MOUNT/MacSweep.app/Contents/MacOS/MacSweep"
plutil -lint "$MOUNT/MacSweep.app/Contents/Info.plist"
codesign --verify --deep --strict "$MOUNT/MacSweep.app"
test -L "$MOUNT/Applications"
