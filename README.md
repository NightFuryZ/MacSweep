# MacSweep

MacSweep is a personal macOS 15 menu bar utility for manually scanning and cleaning caches, application resources, orphaned data, developer resources, and Trash on one Mac.

It ships as a native `.app` inside a mountable `.dmg`, with ad-hoc signing for personal use.

## What It Does

- Scan reclaimable resources from explicit, allowlisted locations.
- Separate safe, review, and risky cleanup candidates.
- Show a compact menu bar summary plus a sidebar-and-table detail window.
- Cancel a running scan.
- Keep cleanup receipts locally for later review.

## Build

```bash
swift test
Scripts/build-app.sh
Scripts/create-dmg.sh
Scripts/verify-release.sh
```

## Run

Open `dist/MacSweep.dmg`, drag MacSweep into `Applications`, and launch it.

## Install

Mount `dist/MacSweep.dmg`, drag MacSweep into Applications, and open it. The personal build uses ad-hoc signing and is not notarized.

## Permissions

Some Library folders require Full Disk Access. MacSweep reports blocked categories and links to System Settings; it never installs a privileged helper or converts a permission failure into an elevated shell command.

## Safety

- Safe resources are reproducible caches and old logs. They may be selected by default and are permanently deleted after confirmation.
- Review resources include apps, exact bundle-ID leftovers, archives, and support data. They are moved to Trash and are never selected by default.
- Risky resources include VM/container data, ambiguous ownership, running-app data, and Trash. They require separate acknowledgement.
- Cleanup always rechecks the file fingerprint and path guard immediately before mutation.
- Running app data is rechecked at execution time so stale scan results do not remove a resource that came back to life.

Supported scanners cover explicit browser and app caches, diagnostic logs, old grouped installers, Xcode DerivedData and archives, npm, SwiftPM, CocoaPods, Gradle, Go, Homebrew downloads, Docker Desktop, OrbStack, installed apps, exact bundle-ID orphans, and Trash.

## Recovery and Receipts

Restore apps and support data from Trash while present. Permanently deleted caches cannot be restored. Cleanup receipts are stored at `~/Library/Application Support/MacSweep/Receipts` and contain paths, actions, timestamps, byte estimates, outcomes, and structured errors, never file contents.

## Performance

The app is designed to stay lightweight when idle. Scan work is bounded, cancellable, and runs at utility priority; the heavier work is disk enumeration during active scans.

## Limitations

Scans and cleanup are manual. MacSweep does not force-quit apps, automatically empty Trash, bypass macOS permissions, or guarantee rollback.

## Development Notes

This repository is currently in a solid personal-MVP state. The core workflow is already in place:

- scan selected resource families
- classify candidates into safe, review, and risky groups
- inspect paths and evidence before cleanup
- confirm destructive actions explicitly
- revalidate file identity before mutation
- store local cleanup receipts

Recommended next development areas:

- widen resource discovery beyond the current allowlisted scanners
- improve orphan detection for more vendor and app patterns
- add richer restore / undo guidance for Trash-based cleanup
- expand permission diagnostics for Full Disk Access and blocked folders
- add better filtering, search, and sorting controls in the detail window
- consider custom allowlists or exclusions for personal use
- keep the menu bar summary lightweight and the detailed window as the main control surface

If you continue this project later, treat the current design as "manual, local-first, safety-first" rather than a one-click auto-cleaner.
