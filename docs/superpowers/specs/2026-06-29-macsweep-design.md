# MacSweep Design

**Date:** 2026-06-29
**Status:** Approved for implementation planning
**Target:** Personal macOS utility distributed as a DMG

## Summary

MacSweep is a native menu bar utility for manually scanning and cleaning reclaimable resources on one Mac. It combines a compact menu bar summary with a detailed sidebar-and-table window. It handles routine caches, application uninstall resources, orphaned application data, and developer resources while separating safe cleanup from actions that can remove user data.

MacSweep is local-first. It has no account, cloud service, analytics, telemetry, or network dependency.

## Goals

- Scan common reclaimable resources and report their actual on-disk size.
- Group results into system junk, applications, orphaned resources, developer resources, and Trash.
- Classify every result as safe, review, or risky.
- Permanently delete only reproducible cache and log resources that the user selected.
- Move applications and user data to Trash so they remain recoverable.
- Detect installed application resources and high-confidence orphaned resources.
- Explain why each result was found and why it received its risk level.
- Continue independent cleanup operations when one item fails.
- Produce a local receipt for every cleanup operation.
- Build a native `.app` and distribute it in a mountable `.dmg`.

## Non-Goals

- Scheduled scans or automatic cleanup.
- Mac App Store distribution or sandbox compatibility.
- Remote administration, sync, telemetry, or update services.
- Force-quitting applications.
- Bypassing macOS permissions or installing a privileged helper in the MVP.
- Registry-style heuristics that delete resources based only on a partial name match.
- Guaranteed rollback of permanent cache deletion.
- Emptying Trash automatically as part of another cleanup action.

## Platform and Tooling

- macOS 15 or newer.
- Swift 6.1 or newer.
- SwiftUI for primary views and state presentation.
- AppKit where needed for menu bar behavior, window activation, Trash operations, workspace integration, and System Settings links.
- Swift Package Manager for source organization, builds, and tests.
- A release script that assembles the application bundle, signs it ad hoc for personal use, creates the DMG with `hdiutil`, mounts it, and verifies its contents.

The design does not require the full Xcode application for initial development. Apple Command Line Tools and Swift Package Manager are sufficient for the planned build pipeline. Full Xcode may be installed later for richer UI debugging or signing workflows.

## User Experience

### Menu Bar Popover

The menu bar icon opens a compact summary popover. It contains:

- The latest total reclaimable size.
- The current free disk space.
- Separate totals for safe and review-required resources.
- A Scan or Scan Again command.
- A progress state while scanning.
- A command to open the detailed cleaner window.
- A Settings command and Quit command.

The popover does not expose risky destructive actions. Cleanup selection and confirmation occur in the detailed window.

### Detailed Window

The main window uses a source-list sidebar and a table. Sidebar destinations are:

- Overview
- Caches and Logs
- Applications
- Orphaned Resources
- Developer Resources
- Trash
- Cleanup History

The table supports selection, search, size sorting, and risk filtering. Each row shows:

- Display name and icon where available.
- Category and resource type.
- Risk level.
- Reclaimable size.
- Selected state.
- Current availability or permission status.

A detail inspector shows exact paths, discovery evidence, matching bundle identifier when applicable, proposed cleanup action, consequences, and any warnings.

### Confirmation and Completion

The confirmation sheet groups selected items by action:

- Permanently delete.
- Move to Trash.
- Risky operation requiring separate acknowledgement.

It displays item count, total size, and consequence text before enabling the final command. Risky items are never selected by default and require an explicit acknowledgement in the confirmation sheet.

The completion view reports actual bytes reclaimed, moved-to-Trash items, permanently deleted items, skipped items, and per-item failures. A partial success is represented honestly and is not presented as a full success.

### Settings

MVP settings include:

- Launch at login, disabled by default.
- Permission status and a command to open Full Disk Access settings.
- Cleanup receipt folder access.
- About and version information.

Scanning and cleanup remain manual even when launch at login is enabled.

## Architecture

MacSweep is divided into three layers.

### Presentation

SwiftUI views render immutable scan and cleanup state. The presentation layer owns the menu bar popover, main window, confirmation sheet, completion report, and settings. It does not enumerate or mutate filesystem paths directly.

### Cleanup Core

The core contains:

- Scanner adapters for each resource family.
- A risk classifier.
- An orphan detector.
- A cleanup planner.
- A path safety validator.
- Models for scan snapshots, cleanup candidates, plans, progress, and receipts.

Each scanner has one responsibility and returns candidates through a common protocol. New scanners can be added without changing the UI or cleanup executor.

### Filesystem Gateway

All filesystem reads and writes pass through a protocol-backed gateway. The production gateway uses `FileManager`, URL resource values, bundle metadata, and macOS workspace APIs. Tests use temporary directories and deterministic fakes.

The gateway supports:

- Enumerating an allowlisted root without following symbolic links.
- Reading file identity, type, modification date, allocated size, and logical size.
- Moving an item to Trash and returning its resulting location when available.
- Permanently deleting a validated item.
- Reporting permission and item-change failures without hiding their cause.

## Core Data Model

Each cleanup candidate contains:

- A stable identifier scoped to the scan snapshot.
- Display name, category, and resource kind.
- One or more canonical URLs.
- Logical and allocated byte counts.
- Discovery evidence and optional bundle identifier.
- Risk level and human-readable reason.
- Proposed action: permanent delete, move to Trash, or report only.
- Default selection state.
- File identity and modification metadata captured during scanning.
- Permission and availability status.

A scan snapshot is immutable and records start time, completion time, scanner completion states, candidates, errors, and whether the scan is complete or partial.

A cleanup plan is a new immutable value derived from a snapshot and the user's selected candidate identifiers. It contains validated, deduplicated leaf operations in execution order. UI selection never mutates scanner output.

## Scanners

### Caches, Logs, and Temporary Files

Initial rules cover user-scoped locations with predictable regeneration behavior, including application caches, browser caches, logs, temporary files, old installer images, and supported package download caches. Rules are explicit and structured; the scanner does not treat all contents of `~/Library` as disposable.

Each rule defines:

- Allowed root.
- Path or bundle-based matcher.
- Resource kind.
- Minimum age when relevant.
- Risk level.
- Cleanup action.
- Exclusions.
- Explanation shown to the user.

### Applications

The application scanner indexes `.app` bundles in `/Applications`, `~/Applications`, and configured standard application roots. It reads bundle identifier, display name, version, executable URL, and icon metadata.

For a selected application, related resources are discovered only in known user Library roots, such as Application Support, Caches, Logs, Preferences, Saved Application State, HTTPStorages, WebKit, Containers, and Group Containers. Exact bundle identifier evidence is preferred. Exact known folder names derived from the app's display name may be shown as review or risky evidence but are not automatically selected.

Shared vendor roots, group containers used by multiple installed applications, and resources without a clear ownership relationship are classified as risky or report-only.

### Orphaned Resources

The orphan detector compares known application-resource locations with the installed application bundle index.

- Exact bundle identifier ownership with no installed owner is classified as review.
- Exact ownership shared by another installed application is not orphaned.
- Name-only similarity is classified as risky and never selected by default.
- Generic names, vendor-wide folders, and ambiguous group containers are report-only.

The detail inspector always exposes the evidence used to call a resource orphaned.

### Developer Resources

Initial developer scanners cover:

- Xcode DerivedData and other reproducible build caches.
- Xcode archives, simulator runtimes, device support, and simulator data as review or risky resources depending on recoverability.
- Common package caches for npm, Swift Package Manager, CocoaPods, Gradle, Go, and Homebrew downloads when present.
- Docker Desktop and OrbStack large virtual machine disks, images, containers, and volumes as risky resources.

MacSweep does not edit VM disk images internally. A selected VM or container resource is handled only as a whole resource exposed by a scanner, with explicit consequence text. Active runtimes are detected when practical; otherwise the item is blocked when its metadata changes before cleanup.

### Trash

MacSweep reports Trash size separately. Emptying Trash is always a standalone, permanent action with its own confirmation. Moving another resource to Trash does not count as immediately reclaimed disk space in the completion report.

## Risk and Action Policy

### Safe

Safe candidates are reproducible caches, old logs, temporary files, and explicitly supported download caches. They may be selected by default. The proposed action is permanent deletion.

### Review

Review candidates include applications, exact bundle-ID orphan matches, application support data, archives, and old development resources whose removal may affect user workflow. They are not selected by default. The proposed action is moving to Trash.

### Risky

Risky candidates include VM and container data, active application data, ambiguous ownership, shared vendor resources, and name-only orphan matches. They are not selected by default and require a separate acknowledgement. Ambiguous resources may remain report-only when no safe whole-resource operation exists.

## Cleanup Safety Invariants

The executor must enforce all invariants immediately before every mutation:

1. Canonicalize each URL without resolving through a symbolic link target.
2. Reject symbolic links as traversable directories and never recursively follow them.
3. Reject filesystem roots, the user home directory, `~/Library`, `/Applications`, scanner allowlist roots, and any ancestor of an allowed leaf operation.
4. Verify that every URL remains inside the scanner rule's allowlisted root.
5. Deduplicate identical and nested operations so a child is never processed after its selected parent.
6. Re-read file identity, type, and modification metadata and compare them with the scan snapshot.
7. Block resources owned by a running application when the scanner declares running state unsafe.
8. Recompute or revalidate size before reporting estimated cleanup impact.
9. Never turn a permission failure into a privileged shell command.
10. Continue only with independent operations after an item failure.

The executor accepts only a validated cleanup plan. It cannot accept arbitrary user-entered paths.

## Scan and Cleanup Flow

1. The user starts a scan from the popover or detailed window.
2. Scanner adapters execute away from the main actor and stream progress by category.
3. The core merges candidates, deduplicates paths, classifies risk, and publishes an immutable snapshot.
4. The user reviews, filters, and selects candidates.
5. The planner creates a cleanup plan and validates selection constraints.
6. The confirmation sheet explains permanent, recoverable, and risky actions separately.
7. Immediately before each mutation, the executor repeats all path and identity checks.
8. Safe cache and log operations are permanently deleted. Applications and user data are moved to Trash.
9. The executor streams per-item results and writes a receipt.
10. The UI reports full or partial completion and refreshes free disk space. A new scan is required before another cleanup plan can use stale results.

## Concurrency and Cancellation

Scanning uses Swift structured concurrency. Independent scanners may run concurrently with a bounded task group. Filesystem enumeration periodically checks cancellation and publishes throttled progress updates.

Only one scan or cleanup operation may run at a time. Starting cleanup cancels no active scan; the UI requires the scan to finish or be cancelled first. Cleanup is sequential by default to simplify path overlap guarantees and receipts. Cancellation stops before the next operation but does not attempt to undo completed operations.

## Permissions

MacSweep runs outside the App Sandbox. It accesses only explicit scanner roots and the paths represented by validated candidates.

When macOS denies access, MacSweep:

- Marks the scanner or candidate as permission blocked.
- Preserves all other valid results.
- Explains which category is incomplete.
- Offers a command to open the relevant Full Disk Access settings.
- Requires a new scan after permission changes.

The MVP does not install a privileged helper or request an administrator password. Resources that cannot be changed under the current user are skipped.

## Error Handling

- A failed scanner creates a partial snapshot with a category-specific error.
- A changed or missing path is skipped and reported as stale.
- A running application blocks only its dependent operations.
- A permission error is reported with the affected path and a user-facing remediation.
- Cleanup continues for independent items after a failure.
- Permanent-delete and move-to-Trash outcomes are recorded individually.
- Receipts never claim bytes were reclaimed merely because an item was selected.

User-facing messages avoid raw stack traces. Receipts retain structured error domains and codes for diagnosis without recording file contents.

## Cleanup Receipts

Receipts are JSON files stored in MacSweep's Application Support directory. Each receipt contains:

- Operation identifier and timestamps.
- App version.
- Snapshot identifier.
- Requested and actual action per item.
- Original canonical path and resulting Trash path when available.
- Estimated bytes and observed completion status.
- Structured error information for failed or skipped items.

Receipts contain no file contents and are never transmitted. The history UI presents a human-readable summary.

## Testing Strategy

### Unit Tests

Unit tests cover rule matching, bundle identifier extraction, orphan evidence, risk classification, path canonicalization, root guards, nested-path deduplication, immutable plan construction, size formatting, receipt encoding, and state transitions.

### Integration Tests

Integration tests use temporary directory fixtures and a protocol-backed filesystem gateway. They cover complete and partial scans, cancellation, symbolic links, changed identity, missing paths, permission failures, permanent deletion, move-to-Trash behavior through a deterministic fake, and partial cleanup results.

No automated test deletes arbitrary real user paths. Production filesystem mutation tests operate only inside test-owned temporary roots.

### UI Tests

View-model and UI smoke tests cover idle, scanning, partial scan, results, confirmation, cleanup progress, partial completion, permission guidance, empty state, and stale snapshot state. Layout is checked at supported window sizes to prevent clipped table content or controls.

### Release Verification

The release workflow must:

1. Run all Swift tests.
2. Build the release executable.
3. Assemble and ad-hoc sign `MacSweep.app`.
4. Launch the app and complete a read-only scan smoke test.
5. Create `MacSweep.dmg`.
6. Mount the DMG and verify the app bundle, executable, icon, version metadata, and signature.
7. Copy the app from the DMG to a temporary Applications-like directory and launch it once.

## Delivery Structure

The planned repository structure is:

```text
Package.swift
Sources/
  MacSweepApp/          # App entry point and composition
  MacSweepUI/           # SwiftUI views and presentation models
  MacSweepCore/         # Models, scanners, planner, policy
  MacSweepPlatform/     # macOS filesystem and workspace adapters
Tests/
  MacSweepCoreTests/
  MacSweepPlatformTests/
  MacSweepUITests/
Scripts/
  build-app.sh
  create-dmg.sh
docs/
  superpowers/specs/
```

Modules may be represented as Swift package targets while remaining in one repository and one shipped application.

## Acceptance Criteria

- MacSweep launches as a menu bar app on macOS 15 and opens the approved compact summary popover.
- A user can manually start, monitor, and cancel a scan.
- The detailed window uses the approved sidebar-and-table layout.
- Results cover the defined system, application, orphan, developer, and Trash categories.
- Every result displays size, evidence, action, and risk.
- Only safe resources are selected by default.
- Safe cache and log cleanup is permanent only after confirmation.
- Applications and user data are moved to Trash after confirmation.
- Risky resources require a separate acknowledgement and are never selected by default.
- Root, ancestor, symbolic-link, stale-identity, and permission guards prevent unsafe execution.
- A failure on one independent item does not hide successful or skipped outcomes for others.
- Every cleanup creates a local receipt and the UI reports actual outcomes.
- Unit and integration tests pass, including all path safety cases.
- The release scripts produce a mountable DMG containing a launchable MacSweep app.
