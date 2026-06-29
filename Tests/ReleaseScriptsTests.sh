#!/bin/zsh
set -euo pipefail

for script in Scripts/build-app.sh Scripts/create-dmg.sh Scripts/verify-release.sh Scripts/check-coverage.sh; do
    test -x "$script" || { print -u2 "$script must be executable"; exit 1; }
    zsh -n "$script"
done

plutil -lint Resources/Info.plist
test "$(/usr/libexec/PlistBuddy -c 'Print :LSUIElement' Resources/Info.plist)" = "true"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Resources/Info.plist)" = "dev.macsweep.app"
