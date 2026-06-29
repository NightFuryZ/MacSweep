# MacSweep

MacSweep is a personal macOS 15 menu bar utility for manually scanning and cleaning caches, application resources, orphaned data, developer resources, and Trash.

## Build

```bash
swift test
Scripts/build-app.sh
Scripts/create-dmg.sh
Scripts/verify-release.sh
```

## Install

Mount `dist/MacSweep.dmg`, drag MacSweep into Applications, and open it. The personal build uses ad-hoc signing and is not notarized.

## Permissions

Some Library folders require Full Disk Access. MacSweep reports blocked categories and links to System Settings; it never installs a privileged helper or converts a permission failure into an elevated shell command.

## Safety

- Safe resources are reproducible caches and old logs. They may be selected by default and are permanently deleted after confirmation.
- Review resources include apps, exact bundle-ID leftovers, archives, and support data. They are moved to Trash and are never selected by default.
- Risky resources include VM/container data, ambiguous ownership, running-app data, and Trash. They require separate acknowledgement.

Supported scanners cover explicit browser and app caches, diagnostic logs, old grouped installers, Xcode DerivedData and archives, npm, SwiftPM, CocoaPods, Gradle, Go, Homebrew downloads, Docker Desktop, OrbStack, installed apps, exact bundle-ID orphans, and Trash.

## Recovery and Receipts

Restore apps and support data from Trash while present. Permanently deleted caches cannot be restored. Cleanup receipts are stored at `~/Library/Application Support/MacSweep/Receipts` and contain paths, actions, timestamps, byte estimates, outcomes, and structured errors, never file contents.

## Limitations

Scans and cleanup are manual. MacSweep does not force-quit apps, automatically empty Trash, bypass macOS permissions, or guarantee rollback.
