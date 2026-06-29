# MacSweep Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build MacSweep as a native macOS 15 menu bar utility that manually scans reclaimable resources, applies explicit safety policy, cleans selected items, records receipts, and ships in a verified DMG.

**Architecture:** A Swift Package separates pure cleanup policy and models (`MacSweepCore`) from macOS filesystem/workspace adapters (`MacSweepPlatform`), observable presentation state and SwiftUI views (`MacSweepUI`), and the executable composition root (`MacSweepApp`). Scanner output is immutable; every mutation must pass through a validated cleanup plan and a filesystem gateway that rechecks path identity immediately before execution.

**Tech Stack:** Swift 6.1, SwiftUI, AppKit, ServiceManagement, Swift Package Manager, XCTest/Swift Testing, `codesign`, and `hdiutil`.

---

## File Map

### Package and Application

- `Package.swift` declares four production targets and three test targets.
- `Sources/MacSweepApp/MacSweepApp.swift` is the `@main` composition root and owns scene declarations.
- `Sources/MacSweepApp/AppDelegate.swift` handles activation and termination details that SwiftUI scenes do not expose cleanly.

### Core Domain

- `Sources/MacSweepCore/Models/CleanupCandidate.swift` defines candidate, category, risk, action, permission, evidence, and file fingerprint values.
- `Sources/MacSweepCore/Models/ScanSnapshot.swift` defines scanner and aggregate scan results.
- `Sources/MacSweepCore/Models/CleanupPlan.swift` defines immutable validated operations and outcomes.
- `Sources/MacSweepCore/Policy/CleanupPolicy.swift` owns default selection and action rules.
- `Sources/MacSweepCore/Policy/PathSafetyValidator.swift` rejects roots, ancestors, escapes, symlinks, and stale fingerprints.
- `Sources/MacSweepCore/Policy/PathDeduplicator.swift` removes duplicate and nested operations.
- `Sources/MacSweepCore/Scanning/ResourceScanner.swift` defines the scanner contract and scan context.
- `Sources/MacSweepCore/Scanning/RuleScanner.swift` evaluates structured path rules.
- `Sources/MacSweepCore/Scanning/ApplicationScanner.swift` indexes app bundles and owned support resources.
- `Sources/MacSweepCore/Scanning/OrphanScanner.swift` classifies absent bundle owners from explicit evidence.
- `Sources/MacSweepCore/Scanning/DeveloperScanner.swift` exposes Xcode, package, Docker, and OrbStack resources.
- `Sources/MacSweepCore/Scanning/TrashScanner.swift` reports Trash independently.
- `Sources/MacSweepCore/Execution/CleanupPlanner.swift` converts a selection into validated leaf operations.
- `Sources/MacSweepCore/Execution/CleanupExecutor.swift` executes one operation at a time and streams outcomes.
- `Sources/MacSweepCore/Execution/CleanupReceipt.swift` encodes local operation receipts.
- `Sources/MacSweepCore/Coordination/ScanCoordinator.swift` runs bounded scanner batches and streams progress.

### macOS Platform

- `Sources/MacSweepPlatform/FileSystem/FileSystemGateway.swift` defines the testable filesystem boundary.
- `Sources/MacSweepPlatform/FileSystem/LocalFileSystem.swift` implements metadata, enumeration, deletion, and Trash moves.
- `Sources/MacSweepPlatform/Applications/WorkspaceGateway.swift` defines app inventory and running-state queries.
- `Sources/MacSweepPlatform/Applications/LocalWorkspace.swift` implements those queries with `NSWorkspace`.
- `Sources/MacSweepPlatform/Permissions/SystemSettingsGateway.swift` opens Full Disk Access settings.
- `Sources/MacSweepPlatform/Settings/LaunchAtLoginGateway.swift` wraps `SMAppService`.
- `Sources/MacSweepPlatform/Receipts/ReceiptStore.swift` writes and reads JSON receipts atomically.

### Presentation

- `Sources/MacSweepUI/State/AppStore.swift` owns the current immutable snapshot, selection, progress, sheets, and operation report.
- `Sources/MacSweepUI/State/AppEnvironment.swift` contains protocol-backed production dependencies.
- `Sources/MacSweepUI/Views/MenuBarPopoverView.swift` implements the approved compact summary.
- `Sources/MacSweepUI/Views/CleanerWindowView.swift` implements the approved sidebar-and-table window.
- `Sources/MacSweepUI/Views/CandidateTableView.swift` renders filtering, sorting, selection, and the detail inspector.
- `Sources/MacSweepUI/Views/ConfirmationSheet.swift` separates permanent, Trash, and risky actions.
- `Sources/MacSweepUI/Views/CompletionView.swift` reports actual and partial outcomes.
- `Sources/MacSweepUI/Views/SettingsView.swift` shows launch-at-login, permissions, and receipt controls.
- `Sources/MacSweepUI/Views/HistoryView.swift` renders local cleanup receipts.
- `Sources/MacSweepUI/Formatting/ByteCountFormatter.swift` provides deterministic disk-size labels.

### Tests and Delivery

- `Tests/MacSweepCoreTests/` contains policy, scanner, planner, executor, coordinator, and receipt tests.
- `Tests/MacSweepPlatformTests/` contains temporary-filesystem and adapter tests.
- `Tests/MacSweepUITests/` contains app-state and view smoke tests.
- `Scripts/generate-icon.swift` creates original raster icon assets with CoreGraphics.
- `Scripts/build-app.sh` assembles and ad-hoc signs `MacSweep.app`.
- `Scripts/create-dmg.sh` creates `MacSweep.dmg`.
- `Scripts/verify-release.sh` mounts and validates the release artifact.
- `Scripts/check-coverage.sh` enforces at least 80 percent line coverage for core and platform code.
- `Resources/Info.plist` defines the menu bar application bundle.
- `README.md` documents installation, permissions, safety classes, and release commands.

## Task 1: Bootstrap the Swift Package and Native Menu Bar Process

**Files:**
- Create: `Package.swift`
- Create: `Sources/MacSweepCore/AppMetadata.swift`
- Create: `Sources/MacSweepPlatform/PlatformSupport.swift`
- Create: `Sources/MacSweepUI/LayoutMetrics.swift`
- Create: `Sources/MacSweepApp/MacSweepApp.swift`
- Test: `Tests/MacSweepCoreTests/AppMetadataTests.swift`
- Test: `Tests/MacSweepPlatformTests/PlatformSupportTests.swift`
- Test: `Tests/MacSweepUITests/LayoutMetricsTests.swift`

- [ ] **Step 1: Create the package manifest and failing metadata test**

```swift
// Package.swift
// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "MacSweep",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "MacSweepCore", targets: ["MacSweepCore"]),
        .library(name: "MacSweepPlatform", targets: ["MacSweepPlatform"]),
        .library(name: "MacSweepUI", targets: ["MacSweepUI"]),
        .executable(name: "MacSweep", targets: ["MacSweepApp"])
    ],
    targets: [
        .target(name: "MacSweepCore"),
        .target(name: "MacSweepPlatform", dependencies: ["MacSweepCore"]),
        .target(name: "MacSweepUI", dependencies: ["MacSweepCore", "MacSweepPlatform"]),
        .executableTarget(name: "MacSweepApp", dependencies: ["MacSweepCore", "MacSweepPlatform", "MacSweepUI"]),
        .testTarget(name: "MacSweepCoreTests", dependencies: ["MacSweepCore"]),
        .testTarget(name: "MacSweepPlatformTests", dependencies: ["MacSweepPlatform", "MacSweepCore"]),
        .testTarget(name: "MacSweepUITests", dependencies: ["MacSweepUI", "MacSweepCore"])
    ]
)
```

```swift
// Tests/MacSweepCoreTests/AppMetadataTests.swift
import Testing
@testable import MacSweepCore

@Test func appMetadataUsesProductIdentity() {
    #expect(AppMetadata.name == "MacSweep")
    #expect(AppMetadata.minimumSystemVersion == "15.0")
}
```

```swift
// Tests/MacSweepPlatformTests/PlatformSupportTests.swift
import Testing
@testable import MacSweepPlatform

@Test func platformIsLocalOnly() { #expect(PlatformSupport.usesNetwork == false) }
```

```swift
// Tests/MacSweepUITests/LayoutMetricsTests.swift
import Testing
@testable import MacSweepUI

@Test func approvedPopoverWidthIsStable() { #expect(LayoutMetrics.popoverWidth == 320) }
```

- [ ] **Step 2: Run the test and verify RED**

Run: `swift test`

Expected: build fails because `AppMetadata` is not defined.

- [ ] **Step 3: Add the minimum core metadata and executable scene**

```swift
// Sources/MacSweepCore/AppMetadata.swift
public enum AppMetadata {
    public static let name = "MacSweep"
    public static let minimumSystemVersion = "15.0"
}
```

```swift
// Sources/MacSweepPlatform/PlatformSupport.swift
public enum PlatformSupport { public static let usesNetwork = false }
```

```swift
// Sources/MacSweepUI/LayoutMetrics.swift
public enum LayoutMetrics { public static let popoverWidth: Double = 320 }
```

```swift
// Sources/MacSweepApp/MacSweepApp.swift
import AppKit
import SwiftUI
import MacSweepCore

@main
struct MacSweepApp: App {
    var body: some Scene {
        MenuBarExtra(AppMetadata.name, systemImage: "externaldrive.badge.checkmark") {
            Text(AppMetadata.name)
            Divider()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        .menuBarExtraStyle(.window)
    }
}
```

- [ ] **Step 4: Verify GREEN and a debug build**

Run: `swift test`

Expected: one test passes.

Run: `swift build`

Expected: the `MacSweep` executable builds without warnings.

- [ ] **Step 5: Commit the bootstrap**

```bash
git add Package.swift Sources/MacSweepCore/AppMetadata.swift Sources/MacSweepPlatform/PlatformSupport.swift Sources/MacSweepUI/LayoutMetrics.swift Sources/MacSweepApp/MacSweepApp.swift Tests/MacSweepCoreTests/AppMetadataTests.swift Tests/MacSweepPlatformTests/PlatformSupportTests.swift Tests/MacSweepUITests/LayoutMetricsTests.swift
git commit -m "feat: bootstrap native MacSweep package"
```

## Task 2: Define Immutable Cleanup Models and Policy

**Files:**
- Create: `Sources/MacSweepCore/Models/CleanupCandidate.swift`
- Create: `Sources/MacSweepCore/Models/ScanSnapshot.swift`
- Create: `Sources/MacSweepCore/Models/CleanupPlan.swift`
- Create: `Sources/MacSweepCore/Policy/CleanupPolicy.swift`
- Test: `Tests/MacSweepCoreTests/CleanupPolicyTests.swift`

- [ ] **Step 1: Write failing policy tests**

```swift
import Foundation
import Testing
@testable import MacSweepCore

@Test func safeCacheIsSelectedForPermanentDeletion() {
    let decision = CleanupPolicy.decision(for: .safe, proposedAction: .permanentDelete)
    #expect(decision.isSelectedByDefault)
    #expect(decision.requiresRiskAcknowledgement == false)
}

@Test func reviewAndRiskyCandidatesAreNeverSelectedByDefault() {
    let review = CleanupPolicy.decision(for: .review, proposedAction: .moveToTrash)
    let risky = CleanupPolicy.decision(for: .risky, proposedAction: .moveToTrash)
    #expect(review.isSelectedByDefault == false)
    #expect(risky.isSelectedByDefault == false)
    #expect(risky.requiresRiskAcknowledgement)
}

@Test func riskyPermanentDeletionRequiresAcknowledgement() {
    let decision = CleanupPolicy.decision(for: .risky, proposedAction: .permanentDelete)
    #expect(decision.action == .permanentDelete)
    #expect(decision.isSelectedByDefault == false)
    #expect(decision.requiresRiskAcknowledgement)
}
```

- [ ] **Step 2: Run the tests and verify RED**

Run: `swift test`

Expected: build fails because the model and policy types do not exist.

- [ ] **Step 3: Add the domain enums and candidate model**

```swift
// Sources/MacSweepCore/Models/CleanupCandidate.swift
import Foundation

public enum ResourceCategory: String, Codable, CaseIterable, Sendable {
    case cachesAndLogs, applications, orphanedResources, developerResources, trash
}

public enum RiskLevel: String, Codable, CaseIterable, Sendable {
    case safe, review, risky
}

public enum CleanupAction: String, Codable, Sendable {
    case permanentDelete, moveToTrash, reportOnly
}

public enum PermissionStatus: String, Codable, Sendable {
    case available, blocked, missing
}

public enum EvidenceKind: String, Codable, Sendable {
    case explicitRule, exactBundleIdentifier, exactDisplayName, nameSimilarity, sharedOwnership
}

public struct DiscoveryEvidence: Codable, Hashable, Sendable {
    public let kind: EvidenceKind
    public let detail: String

    public init(kind: EvidenceKind, detail: String) {
        self.kind = kind
        self.detail = detail
    }
}

public struct FileFingerprint: Codable, Hashable, Sendable {
    public let canonicalPath: String
    public let resourceIdentifier: String?
    public let modificationDate: Date?
    public let fileType: String

    public init(canonicalPath: String, resourceIdentifier: String?, modificationDate: Date?, fileType: String) {
        self.canonicalPath = canonicalPath
        self.resourceIdentifier = resourceIdentifier
        self.modificationDate = modificationDate
        self.fileType = fileType
    }
}

public struct CleanupCandidate: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let displayName: String
    public let category: ResourceCategory
    public let resourceKind: String
    public let urls: [URL]
    public let allowedRoots: [URL]
    public let logicalBytes: Int64
    public let allocatedBytes: Int64
    public let evidence: [DiscoveryEvidence]
    public let bundleIdentifier: String?
    public let risk: RiskLevel
    public let proposedAction: CleanupAction
    public let isSelectedByDefault: Bool
    public let fingerprints: [FileFingerprint]
    public let permissionStatus: PermissionStatus

    public init(id: UUID, displayName: String, category: ResourceCategory, resourceKind: String, urls: [URL], allowedRoots: [URL], logicalBytes: Int64, allocatedBytes: Int64, evidence: [DiscoveryEvidence], bundleIdentifier: String?, risk: RiskLevel, proposedAction: CleanupAction, isSelectedByDefault: Bool, fingerprints: [FileFingerprint], permissionStatus: PermissionStatus) {
        self.id = id; self.displayName = displayName; self.category = category; self.resourceKind = resourceKind
        self.urls = urls; self.allowedRoots = allowedRoots; self.logicalBytes = logicalBytes; self.allocatedBytes = allocatedBytes
        self.evidence = evidence; self.bundleIdentifier = bundleIdentifier; self.risk = risk; self.proposedAction = proposedAction
        self.isSelectedByDefault = isSelectedByDefault; self.fingerprints = fingerprints; self.permissionStatus = permissionStatus
    }

    public func withPermissionStatus(_ status: PermissionStatus) -> CleanupCandidate {
        CleanupCandidate(id: id, displayName: displayName, category: category, resourceKind: resourceKind, urls: urls, allowedRoots: allowedRoots, logicalBytes: logicalBytes, allocatedBytes: allocatedBytes, evidence: evidence, bundleIdentifier: bundleIdentifier, risk: risk, proposedAction: proposedAction, isSelectedByDefault: status == .available ? isSelectedByDefault : false, fingerprints: fingerprints, permissionStatus: status)
    }
}
```

- [ ] **Step 4: Add snapshot, plan, and policy values**

```swift
// Sources/MacSweepCore/Models/ScanSnapshot.swift
import Foundation

public struct ScannerFailure: Codable, Hashable, Sendable {
    public let scannerID: String
    public let message: String
    public init(scannerID: String, message: String) { self.scannerID = scannerID; self.message = message }
}

public struct ScanSnapshot: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let startedAt: Date
    public let completedAt: Date
    public let candidates: [CleanupCandidate]
    public let completedScannerIDs: Set<String>
    public let failures: [ScannerFailure]
    public var isPartial: Bool { failures.isEmpty == false }
    public init(id: UUID, startedAt: Date, completedAt: Date, candidates: [CleanupCandidate], completedScannerIDs: Set<String>, failures: [ScannerFailure]) {
        self.id = id; self.startedAt = startedAt; self.completedAt = completedAt; self.candidates = candidates
        self.completedScannerIDs = completedScannerIDs; self.failures = failures
    }
}
```

```swift
// Sources/MacSweepCore/Models/CleanupPlan.swift
import Foundation

public struct CleanupOperation: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let candidateID: UUID
    public let url: URL
    public let allowedRoot: URL
    public let fingerprint: FileFingerprint
    public let action: CleanupAction
    public let estimatedBytes: Int64
    public init(id: UUID, candidateID: UUID, url: URL, allowedRoot: URL, fingerprint: FileFingerprint, action: CleanupAction, estimatedBytes: Int64) {
        self.id = id; self.candidateID = candidateID; self.url = url; self.allowedRoot = allowedRoot
        self.fingerprint = fingerprint; self.action = action; self.estimatedBytes = estimatedBytes
    }
}

public struct CleanupPlan: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let snapshotID: UUID
    public let createdAt: Date
    public let operations: [CleanupOperation]
    public let requiresRiskAcknowledgement: Bool
    public init(id: UUID, snapshotID: UUID, createdAt: Date, operations: [CleanupOperation], requiresRiskAcknowledgement: Bool) {
        self.id = id; self.snapshotID = snapshotID; self.createdAt = createdAt; self.operations = operations
        self.requiresRiskAcknowledgement = requiresRiskAcknowledgement
    }
}
```

```swift
// Sources/MacSweepCore/Policy/CleanupPolicy.swift
public struct PolicyDecision: Equatable, Sendable {
    public let action: CleanupAction
    public let isSelectedByDefault: Bool
    public let requiresRiskAcknowledgement: Bool
}

public enum CleanupPolicy {
    public static func decision(for risk: RiskLevel, proposedAction: CleanupAction) -> PolicyDecision {
        switch (risk, proposedAction) {
        case (.safe, .permanentDelete):
            PolicyDecision(action: .permanentDelete, isSelectedByDefault: true, requiresRiskAcknowledgement: false)
        case (.risky, let action):
            PolicyDecision(action: action, isSelectedByDefault: false, requiresRiskAcknowledgement: true)
        case (_, let action):
            PolicyDecision(action: action, isSelectedByDefault: false, requiresRiskAcknowledgement: false)
        }
    }
}
```

- [ ] **Step 5: Run policy tests and the full suite**

Run: `swift test`

Expected: three policy tests pass.

Run: `swift test`

Expected: all tests pass.

- [ ] **Step 6: Commit the domain model**

```bash
git add Sources/MacSweepCore/Models Sources/MacSweepCore/Policy/CleanupPolicy.swift Tests/MacSweepCoreTests/CleanupPolicyTests.swift
git commit -m "feat: add immutable cleanup domain model"
```

## Task 3: Build the Filesystem Boundary and Path Safety Guards

**Files:**
- Create: `Sources/MacSweepPlatform/FileSystem/FileSystemGateway.swift`
- Create: `Sources/MacSweepPlatform/FileSystem/LocalFileSystem.swift`
- Create: `Sources/MacSweepCore/Policy/PathSafetyValidator.swift`
- Create: `Sources/MacSweepCore/Policy/PathDeduplicator.swift`
- Test: `Tests/MacSweepCoreTests/PathSafetyValidatorTests.swift`
- Test: `Tests/MacSweepPlatformTests/LocalFileSystemTests.swift`

- [ ] **Step 1: Write failing path guard tests**

```swift
import Foundation
import Testing
@testable import MacSweepCore

@Test func rejectsRootAndAllowlistRoot() throws {
    let validator = PathSafetyValidator(homeDirectory: URL(fileURLWithPath: "/Users/test"))
    #expect(throws: PathSafetyError.self) {
        try validator.validate(path: URL(fileURLWithPath: "/"), allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Caches"), metadata: .regularFile)
    }
    #expect(throws: PathSafetyError.self) {
        try validator.validate(path: URL(fileURLWithPath: "/Users/test/Library/Caches"), allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Caches"), metadata: .directory)
    }
}

@Test func rejectsEscapesAndSymlinks() throws {
    let validator = PathSafetyValidator(homeDirectory: URL(fileURLWithPath: "/Users/test"))
    #expect(throws: PathSafetyError.self) {
        try validator.validate(path: URL(fileURLWithPath: "/Users/test/Documents"), allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Caches"), metadata: .directory)
    }
    #expect(throws: PathSafetyError.self) {
        try validator.validate(path: URL(fileURLWithPath: "/Users/test/Library/Caches/link"), allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Caches"), metadata: .symbolicLink)
    }
}

@Test func deduplicatesNestedOperations() {
    let urls = [
        URL(fileURLWithPath: "/tmp/root/a"),
        URL(fileURLWithPath: "/tmp/root/a/child"),
        URL(fileURLWithPath: "/tmp/root/b"),
        URL(fileURLWithPath: "/tmp/root/a")
    ]
    #expect(PathDeduplicator.leafOperations(from: urls).map(\.path) == ["/tmp/root/a", "/tmp/root/b"])
}
```

- [ ] **Step 2: Run the guard tests and verify RED**

Run: `swift test`

Expected: build fails because validator and deduplicator types are missing.

- [ ] **Step 3: Define the filesystem protocol and metadata**

```swift
// Sources/MacSweepPlatform/FileSystem/FileSystemGateway.swift
import Foundation
import MacSweepCore

public enum FileEntryType: String, Codable, Sendable {
    case regularFile, directory, symbolicLink, other
}

public struct FileMetadata: Equatable, Sendable {
    public let canonicalURL: URL
    public let type: FileEntryType
    public let logicalBytes: Int64
    public let allocatedBytes: Int64
    public let modificationDate: Date?
    public let resourceIdentifier: String?

    public var fingerprint: FileFingerprint {
        FileFingerprint(
            canonicalPath: canonicalURL.path,
            resourceIdentifier: resourceIdentifier,
            modificationDate: modificationDate,
            fileType: type.rawValue
        )
    }
}

public protocol FileSystemGateway: Sendable {
    func metadata(at url: URL) async throws -> FileMetadata
    func children(of url: URL) async throws -> [URL]
    func recursiveSize(of url: URL) async throws -> (logical: Int64, allocated: Int64)
    func removeItem(at url: URL) async throws
    func trashItem(at url: URL) async throws -> URL?
}
```

- [ ] **Step 4: Implement path validation and deduplication**

```swift
// Sources/MacSweepCore/Policy/PathSafetyValidator.swift
import Foundation

public enum ValidatedEntryType: Sendable { case regularFile, directory, symbolicLink, other }

public enum PathSafetyError: Error, Equatable {
    case protectedPath(String)
    case outsideAllowedRoot(String)
    case allowlistRoot(String)
    case symbolicLink(String)
}

public struct PathSafetyValidator: Sendable {
    private let protectedPaths: Set<String>

    public init(homeDirectory: URL) {
        protectedPaths = [
            "/", homeDirectory.standardizedFileURL.path,
            homeDirectory.appending(path: "Library").standardizedFileURL.path,
            "/Applications"
        ]
    }

    public func validate(path: URL, allowedRoot: URL, metadata: ValidatedEntryType) throws {
        let candidate = path.standardizedFileURL.path
        let root = allowedRoot.standardizedFileURL.path
        guard protectedPaths.contains(candidate) == false else { throw PathSafetyError.protectedPath(candidate) }
        guard candidate != root else { throw PathSafetyError.allowlistRoot(candidate) }
        guard candidate.hasPrefix(root + "/") else { throw PathSafetyError.outsideAllowedRoot(candidate) }
        guard metadata != .symbolicLink else { throw PathSafetyError.symbolicLink(candidate) }
    }
}
```

```swift
// Sources/MacSweepCore/Policy/PathDeduplicator.swift
import Foundation

public enum PathDeduplicator {
    public static func leafOperations(from urls: [URL]) -> [URL] {
        let sorted = Set(urls.map { $0.standardizedFileURL.path }).sorted()
        var accepted: [String] = []
        for path in sorted where accepted.contains(where: { path.hasPrefix($0 + "/") }) == false {
            accepted.append(path)
        }
        return accepted.map(URL.init(fileURLWithPath:))
    }
}
```

- [ ] **Step 5: Implement the local filesystem using non-following enumeration**

```swift
// Sources/MacSweepPlatform/FileSystem/LocalFileSystem.swift
import Foundation

public actor LocalFileSystem: FileSystemGateway {
    private let manager = FileManager.default
    private let keys: Set<URLResourceKey> = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey, .totalFileAllocatedSizeKey, .contentModificationDateKey, .fileResourceIdentifierKey]

    public init() {}

    public func metadata(at url: URL) throws -> FileMetadata {
        let canonical = url.standardizedFileURL
        let values = try canonical.resourceValues(forKeys: keys)
        let type: FileEntryType = values.isSymbolicLink == true ? .symbolicLink : values.isDirectory == true ? .directory : values.isRegularFile == true ? .regularFile : .other
        return FileMetadata(
            canonicalURL: canonical,
            type: type,
            logicalBytes: Int64(values.fileSize ?? 0),
            allocatedBytes: Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0),
            modificationDate: values.contentModificationDate,
            resourceIdentifier: values.fileResourceIdentifier.map(String.init(describing:))
        )
    }

    public func children(of url: URL) throws -> [URL] {
        try manager.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(keys), options: [])
    }

    public func recursiveSize(of url: URL) throws -> (logical: Int64, allocated: Int64) {
        guard let enumerator = manager.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [.skipsPackageDescendants]) else { return (0, 0) }
        var logical: Int64 = 0
        var allocated: Int64 = 0
        for case let child as URL in enumerator {
            let values = try child.resourceValues(forKeys: keys)
            if values.isSymbolicLink == true { enumerator.skipDescendants(); continue }
            logical += Int64(values.fileSize ?? 0)
            allocated += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }
        return (logical, allocated)
    }

    public func removeItem(at url: URL) throws { try manager.removeItem(at: url) }

    public func trashItem(at url: URL) throws -> URL? {
        var result: NSURL?
        try manager.trashItem(at: url, resultingItemURL: &result)
        return result as URL?
    }
}
```

- [ ] **Step 6: Add temporary-filesystem tests and verify GREEN**

```swift
import Foundation
import Testing
@testable import MacSweepPlatform

@Test func recursiveSizeDoesNotFollowSymlink() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let outside = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try Data(repeating: 1, count: 32).write(to: outside)
    try FileManager.default.createSymbolicLink(at: root.appending(path: "link"), withDestinationURL: outside)
    defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: outside) }
    let size = try await LocalFileSystem().recursiveSize(of: root)
    #expect(size.logical == 0)
}
```

Run: `swift test`

Expected: all path safety tests pass.

Run: `swift test`

Expected: the symlink integration test passes.

- [ ] **Step 7: Commit the filesystem boundary**

```bash
git add Sources/MacSweepCore/Policy Sources/MacSweepPlatform/FileSystem Tests/MacSweepCoreTests/PathSafetyValidatorTests.swift Tests/MacSweepPlatformTests/LocalFileSystemTests.swift
git commit -m "feat: enforce filesystem cleanup boundaries"
```

## Task 4: Add Structured Rules and the Safe Cache Scanner

**Files:**
- Create: `Sources/MacSweepCore/Scanning/ResourceScanner.swift`
- Create: `Sources/MacSweepCore/Scanning/RuleScanner.swift`
- Create: `Sources/MacSweepCore/Scanning/DefaultRuleCatalog.swift`
- Test: `Tests/MacSweepCoreTests/RuleScannerTests.swift`

- [ ] **Step 1: Write failing scanner tests with an isolated root**

```swift
import Foundation
import Testing
@testable import MacSweepCore

@Test func ruleScannerReturnsOnlyExplicitLeafPaths() async throws {
    let root = URL(fileURLWithPath: "/fixture/Caches")
    let fileSystem = ScannerFileSystem.fixture([
        "/fixture/Caches/browser": .directory(bytes: 400),
        "/fixture/Caches/keep": .directory(bytes: 900)
    ])
    let rule = CleanupRule(
        id: "browser-cache", displayName: "Browser caches", root: root,
        relativePaths: ["browser"], category: .cachesAndLogs, risk: .safe,
        action: .permanentDelete, minimumAge: nil, explanation: "Recreated by the browser"
    )
    let result = await RuleScanner(id: "cache", rules: [rule]).scan(context: ScanContext(fileSystem: fileSystem, now: Date()))
    #expect(result.candidates.count == 1)
    #expect(result.candidates[0].urls == [root.appending(path: "browser")])
    #expect(result.candidates[0].isSelectedByDefault)
}
```

- [ ] **Step 2: Run the scanner test and verify RED**

Run: `swift test`

Expected: build fails because scanner contracts and rule types are absent.

- [ ] **Step 3: Add the scanner contract and structured rule**

```swift
// Sources/MacSweepCore/Scanning/ResourceScanner.swift
import Foundation

public protocol ScanFileSystem: Sendable {
    func inspect(_ url: URL) async throws -> ScanEntry?
    func children(of url: URL) async throws -> [URL]
}

public struct ScanEntry: Sendable {
    public let fingerprint: FileFingerprint
    public let logicalBytes: Int64
    public let allocatedBytes: Int64
    public let modificationDate: Date?
    public init(fingerprint: FileFingerprint, logicalBytes: Int64, allocatedBytes: Int64, modificationDate: Date?) {
        self.fingerprint = fingerprint; self.logicalBytes = logicalBytes; self.allocatedBytes = allocatedBytes; self.modificationDate = modificationDate
    }
}

public struct ScanContext: Sendable {
    public let fileSystem: any ScanFileSystem
    public let now: Date
    public init(fileSystem: any ScanFileSystem, now: Date) { self.fileSystem = fileSystem; self.now = now }
}

public struct ScannerResult: Sendable {
    public let scannerID: String
    public let candidates: [CleanupCandidate]
    public let failure: ScannerFailure?
    public init(scannerID: String, candidates: [CleanupCandidate], failure: ScannerFailure?) {
        self.scannerID = scannerID; self.candidates = candidates; self.failure = failure
    }
}

public protocol ResourceScanner: Sendable {
    var id: String { get }
    func scan(context: ScanContext) async -> ScannerResult
}

public struct CleanupRule: Sendable {
    public let id: String
    public let displayName: String
    public let root: URL
    public let relativePaths: [String]
    public let category: ResourceCategory
    public let risk: RiskLevel
    public let action: CleanupAction
    public let minimumAge: TimeInterval?
    public let explanation: String
    public init(id: String, displayName: String, root: URL, relativePaths: [String], category: ResourceCategory, risk: RiskLevel, action: CleanupAction, minimumAge: TimeInterval?, explanation: String) {
        self.id = id; self.displayName = displayName; self.root = root; self.relativePaths = relativePaths
        self.category = category; self.risk = risk; self.action = action; self.minimumAge = minimumAge; self.explanation = explanation
    }
}
```

- [ ] **Step 4: Implement the rule scanner with per-path failures**

```swift
// Sources/MacSweepCore/Scanning/RuleScanner.swift
import Foundation

public struct RuleScanner: ResourceScanner {
    public let id: String
    public let rules: [CleanupRule]
    public init(id: String, rules: [CleanupRule]) { self.id = id; self.rules = rules }

    public func scan(context: ScanContext) async -> ScannerResult {
        var candidates: [CleanupCandidate] = []
        var failures: [String] = []
        for rule in rules {
            for relativePath in rule.relativePaths {
                let url = rule.root.appending(path: relativePath)
                let entry: ScanEntry
                do {
                    guard let inspected = try await context.fileSystem.inspect(url) else { continue }
                    entry = inspected
                } catch {
                    failures.append("\(url.path): \(error)")
                    continue
                }
                if let minimumAge = rule.minimumAge,
                   let modified = entry.modificationDate,
                   context.now.timeIntervalSince(modified) < minimumAge { continue }
                let decision = CleanupPolicy.decision(for: rule.risk, proposedAction: rule.action)
                candidates.append(CleanupCandidate(
                    id: UUID(), displayName: rule.displayName, category: rule.category,
                    resourceKind: rule.id, urls: [url], allowedRoots: [rule.root], logicalBytes: entry.logicalBytes,
                    allocatedBytes: entry.allocatedBytes,
                    evidence: [DiscoveryEvidence(kind: .explicitRule, detail: rule.explanation)],
                    bundleIdentifier: nil, risk: rule.risk, proposedAction: decision.action,
                    isSelectedByDefault: decision.isSelectedByDefault,
                    fingerprints: [entry.fingerprint], permissionStatus: .available
                ))
            }
        }
        let failure = failures.isEmpty ? nil : ScannerFailure(scannerID: id, message: failures.joined(separator: "\n"))
        return ScannerResult(scannerID: id, candidates: candidates, failure: failure)
    }
}
```

- [ ] **Step 5: Add the initial explicit rule catalog**

```swift
// Sources/MacSweepCore/Scanning/DefaultRuleCatalog.swift
import Foundation

public enum DefaultRuleCatalog {
    public static func cacheRules(home: URL, downloads: URL) -> [CleanupRule] {
        let library = home.appending(path: "Library")
        let day: TimeInterval = 86_400
        return [
            CleanupRule(id: "user-caches", displayName: "Application caches", root: library.appending(path: "Caches"), relativePaths: ["com.apple.Safari", "Google", "Microsoft Edge", "org.swift.swiftpm"], category: .cachesAndLogs, risk: .safe, action: .permanentDelete, minimumAge: nil, explanation: "Explicit application cache roots"),
            CleanupRule(id: "old-logs", displayName: "Old application logs", root: library.appending(path: "Logs"), relativePaths: ["DiagnosticReports"], category: .cachesAndLogs, risk: .safe, action: .permanentDelete, minimumAge: 14 * day, explanation: "Diagnostic logs older than fourteen days"),
            CleanupRule(id: "downloaded-installers", displayName: "Old installers", root: downloads, relativePaths: ["Installers"], category: .cachesAndLogs, risk: .review, action: .moveToTrash, minimumAge: 30 * day, explanation: "Installers explicitly grouped by MacSweep")
        ]
    }
}
```

The production catalog must remain explicit. During implementation, add only paths confirmed by tests and the design spec; never replace the catalog with a recursive deletion of an entire Library root.

- [ ] **Step 6: Add the scanner test fake, run tests, and commit**

Create the scanner fixture with the exact API used by scanner tests:

```swift
import Foundation
@testable import MacSweepCore

enum FixtureError: Error { case missing, denied }

actor ScannerFileSystem: ScanFileSystem {
    enum Node { case directory(bytes: Int64), file(bytes: Int64) }
    private let nodes: [String: Node]

    private init(nodes: [String: Node]) { self.nodes = nodes }

    static func fixture(_ nodes: [String: Node]) -> ScannerFileSystem {
        ScannerFileSystem(nodes: nodes)
    }

    func inspect(_ url: URL) -> ScanEntry? {
        guard let node = nodes[url.path] else { return nil }
        let bytes: Int64
        let type: String
        switch node {
        case .directory(let value): bytes = value; type = "directory"
        case .file(let value): bytes = value; type = "regularFile"
        }
        return ScanEntry(
            fingerprint: FileFingerprint(canonicalPath: url.path, resourceIdentifier: url.path, modificationDate: .distantPast, fileType: type),
            logicalBytes: bytes,
            allocatedBytes: bytes,
            modificationDate: .distantPast
        )
    }

    func children(of url: URL) -> [URL] {
        let prefix = url.standardizedFileURL.path + "/"
        return nodes.keys.filter { path in
            guard path.hasPrefix(prefix) else { return false }
            return path.dropFirst(prefix.count).contains("/") == false
        }.sorted().map(URL.init(fileURLWithPath:))
    }
}

extension FileFingerprint {
    static func fixture(_ path: String) -> FileFingerprint {
        FileFingerprint(canonicalPath: path, resourceIdentifier: path, modificationDate: .distantPast, fileType: "directory")
    }
}

extension ScanEntry {
    static func fixture(bytes: Int64) -> ScanEntry {
        ScanEntry(fingerprint: .fixture("fixture"), logicalBytes: bytes, allocatedBytes: bytes, modificationDate: .distantPast)
    }
}
```

Run: `swift test`

Expected: explicit leaf test and minimum-age test pass.

```bash
git add Sources/MacSweepCore/Scanning Tests/MacSweepCoreTests/RuleScannerTests.swift Tests/MacSweepCoreTests/TestSupport/ScannerFileSystem.swift
git commit -m "feat: scan explicit safe cleanup rules"
```

## Task 5: Discover Installed Applications and Orphaned Resources

**Files:**
- Create: `Sources/MacSweepCore/Scanning/ApplicationScanner.swift`
- Create: `Sources/MacSweepCore/Scanning/OrphanScanner.swift`
- Create: `Sources/MacSweepPlatform/Applications/WorkspaceGateway.swift`
- Create: `Sources/MacSweepPlatform/Applications/LocalWorkspace.swift`
- Create: `Sources/MacSweepPlatform/Applications/LiveApplicationResourceScanner.swift`
- Test: `Tests/MacSweepCoreTests/ApplicationScannerTests.swift`
- Test: `Tests/MacSweepCoreTests/OrphanScannerTests.swift`

- [ ] **Step 1: Write failing ownership tests**

```swift
import Foundation
import Testing
@testable import MacSweepCore

@Test func installedAppGroupsExactOwnedResources() async {
    let app = InstalledApplication(url: URL(fileURLWithPath: "/Applications/Kiro.app"), displayName: "Kiro", bundleIdentifier: "dev.kiro.desktop", version: "1.0", isRunning: false, isRemovable: true, allowedRoot: URL(fileURLWithPath: "/Applications"), fingerprint: .fixture("/Applications/Kiro.app"), bytes: 300)
    let owned = OwnedResource(url: URL(fileURLWithPath: "/Users/test/Library/Caches/dev.kiro.desktop"), evidence: .exactBundleIdentifier, allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Caches"), fingerprint: .fixture("cache"), bytes: 700)
    let result = ApplicationScanner(applications: [app], resourcesByBundleID: ["dev.kiro.desktop": [owned]]).candidates()
    #expect(result.count == 1)
    #expect(result[0].urls.count == 2)
    #expect(result[0].risk == .review)
    #expect(result[0].proposedAction == .moveToTrash)
}

@Test func exactBundleIDWithoutInstalledOwnerIsReview() {
    let orphan = OrphanEvidence(url: URL(fileURLWithPath: "/Users/test/Library/Preferences/dev.kiro.desktop.plist"), bundleIdentifier: "dev.kiro.desktop", kind: .exactBundleIdentifier, allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Preferences"), fingerprint: .fixture("orphan"), bytes: 42)
    let candidate = OrphanScanner(installedBundleIDs: [], evidence: [orphan]).candidates()[0]
    #expect(candidate.risk == .review)
    #expect(candidate.proposedAction == .moveToTrash)
}

@Test func nameOnlyOrphanIsRiskyAndReportOnly() {
    let orphan = OrphanEvidence(url: URL(fileURLWithPath: "/Users/test/Library/Application Support/Kiro"), bundleIdentifier: nil, kind: .nameSimilarity, allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Application Support"), fingerprint: .fixture("name"), bytes: 42)
    let candidate = OrphanScanner(installedBundleIDs: [], evidence: [orphan]).candidates()[0]
    #expect(candidate.risk == .risky)
    #expect(candidate.proposedAction == .reportOnly)
}
```

- [ ] **Step 2: Run ownership tests and verify RED**

Run: `swift test`

Expected: build fails because application ownership types are missing.

- [ ] **Step 3: Add workspace and ownership values**

```swift
public struct InstalledApplication: Hashable, Sendable {
    public let url: URL
    public let displayName: String
    public let bundleIdentifier: String
    public let version: String?
    public let isRunning: Bool
    public let isRemovable: Bool
    public let allowedRoot: URL
    public let fingerprint: FileFingerprint
    public let bytes: Int64
    public init(url: URL, displayName: String, bundleIdentifier: String, version: String?, isRunning: Bool, isRemovable: Bool, allowedRoot: URL, fingerprint: FileFingerprint, bytes: Int64) {
        self.url = url; self.displayName = displayName; self.bundleIdentifier = bundleIdentifier; self.version = version
        self.isRunning = isRunning; self.isRemovable = isRemovable; self.allowedRoot = allowedRoot; self.fingerprint = fingerprint; self.bytes = bytes
    }
}

public protocol WorkspaceGateway: Sendable {
    func installedApplications(in roots: [URL]) async -> [InstalledApplication]
    func isApplicationRunning(bundleIdentifier: String) async -> Bool
}

public struct OwnedResource: Hashable, Sendable {
    public let url: URL
    public let evidence: EvidenceKind
    public let allowedRoot: URL
    public let fingerprint: FileFingerprint
    public let bytes: Int64
    public init(url: URL, evidence: EvidenceKind, allowedRoot: URL, fingerprint: FileFingerprint, bytes: Int64) {
        self.url = url; self.evidence = evidence; self.allowedRoot = allowedRoot; self.fingerprint = fingerprint; self.bytes = bytes
    }
}

public struct OrphanEvidence: Hashable, Sendable {
    public let url: URL
    public let bundleIdentifier: String?
    public let kind: EvidenceKind
    public let allowedRoot: URL
    public let fingerprint: FileFingerprint
    public let bytes: Int64
    public init(url: URL, bundleIdentifier: String?, kind: EvidenceKind, allowedRoot: URL, fingerprint: FileFingerprint, bytes: Int64) {
        self.url = url; self.bundleIdentifier = bundleIdentifier; self.kind = kind; self.allowedRoot = allowedRoot
        self.fingerprint = fingerprint; self.bytes = bytes
    }
}
```

- [ ] **Step 4: Implement exact ownership and conservative orphan policy**

```swift
public struct ApplicationScanner: Sendable {
    public let applications: [InstalledApplication]
    public let resourcesByBundleID: [String: [OwnedResource]]
    public init(applications: [InstalledApplication], resourcesByBundleID: [String: [OwnedResource]]) {
        self.applications = applications; self.resourcesByBundleID = resourcesByBundleID
    }

    public func candidates() -> [CleanupCandidate] {
        applications.filter(\.isRemovable).map { app in
            let resources = resourcesByBundleID[app.bundleIdentifier, default: []]
            let allURLs = [app.url] + resources.map(\.url)
            let evidence = resources.map { DiscoveryEvidence(kind: $0.evidence, detail: app.bundleIdentifier) }
            return CleanupCandidate(
                id: UUID(), displayName: app.displayName, category: .applications,
                resourceKind: "application", urls: allURLs, allowedRoots: [app.allowedRoot] + resources.map(\.allowedRoot),
                logicalBytes: app.bytes + resources.reduce(0) { $0 + $1.bytes },
                allocatedBytes: app.bytes + resources.reduce(0) { $0 + $1.bytes }, evidence: evidence,
                bundleIdentifier: app.bundleIdentifier, risk: app.isRunning ? .risky : .review,
                proposedAction: .moveToTrash, isSelectedByDefault: false,
                fingerprints: [app.fingerprint] + resources.map(\.fingerprint), permissionStatus: app.isRunning ? .blocked : .available
            )
        }
    }
}

public struct OrphanScanner: Sendable {
    public let installedBundleIDs: Set<String>
    public let evidence: [OrphanEvidence]
    public init(installedBundleIDs: Set<String>, evidence: [OrphanEvidence]) {
        self.installedBundleIDs = installedBundleIDs; self.evidence = evidence
    }

    public func candidates() -> [CleanupCandidate] {
        evidence.compactMap { item in
            if let bundleID = item.bundleIdentifier, installedBundleIDs.contains(bundleID) { return nil }
            let exact = item.kind == .exactBundleIdentifier
            return CleanupCandidate(
                id: UUID(), displayName: item.url.lastPathComponent,
                category: .orphanedResources, resourceKind: "orphan",
                urls: [item.url], allowedRoots: [item.allowedRoot], logicalBytes: item.bytes, allocatedBytes: item.bytes,
                evidence: [DiscoveryEvidence(kind: item.kind, detail: item.bundleIdentifier ?? "Name-only match")],
                bundleIdentifier: item.bundleIdentifier, risk: exact ? .review : .risky,
                proposedAction: exact ? .moveToTrash : .reportOnly,
                isSelectedByDefault: false, fingerprints: [item.fingerprint], permissionStatus: .available
            )
        }
    }
}
```

- [ ] **Step 5: Implement `LocalWorkspace` and known support roots**

Use `FileManager.contentsOfDirectory` for `/Applications` and `~/Applications`, read bundle data through `Bundle(url:)`, and derive running state from `NSWorkspace.shared.runningApplications`. Search only these ownership roots: `Application Support`, `Caches`, `Logs`, `Preferences`, `Saved Application State`, `HTTPStorages`, `WebKit`, `Containers`, and `Group Containers`. Emit exact bundle-ID evidence for exact basename matches; emit exact-display-name or name-similarity evidence separately and never upgrade it to safe.

```swift
import AppKit
import Foundation
import MacSweepCore

public struct LocalWorkspace: WorkspaceGateway {
    public init() {}

    public func installedApplications(in roots: [URL]) async -> [InstalledApplication] {
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        return roots.flatMap { root in
            let urls = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
            return urls.compactMap { url in
                guard url.pathExtension == "app", let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { return nil }
                let values = try? url.resourceValues(forKeys: [.fileResourceIdentifierKey, .contentModificationDateKey])
                let bytes = recursiveBytes(url)
                let fingerprint = FileFingerprint(canonicalPath: url.standardizedFileURL.path, resourceIdentifier: values?.fileResourceIdentifier.map(String.init(describing:)), modificationDate: values?.contentModificationDate, fileType: "directory")
                return InstalledApplication(url: url, displayName: (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String) ?? url.deletingPathExtension().lastPathComponent, bundleIdentifier: bundleID, version: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String, isRunning: runningIDs.contains(bundleID), isRemovable: url.path.hasPrefix("/System/") == false, allowedRoot: root, fingerprint: fingerprint, bytes: bytes)
            }
        }
    }

    public func isApplicationRunning(bundleIdentifier: String) async -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundleIdentifier }
    }

    private func recursiveBytes(_ root: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isSymbolicLinkKey]) else { return 0 }
        return enumerator.reduce(into: Int64(0)) { total, value in
            guard let url = value as? URL, let values = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .isSymbolicLinkKey]), values.isSymbolicLink != true else { return }
            total += Int64(values.totalFileAllocatedSize ?? 0)
        }
    }
}
```

Compose inventory and ownership discovery behind a production scanner:

```swift
import Foundation
import MacSweepCore

public struct LiveApplicationResourceScanner: ResourceScanner {
    public let id = "applications-and-orphans"
    let workspace: any WorkspaceGateway
    let fileSystem: any FileSystemGateway
    let applicationRoots: [URL]
    let supportRoots: [URL]
    public init(workspace: any WorkspaceGateway, fileSystem: any FileSystemGateway, applicationRoots: [URL], supportRoots: [URL]) {
        self.workspace = workspace; self.fileSystem = fileSystem; self.applicationRoots = applicationRoots; self.supportRoots = supportRoots
    }

    public func scan(context: ScanContext) async -> ScannerResult {
        let apps = await workspace.installedApplications(in: applicationRoots)
        let installedIDs = Set(apps.map(\.bundleIdentifier))
        var owned: [String: [OwnedResource]] = [:]
        var orphanEvidence: [OrphanEvidence] = []
        do {
            for root in supportRoots {
                for child in try await fileSystem.children(of: root) {
                    let metadata = try await fileSystem.metadata(at: child)
                    let size = metadata.type == .directory ? (try await fileSystem.recursiveSize(of: child)).allocated : metadata.allocatedBytes
                    let basename = child.deletingPathExtension().lastPathComponent
                    let exactOwners = apps.filter { $0.bundleIdentifier == basename }
                    let nameOwners = apps.filter { $0.displayName.caseInsensitiveCompare(basename) == .orderedSame }
                    let matchedOwners = exactOwners.isEmpty ? nameOwners : exactOwners
                    if root.lastPathComponent == "Group Containers", matchedOwners.count > 1 {
                        orphanEvidence.append(OrphanEvidence(url: child, bundleIdentifier: nil, kind: .sharedOwnership, allowedRoot: root, fingerprint: metadata.fingerprint, bytes: size))
                    } else if let owner = matchedOwners.first {
                        let kind: EvidenceKind = exactOwners.isEmpty ? .exactDisplayName : .exactBundleIdentifier
                        owned[owner.bundleIdentifier, default: []].append(OwnedResource(url: child, evidence: kind, allowedRoot: root, fingerprint: metadata.fingerprint, bytes: size))
                    } else if root.lastPathComponent == "Group Containers" {
                        orphanEvidence.append(OrphanEvidence(url: child, bundleIdentifier: nil, kind: .sharedOwnership, allowedRoot: root, fingerprint: metadata.fingerprint, bytes: size))
                    } else if basename.contains(".") && basename.split(separator: ".").count >= 3 {
                        orphanEvidence.append(OrphanEvidence(url: child, bundleIdentifier: basename, kind: .exactBundleIdentifier, allowedRoot: root, fingerprint: metadata.fingerprint, bytes: size))
                    } else if ["Application Support", "Saved Application State"].contains(root.lastPathComponent), basename.count >= 3 {
                        orphanEvidence.append(OrphanEvidence(url: child, bundleIdentifier: nil, kind: .nameSimilarity, allowedRoot: root, fingerprint: metadata.fingerprint, bytes: size))
                    }
                }
            }
            let candidates = ApplicationScanner(applications: apps, resourcesByBundleID: owned).candidates() + OrphanScanner(installedBundleIDs: installedIDs, evidence: orphanEvidence).candidates()
            return ScannerResult(scannerID: id, candidates: candidates, failure: nil)
        } catch {
            return ScannerResult(scannerID: id, candidates: ApplicationScanner(applications: apps, resourcesByBundleID: owned).candidates(), failure: ScannerFailure(scannerID: id, message: String(describing: error)))
        }
    }
}
```

- [ ] **Step 6: Verify ownership behavior and commit**

Run: `swift test`

Expected: installed app grouping and running-app risk tests pass.

Run: `swift test`

Expected: exact bundle ownership, installed-owner exclusion, name-only risk, and shared-owner tests pass.

```bash
git add Sources/MacSweepCore/Scanning/ApplicationScanner.swift Sources/MacSweepCore/Scanning/OrphanScanner.swift Sources/MacSweepPlatform/Applications Tests/MacSweepCoreTests/ApplicationScannerTests.swift Tests/MacSweepCoreTests/OrphanScannerTests.swift
git commit -m "feat: detect application and orphaned resources"
```

## Task 6: Add Developer and Trash Scanners

**Files:**
- Create: `Sources/MacSweepCore/Scanning/DeveloperScanner.swift`
- Create: `Sources/MacSweepCore/Scanning/RuntimeAwareScanner.swift`
- Create: `Sources/MacSweepCore/Scanning/TrashScanner.swift`
- Test: `Tests/MacSweepCoreTests/DeveloperScannerTests.swift`
- Test: `Tests/MacSweepCoreTests/TrashScannerTests.swift`

- [ ] **Step 1: Write failing risk matrix tests**

```swift
import Foundation
import Testing
@testable import MacSweepCore

@Test(arguments: [
    ("xcode-derived-data", RiskLevel.safe, CleanupAction.permanentDelete),
    ("xcode-archives", RiskLevel.review, CleanupAction.moveToTrash),
    ("npm-cache", RiskLevel.safe, CleanupAction.permanentDelete),
    ("orbstack-data", RiskLevel.risky, CleanupAction.moveToTrash),
    ("docker-data", RiskLevel.risky, CleanupAction.moveToTrash)
])
func developerRuleRisk(ruleID: String, risk: RiskLevel, action: CleanupAction) {
    let rule = DeveloperRuleCatalog.rules(home: URL(fileURLWithPath: "/Users/test")).first { $0.id == ruleID }
    #expect(rule?.risk == risk)
    #expect(rule?.action == action)
}

@Test func activeRuntimeIsBlockedFromPlanning() async {
    let root = URL(fileURLWithPath: "/fixture/Group Containers")
    let rule = CleanupRule(id: "orbstack-data", displayName: "OrbStack data", root: root, relativePaths: ["HUAQ24HBR6.dev.orbstack"], category: .developerResources, risk: .risky, action: .moveToTrash, minimumAge: nil, explanation: "VM data")
    let fileSystem = ScannerFileSystem.fixture([root.appending(path: "HUAQ24HBR6.dev.orbstack").path: .directory(bytes: 500)])
    let scanner = RuntimeAwareScanner(id: "developer", base: RuleScanner(id: "rules", rules: [rule]), blockers: ["orbstack-data": "dev.orbstack"], isRunning: { _ in true })
    let result = await scanner.scan(context: ScanContext(fileSystem: fileSystem, now: Date()))
    #expect(result.candidates[0].permissionStatus == .blocked)
    #expect(result.candidates[0].isSelectedByDefault == false)
}

@Test func trashCandidateTargetsChildrenNotTrashRoot() {
    let trash = URL(fileURLWithPath: "/Users/test/.Trash")
    let child = trash.appending(path: "old.dmg")
    let candidate = TrashScanner.candidate(children: [(child, .fixture(bytes: 500))], trashURL: trash)
    #expect(candidate.risk == .risky)
    #expect(candidate.proposedAction == .permanentDelete)
    #expect(candidate.isSelectedByDefault == false)
    #expect(candidate.urls == [child])
    #expect(candidate.allowedRoots == [trash])
}
```

- [ ] **Step 2: Run the tests and verify RED**

Run: `swift test`

Expected: build fails because developer rules do not exist.

- [ ] **Step 3: Add the explicit developer catalog**

```swift
public enum DeveloperRuleCatalog {
    public static func rules(home: URL) -> [CleanupRule] {
        let library = home.appending(path: "Library")
        return [
            CleanupRule(id: "xcode-derived-data", displayName: "Xcode DerivedData", root: library.appending(path: "Developer/Xcode"), relativePaths: ["DerivedData"], category: .developerResources, risk: .safe, action: .permanentDelete, minimumAge: nil, explanation: "Reproducible Xcode build output"),
            CleanupRule(id: "xcode-archives", displayName: "Xcode Archives", root: library.appending(path: "Developer/Xcode"), relativePaths: ["Archives"], category: .developerResources, risk: .review, action: .moveToTrash, minimumAge: nil, explanation: "Archives may be needed for symbolication"),
            CleanupRule(id: "npm-cache", displayName: "npm cache", root: home.appending(path: ".npm"), relativePaths: ["_cacache"], category: .developerResources, risk: .safe, action: .permanentDelete, minimumAge: nil, explanation: "Package downloads can be fetched again"),
            CleanupRule(id: "orbstack-data", displayName: "OrbStack data", root: library.appending(path: "Group Containers"), relativePaths: ["HUAQ24HBR6.dev.orbstack"], category: .developerResources, risk: .risky, action: .moveToTrash, minimumAge: nil, explanation: "Contains virtual machines, images, containers, and volumes"),
            CleanupRule(id: "docker-data", displayName: "Docker Desktop data", root: library.appending(path: "Containers"), relativePaths: ["com.docker.docker"], category: .developerResources, risk: .risky, action: .moveToTrash, minimumAge: nil, explanation: "Contains images, containers, and volumes"),
            CleanupRule(id: "swiftpm-cache", displayName: "SwiftPM cache", root: home.appending(path: ".cache"), relativePaths: ["org.swift.swiftpm"], category: .developerResources, risk: .safe, action: .permanentDelete, minimumAge: nil, explanation: "Packages can be fetched again"),
            CleanupRule(id: "cocoapods-cache", displayName: "CocoaPods cache", root: library.appending(path: "Caches"), relativePaths: ["CocoaPods"], category: .developerResources, risk: .safe, action: .permanentDelete, minimumAge: nil, explanation: "Pods can be fetched again"),
            CleanupRule(id: "gradle-cache", displayName: "Gradle caches", root: home.appending(path: ".gradle"), relativePaths: ["caches"], category: .developerResources, risk: .safe, action: .permanentDelete, minimumAge: nil, explanation: "Dependencies and build metadata can be recreated"),
            CleanupRule(id: "go-build-cache", displayName: "Go build cache", root: home.appending(path: "Library/Caches"), relativePaths: ["go-build"], category: .developerResources, risk: .safe, action: .permanentDelete, minimumAge: nil, explanation: "Go build output can be recreated"),
            CleanupRule(id: "homebrew-downloads", displayName: "Homebrew downloads", root: library.appending(path: "Caches"), relativePaths: ["Homebrew/downloads"], category: .developerResources, risk: .safe, action: .permanentDelete, minimumAge: nil, explanation: "Formula downloads can be fetched again")
        ]
    }
}
```

Wrap risky runtime data so it is blocked while its owner is running:

```swift
public struct RuntimeAwareScanner: ResourceScanner {
    public let id: String
    let base: any ResourceScanner
    let blockers: [String: String]
    let isRunning: @Sendable (String) async -> Bool

    public init(id: String, base: any ResourceScanner, blockers: [String: String], isRunning: @escaping @Sendable (String) async -> Bool) {
        self.id = id; self.base = base; self.blockers = blockers; self.isRunning = isRunning
    }

    public func scan(context: ScanContext) async -> ScannerResult {
        let result = await base.scan(context: context)
        var candidates: [CleanupCandidate] = []
        for candidate in result.candidates {
            if let bundleID = blockers[candidate.resourceKind], await isRunning(bundleID) {
                candidates.append(candidate.withPermissionStatus(.blocked))
            } else {
                candidates.append(candidate)
            }
        }
        return ScannerResult(scannerID: id, candidates: candidates, failure: result.failure)
    }
}
```

Extend the table-driven test with `swiftpm-cache`, `cocoapods-cache`, `gradle-cache`, `go-build-cache`, and `homebrew-downloads`; each must expect `.safe` and `.permanentDelete`.

- [ ] **Step 4: Implement standalone Trash reporting**

```swift
public struct TrashScanner: ResourceScanner {
    public let id = "trash"
    public let trashURL: URL
    public init(trashURL: URL) { self.trashURL = trashURL }

    public func scan(context: ScanContext) async -> ScannerResult {
        do {
            let children = try await context.fileSystem.children(of: trashURL)
            let entries = try await children.asyncMap { child -> (URL, ScanEntry)? in
                guard let entry = try await context.fileSystem.inspect(child) else { return nil }
                return (child, entry)
            }.compactMap { $0 }
            return ScannerResult(scannerID: id, candidates: entries.isEmpty ? [] : [Self.candidate(children: entries, trashURL: trashURL)], failure: nil)
        } catch {
            return ScannerResult(scannerID: id, candidates: [], failure: ScannerFailure(scannerID: id, message: String(describing: error)))
        }
    }

    public static func candidate(children: [(URL, ScanEntry)], trashURL: URL) -> CleanupCandidate {
        CleanupCandidate(
            id: UUID(), displayName: "Trash", category: .trash, resourceKind: "trash",
            urls: children.map(\.0), allowedRoots: Array(repeating: trashURL, count: children.count),
            logicalBytes: children.reduce(0) { $0 + $1.1.logicalBytes }, allocatedBytes: children.reduce(0) { $0 + $1.1.allocatedBytes },
            evidence: [DiscoveryEvidence(kind: .explicitRule, detail: "Standalone Trash contents")],
            bundleIdentifier: nil, risk: .risky, proposedAction: .permanentDelete,
            isSelectedByDefault: false, fingerprints: children.map(\.1.fingerprint), permissionStatus: .available
        )
    }
}

private extension Array {
    func asyncMap<T: Sendable>(_ transform: @Sendable (Element) async throws -> T) async rethrows -> [T] {
        var values: [T] = []
        for element in self { values.append(try await transform(element)) }
        return values
    }
}
```

- [ ] **Step 5: Run scanner tests and commit**

Run: `swift test`

Expected: every developer rule has the specified risk and action.

Run: `swift test`

Expected: Trash remains separate, risky, and unselected.

```bash
git add Sources/MacSweepCore/Scanning/DeveloperScanner.swift Sources/MacSweepCore/Scanning/RuntimeAwareScanner.swift Sources/MacSweepCore/Scanning/TrashScanner.swift Tests/MacSweepCoreTests/DeveloperScannerTests.swift Tests/MacSweepCoreTests/TrashScannerTests.swift
git commit -m "feat: classify developer resources and Trash"
```

## Task 7: Plan and Execute Cleanup with Receipts

**Files:**
- Create: `Sources/MacSweepCore/Execution/CleanupPlanner.swift`
- Create: `Sources/MacSweepCore/Execution/CleanupExecutor.swift`
- Create: `Sources/MacSweepCore/Execution/CleanupReceipt.swift`
- Create: `Sources/MacSweepPlatform/Receipts/ReceiptStore.swift`
- Modify: `Sources/MacSweepPlatform/FileSystem/LocalFileSystem.swift`
- Test: `Tests/MacSweepCoreTests/CleanupPlannerTests.swift`
- Test: `Tests/MacSweepCoreTests/CleanupExecutorTests.swift`
- Test: `Tests/MacSweepPlatformTests/ReceiptStoreTests.swift`

- [ ] **Step 1: Write failing planner and executor safety tests**

```swift
import Foundation
import Testing
@testable import MacSweepCore

@Test func plannerRejectsReportOnlyAndMissingAcknowledgement() throws {
    let fixture = CandidateFixture.riskyReportOnly
    #expect(throws: CleanupPlanningError.self) {
        try CleanupPlanner().makePlan(snapshot: fixture.snapshot, selectedIDs: [fixture.candidate.id], riskAcknowledged: false)
    }
}

@Test func executorSkipsStaleFingerprintAndContinues() async {
    let fixture = ExecutorFixture.staleThenValid
    let report = await CleanupExecutor(fileSystem: fixture.fileSystem).execute(fixture.plan)
    #expect(report.outcomes[0].status == .skipped)
    #expect(report.outcomes[1].status == .succeeded)
    #expect(await fixture.fileSystem.removedPaths == ["/fixture/cache/valid"])
}

@Test func executorMovesReviewDataToTrash() async {
    let fixture = ExecutorFixture.reviewItem
    let report = await CleanupExecutor(fileSystem: fixture.fileSystem).execute(fixture.plan)
    #expect(report.outcomes[0].action == .moveToTrash)
    #expect(await fixture.fileSystem.trashedPaths == ["/fixture/support/app"])
}
```

Create `Tests/MacSweepCoreTests/TestSupport/ExecutionFixtures.swift` so every fixture referenced above is concrete:

```swift
import Foundation
@testable import MacSweepCore

actor FakeExecutionFileSystem: ExecutionFileSystem {
    enum Validation { case valid, stale, protected }
    let validation: [String: Validation]
    private(set) var removedPaths: [String] = []
    private(set) var trashedPaths: [String] = []

    init(validation: [String: Validation]) { self.validation = validation }

    func validateCurrentFingerprint(_ fingerprint: FileFingerprint, at url: URL, allowedRoot: URL) throws -> Int64 {
        switch validation[url.path, default: .valid] {
        case .valid: return 10
        case .stale: throw StaleResourceError(path: url.path)
        case .protected: throw PathSafetyError.protectedPath(url.path)
        }
    }

    func removeItem(at url: URL) { removedPaths.append(url.path) }
    func trashItem(at url: URL) -> URL? {
        trashedPaths.append(url.path)
        return URL(fileURLWithPath: "/Users/test/.Trash/\(url.lastPathComponent)")
    }
}

enum CandidateFixture {
    static let riskyReportOnly: (snapshot: ScanSnapshot, candidate: CleanupCandidate) = {
        let url = URL(fileURLWithPath: "/fixture/ambiguous")
        let fingerprint = FileFingerprint.fixture(url.path)
        let candidate = CleanupCandidate(id: UUID(), displayName: "Ambiguous", category: .orphanedResources, resourceKind: "orphan", urls: [url], allowedRoots: [URL(fileURLWithPath: "/fixture")], logicalBytes: 10, allocatedBytes: 10, evidence: [], bundleIdentifier: nil, risk: .risky, proposedAction: .reportOnly, isSelectedByDefault: false, fingerprints: [fingerprint], permissionStatus: .available)
        let snapshot = ScanSnapshot(id: UUID(), startedAt: .distantPast, completedAt: Date(), candidates: [candidate], completedScannerIDs: ["orphan"], failures: [])
        return (snapshot, candidate)
    }()
}

enum ExecutorFixture {
    static var staleThenValid: (fileSystem: FakeExecutionFileSystem, plan: CleanupPlan) {
        let stale = operation("/fixture/cache/stale", action: .permanentDelete)
        let valid = operation("/fixture/cache/valid", action: .permanentDelete)
        return (FakeExecutionFileSystem(validation: [stale.url.path: .stale]), plan([stale, valid]))
    }

    static var reviewItem: (fileSystem: FakeExecutionFileSystem, plan: CleanupPlan) {
        let item = operation("/fixture/support/app", action: .moveToTrash)
        return (FakeExecutionFileSystem(validation: [:]), plan([item]))
    }

    static var protectedAndStale: (fileSystem: FakeExecutionFileSystem, plan: CleanupPlan) {
        let protected = operation("/fixture/protected", action: .permanentDelete)
        let stale = operation("/fixture/stale", action: .permanentDelete)
        return (FakeExecutionFileSystem(validation: [protected.url.path: .protected, stale.url.path: .stale]), plan([protected, stale]))
    }

    private static func operation(_ path: String, action: CleanupAction) -> CleanupOperation {
        let url = URL(fileURLWithPath: path)
        return CleanupOperation(id: UUID(), candidateID: UUID(), url: url, allowedRoot: URL(fileURLWithPath: "/fixture"), fingerprint: .fixture(path), action: action, estimatedBytes: 10)
    }

    private static func plan(_ operations: [CleanupOperation]) -> CleanupPlan {
        CleanupPlan(id: UUID(), snapshotID: UUID(), createdAt: Date(), operations: operations, requiresRiskAcknowledgement: false)
    }
}
```

- [ ] **Step 2: Run tests and verify RED**

Run: `swift test`

Expected: build fails because planner and execution types are missing.

- [ ] **Step 3: Implement cleanup planning with risk and path checks**

```swift
public enum CleanupPlanningError: Error, Equatable {
    case candidateMissing(UUID)
    case reportOnly(UUID)
    case riskAcknowledgementRequired
    case fingerprintCountMismatch(UUID)
    case unavailable(UUID)
}

public struct CleanupPlanner: Sendable {
    public init() {}

    public func makePlan(snapshot: ScanSnapshot, selectedIDs: Set<UUID>, riskAcknowledged: Bool) throws -> CleanupPlan {
        let selected = try selectedIDs.map { id in
            guard let candidate = snapshot.candidates.first(where: { $0.id == id }) else { throw CleanupPlanningError.candidateMissing(id) }
            guard candidate.proposedAction != .reportOnly else { throw CleanupPlanningError.reportOnly(id) }
            guard candidate.permissionStatus == .available else { throw CleanupPlanningError.unavailable(id) }
            guard candidate.urls.count == candidate.fingerprints.count,
                  candidate.urls.count == candidate.allowedRoots.count else { throw CleanupPlanningError.fingerprintCountMismatch(id) }
            return candidate
        }
        let needsRisk = selected.contains { $0.risk == .risky }
        guard needsRisk == false || riskAcknowledged else { throw CleanupPlanningError.riskAcknowledgementRequired }
        let rawOperations = try selected.flatMap { candidate -> [CleanupOperation] in
            return candidate.urls.indices.map { index in
                CleanupOperation(id: UUID(), candidateID: candidate.id, url: candidate.urls[index], allowedRoot: candidate.allowedRoots[index], fingerprint: candidate.fingerprints[index], action: candidate.proposedAction, estimatedBytes: candidate.allocatedBytes / Int64(max(candidate.urls.count, 1)))
            }
        }
        let acceptedPaths = Set(PathDeduplicator.leafOperations(from: rawOperations.map(\.url)).map { $0.standardizedFileURL.path })
        var seen: Set<String> = []
        let operations = rawOperations.filter { operation in
            let path = operation.url.standardizedFileURL.path
            return acceptedPaths.contains(path) && seen.insert(path).inserted
        }
        return CleanupPlan(id: UUID(), snapshotID: snapshot.id, createdAt: Date(), operations: operations, requiresRiskAcknowledgement: needsRisk)
    }
}
```

- [ ] **Step 4: Implement sequential execution and exact outcomes**

```swift
public struct StaleResourceError: LocalizedError, Sendable {
    public let path: String
    public var errorDescription: String? { "Resource changed after scanning: \(path)" }
}

public protocol ExecutionFileSystem: Sendable {
    func validateCurrentFingerprint(_ fingerprint: FileFingerprint, at url: URL, allowedRoot: URL) async throws -> Int64
    func removeItem(at url: URL) async throws
    func trashItem(at url: URL) async throws -> URL?
}

public enum CleanupOutcomeStatus: String, Codable, Sendable { case succeeded, skipped, failed }

public struct CleanupErrorInfo: Codable, Hashable, Sendable {
    public let domain: String
    public let code: Int
    public let message: String
    public init(_ error: Error) {
        let value = error as NSError
        domain = value.domain; code = value.code; message = value.localizedDescription
    }
    public init(domain: String, code: Int, message: String) {
        self.domain = domain; self.code = code; self.message = message
    }
}

public struct CleanupOutcome: Codable, Hashable, Sendable {
    public let operationID: UUID
    public let originalURL: URL
    public let resultingTrashURL: URL?
    public let action: CleanupAction
    public let estimatedBytes: Int64
    public let actualReclaimedBytes: Int64
    public let status: CleanupOutcomeStatus
    public let error: CleanupErrorInfo?
    public init(operationID: UUID, originalURL: URL, resultingTrashURL: URL?, action: CleanupAction, estimatedBytes: Int64, actualReclaimedBytes: Int64, status: CleanupOutcomeStatus, error: CleanupErrorInfo?) {
        self.operationID = operationID; self.originalURL = originalURL; self.resultingTrashURL = resultingTrashURL
        self.action = action; self.estimatedBytes = estimatedBytes; self.actualReclaimedBytes = actualReclaimedBytes; self.status = status; self.error = error
    }
}

public struct CleanupReport: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let planID: UUID
    public let startedAt: Date
    public let completedAt: Date
    public let outcomes: [CleanupOutcome]
    public init(id: UUID, planID: UUID, startedAt: Date, completedAt: Date, outcomes: [CleanupOutcome]) {
        self.id = id; self.planID = planID; self.startedAt = startedAt; self.completedAt = completedAt; self.outcomes = outcomes
    }
}

public actor CleanupExecutor {
    private let fileSystem: any ExecutionFileSystem

    public init(fileSystem: any ExecutionFileSystem) { self.fileSystem = fileSystem }

    public func execute(_ plan: CleanupPlan) async -> CleanupReport {
        let startedAt = Date()
        var outcomes: [CleanupOutcome] = []
        for operation in plan.operations {
            guard Task.isCancelled == false else { break }
            do {
                let currentBytes = try await fileSystem.validateCurrentFingerprint(operation.fingerprint, at: operation.url, allowedRoot: operation.allowedRoot)
                let trashURL = operation.action == .moveToTrash ? try await fileSystem.trashItem(at: operation.url) : nil
                if operation.action == .permanentDelete { try await fileSystem.removeItem(at: operation.url) }
                outcomes.append(CleanupOutcome(operationID: operation.id, originalURL: operation.url, resultingTrashURL: trashURL, action: operation.action, estimatedBytes: operation.estimatedBytes, actualReclaimedBytes: operation.action == .permanentDelete ? currentBytes : 0, status: .succeeded, error: nil))
            } catch let error as StaleResourceError {
                outcomes.append(CleanupOutcome(operationID: operation.id, originalURL: operation.url, resultingTrashURL: nil, action: operation.action, estimatedBytes: operation.estimatedBytes, actualReclaimedBytes: 0, status: .skipped, error: CleanupErrorInfo(error)))
            } catch {
                outcomes.append(CleanupOutcome(operationID: operation.id, originalURL: operation.url, resultingTrashURL: nil, action: operation.action, estimatedBytes: operation.estimatedBytes, actualReclaimedBytes: 0, status: .failed, error: CleanupErrorInfo(error)))
            }
        }
        return CleanupReport(id: UUID(), planID: plan.id, startedAt: startedAt, completedAt: Date(), outcomes: outcomes)
    }
}
```

Add production fingerprint validation to `LocalFileSystem` before exposing mutation methods to the executor:

```swift
extension LocalFileSystem: ExecutionFileSystem {
    public func validateCurrentFingerprint(_ fingerprint: FileFingerprint, at url: URL, allowedRoot: URL) throws -> Int64 {
        var component = url.standardizedFileURL
        while component.path != allowedRoot.standardizedFileURL.path {
            let values = try component.resourceValues(forKeys: [.isSymbolicLinkKey])
            guard values.isSymbolicLink != true else { throw PathSafetyError.symbolicLink(component.path) }
            let parent = component.deletingLastPathComponent()
            guard parent.path != component.path else { throw PathSafetyError.outsideAllowedRoot(url.path) }
            component = parent
        }
        let current = try metadata(at: url)
        let validator = PathSafetyValidator(homeDirectory: FileManager.default.homeDirectoryForCurrentUser)
        let entryType: ValidatedEntryType = switch current.type {
        case .regularFile: .regularFile
        case .directory: .directory
        case .symbolicLink: .symbolicLink
        case .other: .other
        }
        try validator.validate(path: current.canonicalURL, allowedRoot: allowedRoot, metadata: entryType)
        guard current.fingerprint == fingerprint else { throw StaleResourceError(path: url.path) }
        return current.allocatedBytes
    }
}
```

- [ ] **Step 5: Add atomic JSON receipt storage**

```swift
public struct CleanupReceipt: Codable, Identifiable, Sendable {
    public let id: UUID
    public let appVersion: String
    public let snapshotID: UUID
    public let report: CleanupReport
    public init(id: UUID, appVersion: String, snapshotID: UUID, report: CleanupReport) {
        self.id = id; self.appVersion = appVersion; self.snapshotID = snapshotID; self.report = report
    }
}

public actor ReceiptStore {
    private let directory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(directory: URL) {
        self.directory = directory
        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    public func write(_ receipt: CleanupReceipt) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appending(path: receipt.id.uuidString).appendingPathExtension("json")
        try encoder.encode(receipt).write(to: destination, options: .atomic)
        return destination
    }

    public func readAll() -> [CleanupReceipt] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { $0.pathExtension == "json" }.compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? decoder.decode(CleanupReceipt.self, from: data)
        }.sorted { $0.report.completedAt > $1.report.completedAt }
    }
}
```

- [ ] **Step 6: Verify all execution branches and commit**

Run: `swift test`

Expected: report-only, risk acknowledgement, fingerprint count, and nested-path tests pass.

Run: `swift test`

Expected: permanent delete, Trash move, stale skip, failure continuation, and cancellation tests pass.

Run: `swift test`

Expected: atomic write and round-trip decode tests pass.

```bash
git add Sources/MacSweepCore/Execution Sources/MacSweepPlatform/FileSystem/LocalFileSystem.swift Sources/MacSweepPlatform/Receipts Tests/MacSweepCoreTests/CleanupPlannerTests.swift Tests/MacSweepCoreTests/CleanupExecutorTests.swift Tests/MacSweepCoreTests/TestSupport/ExecutionFixtures.swift Tests/MacSweepPlatformTests/ReceiptStoreTests.swift
git commit -m "feat: execute validated cleanup plans"
```

## Task 8: Coordinate Scans and Drive Observable App State

**Files:**
- Create: `Sources/MacSweepCore/Coordination/ScanCoordinator.swift`
- Create: `Sources/MacSweepUI/State/AppEnvironment.swift`
- Create: `Sources/MacSweepUI/State/AppStore.swift`
- Create: `Sources/MacSweepUI/Formatting/ByteCountFormatter.swift`
- Test: `Tests/MacSweepCoreTests/ScanCoordinatorTests.swift`
- Test: `Tests/MacSweepUITests/AppStoreTests.swift`

- [ ] **Step 1: Write failing coordinator and state tests**

```swift
import Testing
@testable import MacSweepCore

@Test func coordinatorPublishesPartialSnapshotWithoutDroppingSuccesses() async {
    let coordinator = ScanCoordinator(scanners: [FixtureScanner.success("cache"), FixtureScanner.failure("apps")], maxConcurrent: 2)
    var events: [ScanEvent] = []
    for await event in coordinator.events(context: .fixture) { events.append(event) }
    let snapshot = try #require(events.compactMap(\.snapshot).last)
    #expect(snapshot.candidates.count == 1)
    #expect(snapshot.failures.map(\.scannerID) == ["apps"])
    #expect(snapshot.isPartial)
}
```

Create `Tests/MacSweepCoreTests/TestSupport/FixtureScanner.swift`:

```swift
import Foundation
@testable import MacSweepCore

struct FixtureScanner: ResourceScanner {
    let id: String
    let result: ScannerResult

    static func success(_ id: String) -> FixtureScanner {
        let url = URL(fileURLWithPath: "/fixture/\(id)")
        let candidate = CleanupCandidate(id: UUID(), displayName: id, category: .cachesAndLogs, resourceKind: id, urls: [url], allowedRoots: [URL(fileURLWithPath: "/fixture")], logicalBytes: 10, allocatedBytes: 10, evidence: [], bundleIdentifier: nil, risk: .safe, proposedAction: .permanentDelete, isSelectedByDefault: true, fingerprints: [.fixture(url.path)], permissionStatus: .available)
        return FixtureScanner(id: id, result: ScannerResult(scannerID: id, candidates: [candidate], failure: nil))
    }

    static func failure(_ id: String) -> FixtureScanner {
        FixtureScanner(id: id, result: ScannerResult(scannerID: id, candidates: [], failure: ScannerFailure(scannerID: id, message: "denied")))
    }

    func scan(context: ScanContext) async -> ScannerResult { result }
}

extension ScanContext {
    static var fixture: ScanContext {
        ScanContext(fileSystem: ScannerFileSystem.fixture([:]), now: Date())
    }
}
```

```swift
import Testing
@testable import MacSweepUI

@MainActor @Test func appStoreStartsWithSafeDefaultsSelected() async {
    let environment = AppEnvironment.fixture(snapshot: .mixedRiskFixture)
    let store = AppStore(environment: environment)
    await store.scan()
    #expect(store.selectedCandidateIDs == Set([ScanSnapshot.mixedRiskFixture.candidates[0].id]))
    #expect(store.phase == .results)
}
```

- [ ] **Step 2: Run tests and verify RED**

Run: `swift test`

Expected: build fails because coordinator events are absent.

- [ ] **Step 3: Implement bounded scan events**

```swift
public enum ScanEvent: Sendable {
    case started(totalScanners: Int)
    case scannerCompleted(id: String, completed: Int, total: Int)
    case finished(ScanSnapshot)

    public var snapshot: ScanSnapshot? {
        if case .finished(let value) = self { return value }
        return nil
    }
}

public struct ScanCoordinator: Sendable {
    public let scanners: [any ResourceScanner]
    public let maxConcurrent: Int
    public init(scanners: [any ResourceScanner], maxConcurrent: Int) { self.scanners = scanners; self.maxConcurrent = maxConcurrent }

    public func events(context: ScanContext) -> AsyncStream<ScanEvent> {
        AsyncStream { continuation in
            let task = Task {
                let startedAt = Date()
                continuation.yield(.started(totalScanners: scanners.count))
                var results: [ScannerResult] = []
                for batchStart in stride(from: 0, to: scanners.count, by: max(maxConcurrent, 1)) {
                    let batch = Array(scanners[batchStart..<min(batchStart + max(maxConcurrent, 1), scanners.count)])
                    let batchResults = await withTaskGroup(of: ScannerResult.self, returning: [ScannerResult].self) { group in
                        for scanner in batch { group.addTask { await scanner.scan(context: context) } }
                        var values: [ScannerResult] = []
                        for await value in group { values.append(value) }
                        return values
                    }
                    results.append(contentsOf: batchResults)
                    for result in batchResults { continuation.yield(.scannerCompleted(id: result.scannerID, completed: results.count, total: scanners.count)) }
                }
                let snapshot = ScanSnapshot(id: UUID(), startedAt: startedAt, completedAt: Date(), candidates: results.flatMap(\.candidates), completedScannerIDs: Set(results.filter { $0.failure == nil }.map(\.scannerID)), failures: results.compactMap(\.failure))
                continuation.yield(.finished(snapshot))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
```

- [ ] **Step 4: Implement `AppStore` state transitions**

```swift
// Sources/MacSweepUI/State/AppEnvironment.swift
import Foundation
import MacSweepCore

public struct AppEnvironment: Sendable {
    public let scanEvents: @Sendable () -> AsyncStream<ScanEvent>
    public let makePlan: @Sendable (ScanSnapshot, Set<UUID>, Bool) throws -> CleanupPlan
    public let execute: @Sendable (CleanupPlan) async -> CleanupReport
    public let writeReceipt: @Sendable (ScanSnapshot, CleanupReport) async throws -> Void
    public let freeDiskBytes: @Sendable () async -> Int64
    public let loadReceipts: @Sendable () async -> [CleanupReceipt]

    public init(
        scanEvents: @escaping @Sendable () -> AsyncStream<ScanEvent>,
        makePlan: @escaping @Sendable (ScanSnapshot, Set<UUID>, Bool) throws -> CleanupPlan,
        execute: @escaping @Sendable (CleanupPlan) async -> CleanupReport,
        writeReceipt: @escaping @Sendable (ScanSnapshot, CleanupReport) async throws -> Void,
        freeDiskBytes: @escaping @Sendable () async -> Int64,
        loadReceipts: @escaping @Sendable () async -> [CleanupReceipt]
    ) {
        self.scanEvents = scanEvents
        self.makePlan = makePlan
        self.execute = execute
        self.writeReceipt = writeReceipt
        self.freeDiskBytes = freeDiskBytes
        self.loadReceipts = loadReceipts
    }

    public static func empty() -> AppEnvironment {
        AppEnvironment(
            scanEvents: { AsyncStream { $0.finish() } },
            makePlan: { _, _, _ in throw CleanupPlanningError.candidateMissing(UUID()) },
            execute: { plan in CleanupReport(id: UUID(), planID: plan.id, startedAt: Date(), completedAt: Date(), outcomes: []) },
            writeReceipt: { _, _ in },
            freeDiskBytes: { 0 },
            loadReceipts: { [] }
        )
    }
}
```

```swift
// Sources/MacSweepUI/State/AppStore.swift
import Combine
import Foundation
import MacSweepCore

@MainActor
public final class AppStore: ObservableObject {
    public enum Phase: Equatable { case idle, scanning, results, confirming, cleaning, completed }

    @Published public private(set) var phase: Phase = .idle
    @Published public private(set) var snapshot: ScanSnapshot?
    @Published public var selectedCandidateIDs: Set<UUID> = []
    @Published public private(set) var progressText = ""
    @Published public private(set) var cleanupReport: CleanupReport?

    private let environment: AppEnvironment
    private var operationTask: Task<Void, Never>?

    public init(environment: AppEnvironment) { self.environment = environment }

    public func startScan() {
        guard phase != .cleaning else { return }
        operationTask?.cancel()
        operationTask = Task { await scan() }
    }

    public func scan() async {
        phase = .scanning
        freeDiskBytes = await environment.freeDiskBytes()
        selectedCandidateIDs = []
        for await event in environment.scanEvents() {
            switch event {
            case .started(let total): progressText = "Scanning 0 of \(total)"
            case .scannerCompleted(_, let completed, let total): progressText = "Scanning \(completed) of \(total)"
            case .finished(let value):
                snapshot = value
                selectedCandidateIDs = Set(value.candidates.filter(\.isSelectedByDefault).map(\.id))
                phase = .results
            }
        }
    }

    public func cancelCurrentOperation() {
        operationTask?.cancel()
        operationTask = nil
        if phase == .scanning { phase = snapshot == nil ? .idle : .results }
    }
}
```

Create `Tests/MacSweepUITests/TestSupport/UIFixtures.swift` with the shared snapshot and environment used by presentation and flow tests:

```swift
import Foundation
@testable import MacSweepCore
@testable import MacSweepUI

extension ScanSnapshot {
    static let mixedRiskFixture: ScanSnapshot = {
        func candidate(_ name: String, category: ResourceCategory, risk: RiskLevel, action: CleanupAction, selected: Bool) -> CleanupCandidate {
            let url = URL(fileURLWithPath: "/fixture/\(name.replacingOccurrences(of: " ", with: "-"))")
            return CleanupCandidate(id: UUID(), displayName: name, category: category, resourceKind: name, urls: [url], allowedRoots: [URL(fileURLWithPath: "/fixture")], logicalBytes: 100, allocatedBytes: 100, evidence: [], bundleIdentifier: nil, risk: risk, proposedAction: action, isSelectedByDefault: selected, fingerprints: [FileFingerprint(canonicalPath: url.path, resourceIdentifier: url.path, modificationDate: .distantPast, fileType: "directory")], permissionStatus: .available)
        }
        return ScanSnapshot(id: UUID(), startedAt: .distantPast, completedAt: Date(), candidates: [
            candidate("Browser caches", category: .cachesAndLogs, risk: .safe, action: .permanentDelete, selected: true),
            candidate("Kiro leftovers", category: .orphanedResources, risk: .review, action: .moveToTrash, selected: false),
            candidate("OrbStack data", category: .developerResources, risk: .risky, action: .moveToTrash, selected: false)
        ], completedScannerIDs: ["fixture"], failures: [])
    }()

}

extension AppEnvironment {
    static func fixture(snapshot: ScanSnapshot) -> AppEnvironment {
        AppEnvironment(
            scanEvents: { AsyncStream { stream in stream.yield(.finished(snapshot)); stream.finish() } },
            makePlan: { snapshot, ids, acknowledged in try CleanupPlanner().makePlan(snapshot: snapshot, selectedIDs: ids, riskAcknowledged: acknowledged) },
            execute: { plan in CleanupReport(id: UUID(), planID: plan.id, startedAt: Date(), completedAt: Date(), outcomes: []) },
            writeReceipt: { _, _ in },
            freeDiskBytes: { 1000 },
            loadReceipts: { [] }
        )
    }
}
```

- [ ] **Step 5: Add deterministic byte formatting**

```swift
public enum DiskByteFormatter {
    public static func string(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: bytes)
    }
}
```

- [ ] **Step 6: Verify state transitions and commit**

Run: `swift test`

Expected: bounded completion, partial snapshot, cancellation, and deterministic merge tests pass.

Run: `swift test`

Expected: idle, scanning, results, safe default selection, cancellation, and stale snapshot reset tests pass.

```bash
git add Sources/MacSweepCore/Coordination Sources/MacSweepUI/State Sources/MacSweepUI/Formatting Tests/MacSweepCoreTests/ScanCoordinatorTests.swift Tests/MacSweepUITests/AppStoreTests.swift
git commit -m "feat: coordinate scans and app state"
```

## Task 9: Build the Approved Popover and Sidebar-Table UI

**Files:**
- Modify: `Sources/MacSweepApp/MacSweepApp.swift`
- Modify: `Sources/MacSweepUI/State/AppStore.swift`
- Create: `Sources/MacSweepUI/Views/MenuBarPopoverView.swift`
- Create: `Sources/MacSweepUI/Views/CleanerWindowView.swift`
- Create: `Sources/MacSweepUI/Views/CandidateTableView.swift`
- Create: `Sources/MacSweepUI/Views/ConfirmationSheet.swift`
- Create: `Sources/MacSweepUI/Views/CompletionView.swift`
- Test: `Tests/MacSweepUITests/PresentationModelTests.swift`

- [ ] **Step 1: Write failing presentation-model tests**

```swift
import Testing
@testable import MacSweepUI

@Test func tableFilterCombinesCategoryRiskAndSearch() {
    let candidates = ScanSnapshot.mixedRiskFixture.candidates
    let filter = CandidateFilter(category: .orphanedResources, risks: [.review], searchText: "Kiro")
    #expect(filter.apply(to: candidates).map(\.displayName) == ["Kiro leftovers"])
}

@Test func confirmationSummarySeparatesActions() {
    let summary = ConfirmationSummary(candidates: ScanSnapshot.mixedRiskFixture.candidates)
    #expect(summary.permanentDelete.count == 1)
    #expect(summary.moveToTrash.count == 2)
    #expect(summary.risky.count == 1)
}
```

- [ ] **Step 2: Run presentation tests and verify RED**

Run: `swift test`

Expected: build fails because filter and summary types are missing.

- [ ] **Step 3: Implement filter and confirmation values**

```swift
public struct CandidateFilter: Sendable {
    public let category: ResourceCategory?
    public let risks: Set<RiskLevel>
    public let searchText: String

    public func apply(to candidates: [CleanupCandidate]) -> [CleanupCandidate] {
        candidates.filter { candidate in
            (category == nil || candidate.category == category) &&
            (risks.isEmpty || risks.contains(candidate.risk)) &&
            (searchText.isEmpty || candidate.displayName.localizedCaseInsensitiveContains(searchText))
        }
    }
}

public struct ConfirmationSummary: Sendable {
    public let permanentDelete: [CleanupCandidate]
    public let moveToTrash: [CleanupCandidate]
    public let risky: [CleanupCandidate]

    public init(candidates: [CleanupCandidate]) {
        permanentDelete = candidates.filter { $0.proposedAction == .permanentDelete }
        moveToTrash = candidates.filter { $0.proposedAction == .moveToTrash }
        risky = candidates.filter { $0.risk == .risky }
    }
}
```

Extend `AppStore` with the exact presentation and cleanup API consumed by the views:

```swift
@Published public private(set) var freeDiskBytes: Int64 = 0
@Published public private(set) var errorMessage: String?
@Published public private(set) var receipts: [CleanupReceipt] = []

public var candidates: [CleanupCandidate] { snapshot?.candidates ?? [] }
public var selectedCandidates: [CleanupCandidate] { candidates.filter { selectedCandidateIDs.contains($0.id) } }
public var reclaimableText: String { DiskByteFormatter.string(candidates.reduce(0) { $0 + $1.allocatedBytes }) }
public var freeSpaceText: String { "\(DiskByteFormatter.string(freeDiskBytes)) free" }
public var safeTotalText: String { DiskByteFormatter.string(candidates.filter { $0.risk == .safe }.reduce(0) { $0 + $1.allocatedBytes }) }
public var reviewTotalText: String { DiskByteFormatter.string(candidates.filter { $0.risk != .safe }.reduce(0) { $0 + $1.allocatedBytes }) }

public func selectAllSafe() {
    selectedCandidateIDs = Set(candidates.filter { $0.risk == .safe && $0.proposedAction != .reportOnly }.map(\.id))
}

public func loadHistory() async {
    receipts = await environment.loadReceipts()
}

public func beginConfirmation() {
    guard selectedCandidateIDs.isEmpty == false else { return }
    phase = .confirming
}

public func confirmCleanup(riskAcknowledged: Bool) async {
    guard let snapshot else { return }
    do {
        let plan = try environment.makePlan(snapshot, selectedCandidateIDs, riskAcknowledged)
        phase = .cleaning
        let report = await environment.execute(plan)
        try await environment.writeReceipt(snapshot, report)
        receipts = await environment.loadReceipts()
        cleanupReport = report
        freeDiskBytes = await environment.freeDiskBytes()
        phase = .completed
    } catch {
        errorMessage = String(describing: error)
        phase = .results
    }
}
```

- [ ] **Step 4: Build the compact menu bar popover**

```swift
public struct MenuBarPopoverView: View {
    @ObservedObject var store: AppStore
    let openWindow: () -> Void

    public var body: some View {
        VStack(spacing: 0) {
            HStack { Text("MacSweep").font(.headline); Spacer(); Text(store.freeSpaceText).foregroundStyle(.secondary) }
                .padding(14)
            Divider()
            VStack(spacing: 8) {
                Text(store.reclaimableText).font(.system(size: 30, weight: .semibold))
                Text("available to clean").foregroundStyle(.secondary)
                HStack { LabeledContent("Safe", value: store.safeTotalText); LabeledContent("Review", value: store.reviewTotalText) }
                Button(store.phase == .scanning ? "Scanning…" : "Scan Again") { store.startScan() }
                    .buttonStyle(.borderedProminent).disabled(store.phase == .scanning || store.phase == .cleaning)
            }.padding(18)
            Divider()
            Button("Open Details", action: openWindow).buttonStyle(.plain).padding(12)
        }
        .frame(width: 320)
    }
}

public struct MenuBarSceneContent: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var store: AppStore
    public init(store: AppStore) { self.store = store }

    public var body: some View {
        MenuBarPopoverView(store: store) { openWindow(id: "cleaner") }
    }
}
```

- [ ] **Step 5: Build the sidebar, table, inspector, and sheets**

Implement the window shell and table with these complete view boundaries:

```swift
public enum CleanerSection: String, CaseIterable, Identifiable {
    case overview = "Overview", caches = "Caches & Logs", applications = "Applications"
    case orphans = "Orphaned Resources", developer = "Developer Resources", trash = "Trash", history = "Cleanup History"
    public var id: String { rawValue }
}

public struct CleanerWindowView: View {
    @ObservedObject var store: AppStore
    @State private var section: CleanerSection? = .overview
    @State private var searchText = ""
    @State private var selectedRisk: Set<RiskLevel> = []
    @State private var inspectedCandidateID: UUID?
    public init(store: AppStore) { self.store = store }

    public var body: some View {
        NavigationSplitView {
            List(CleanerSection.allCases, selection: $section) { Text($0.rawValue).tag($0) }
                .navigationTitle("MacSweep")
        } detail: {
            VStack(spacing: 0) {
                if store.snapshot?.isPartial == true {
                    Label("Some categories could not be scanned. Open the inspector for details.", systemImage: "exclamationmark.triangle").padding(8)
                }
                CandidateTableView(store: store, section: section ?? .overview, searchText: searchText, selectedRisk: selectedRisk, inspectedCandidateID: $inspectedCandidateID)
            }
                .searchable(text: $searchText)
                .toolbar {
                    Button("Scan Again") { store.startScan() }
                    Menu("Risk") {
                        ForEach(RiskLevel.allCases, id: \.self) { risk in
                            Toggle(risk.rawValue.capitalized, isOn: Binding(get: { selectedRisk.contains(risk) }, set: { enabled in if enabled { selectedRisk.insert(risk) } else { selectedRisk.remove(risk) } }))
                        }
                    }
                    Button("Clean Selected") { store.beginConfirmation() }.disabled(canClean == false)
                }
        }
        .frame(minWidth: 860, minHeight: 560)
        .sheet(isPresented: Binding(get: { store.phase == .confirming }, set: { presented in if presented == false { store.cancelConfirmation() } })) {
            ConfirmationSheet(store: store)
        }
        .sheet(item: Binding(get: { store.phase == .completed ? store.cleanupReport : nil }, set: { _ in store.dismissCompletion() })) {
            CompletionView(report: $0)
        }
    }

    private var canClean: Bool {
        store.phase == .results && store.selectedCandidateIDs.isEmpty == false &&
        store.selectedCandidates.allSatisfy { $0.proposedAction != .reportOnly }
    }
}

public struct CandidateTableView: View {
    @ObservedObject var store: AppStore
    let section: CleanerSection
    let searchText: String
    let selectedRisk: Set<RiskLevel>
    @Binding var inspectedCandidateID: UUID?

    private var rows: [CleanupCandidate] {
        let category: ResourceCategory? = switch section {
        case .caches: .cachesAndLogs
        case .applications: .applications
        case .orphans: .orphanedResources
        case .developer: .developerResources
        case .trash: .trash
        case .overview, .history: nil
        }
        return CandidateFilter(category: category, risks: selectedRisk, searchText: searchText).apply(to: store.candidates).sorted { $0.allocatedBytes > $1.allocatedBytes }
    }

    public var body: some View {
        HSplitView {
            Table(rows, selection: $inspectedCandidateID) {
                TableColumn("") { candidate in Toggle("", isOn: selection(candidate.id)).labelsHidden() }.width(34)
                TableColumn("Name", value: \.displayName)
                TableColumn("Risk") { Text(candidateRisk($0)) }.width(90)
                TableColumn("Size") { Text(DiskByteFormatter.string($0.allocatedBytes)) }.width(90)
            }
            if let candidate = rows.first(where: { $0.id == inspectedCandidateID }) {
                CandidateInspectorView(candidate: candidate).frame(minWidth: 240, idealWidth: 280)
            }
        }
        .frame(minWidth: 620)
    }

    private func selection(_ id: UUID) -> Binding<Bool> {
        Binding(get: { store.selectedCandidateIDs.contains(id) }, set: { selected in
            if selected { store.selectedCandidateIDs.insert(id) } else { store.selectedCandidateIDs.remove(id) }
        })
    }

    private func candidateRisk(_ candidate: CleanupCandidate) -> String { candidate.risk.rawValue.capitalized }
}

public struct CandidateInspectorView: View {
    let candidate: CleanupCandidate
    public var body: some View {
        Form {
            LabeledContent("Risk", value: candidate.risk.rawValue.capitalized)
            LabeledContent("Action", value: candidate.proposedAction.rawValue)
            LabeledContent("Size", value: DiskByteFormatter.string(candidate.allocatedBytes))
            Section("Evidence") { ForEach(candidate.evidence, id: \.self) { Text($0.detail) } }
            Section("Paths") { ForEach(candidate.urls, id: \.self) { Text($0.path).textSelection(.enabled) } }
        }.formStyle(.grouped)
    }
}
```

The cleanup button must be disabled unless all conditions are true:

```swift
private var canClean: Bool {
    store.phase == .results && store.selectedCandidateIDs.isEmpty == false &&
    store.selectedCandidates.allSatisfy { $0.proposedAction != .reportOnly }
}
```

The confirmation sheet must show permanent deletion, move-to-Trash, and risky acknowledgement as separate sections. Bind the final command to `store.confirmCleanup(riskAcknowledged:)`; never call a filesystem gateway from a view.

```swift
public struct ConfirmationSheet: View {
    @ObservedObject var store: AppStore
    @State private var riskAcknowledged = false

    public var body: some View {
        let summary = ConfirmationSummary(candidates: store.selectedCandidates)
        VStack(alignment: .leading, spacing: 16) {
            Text("Confirm Cleanup").font(.title2.bold())
            if summary.permanentDelete.isEmpty == false { Label("Permanently delete \(summary.permanentDelete.count) cache or log items", systemImage: "trash.slash") }
            if summary.moveToTrash.isEmpty == false { Label("Move \(summary.moveToTrash.count) items to Trash", systemImage: "trash") }
            if summary.risky.isEmpty == false { Toggle("I understand the selected risky resources may contain user data", isOn: $riskAcknowledged) }
            HStack { Button("Cancel") { store.cancelConfirmation() }; Spacer(); Button("Clean Selected") { Task { await store.confirmCleanup(riskAcknowledged: riskAcknowledged) } }.buttonStyle(.borderedProminent).disabled(summary.risky.isEmpty == false && riskAcknowledged == false) }
        }
        .padding(22).frame(width: 480)
    }
}

public struct CompletionView: View {
    let report: CleanupReport
    public var body: some View {
        VStack {
            Text(DiskByteFormatter.string(report.outcomes.reduce(0) { $0 + $1.actualReclaimedBytes })).font(.title.bold())
            Text("actually reclaimed").foregroundStyle(.secondary)
            List(report.outcomes, id: \.operationID) { outcome in
                HStack { Text(outcome.originalURL.lastPathComponent); Spacer(); Text(outcome.status.rawValue.capitalized) }
            }
        }
        .navigationTitle(report.outcomes.contains(where: { $0.status != .succeeded }) ? "Cleanup Partially Completed" : "Cleanup Completed")
    }
}
```

Add `cancelConfirmation()` to `AppStore`:

```swift
public func cancelConfirmation() {
    if phase == .confirming { phase = .results }
}

public func dismissCompletion() {
    if phase == .completed { phase = .results }
}
```

- [ ] **Step 6: Wire scenes in the composition root**

```swift
@main
struct MacSweepApp: App {
    @StateObject private var store = AppStore(environment: .empty())

    var body: some Scene {
        MenuBarExtra("MacSweep", systemImage: "externaldrive.badge.checkmark") {
            MenuBarSceneContent(store: store)
        }
        .menuBarExtraStyle(.window)

        Window("MacSweep", id: "cleaner") {
            CleanerWindowView(store: store)
        }
        .defaultSize(width: 980, height: 640)

    }
}
```

- [ ] **Step 7: Verify presentation models and compile UI**

Run: `swift test`

Expected: filter, sorting, confirmation grouping, and button-state tests pass.

Run: `swift build`

Expected: all SwiftUI scenes compile without warnings.

- [ ] **Step 8: Commit the primary UI**

```bash
git add Sources/MacSweepApp/MacSweepApp.swift Sources/MacSweepUI/Views Tests/MacSweepUITests/PresentationModelTests.swift
git commit -m "feat: add MacSweep menu bar and cleaner UI"
```

## Task 10: Add Permissions, Settings, and Cleanup History

**Files:**
- Create: `Sources/MacSweepPlatform/Permissions/SystemSettingsGateway.swift`
- Create: `Sources/MacSweepPlatform/Settings/LaunchAtLoginGateway.swift`
- Create: `Sources/MacSweepUI/State/SettingsModel.swift`
- Create: `Sources/MacSweepUI/Views/SettingsView.swift`
- Create: `Sources/MacSweepUI/Views/HistoryView.swift`
- Modify: `Sources/MacSweepUI/Views/CleanerWindowView.swift`
- Create: `Sources/MacSweepApp/AppDelegate.swift`
- Modify: `Sources/MacSweepApp/MacSweepApp.swift`
- Test: `Tests/MacSweepUITests/SettingsModelTests.swift`
- Test: `Tests/MacSweepPlatformTests/ReceiptHistoryTests.swift`

- [ ] **Step 1: Write failing settings and history tests**

```swift
import Testing
@testable import MacSweepUI

@MainActor @Test func permissionActionUsesFullDiskAccessDestination() {
    let settings = FixtureSystemSettingsGateway()
    let model = SettingsModel(systemSettings: settings, launchAtLogin: FixtureLaunchAtLoginGateway())
    model.openFullDiskAccess()
    #expect(settings.openedPane == .fullDiskAccess)
}

@MainActor @Test func launchAtLoginFailureRestoresPreviousValue() async {
    let gateway = FixtureLaunchAtLoginGateway(error: SettingsFixtureError.denied)
    let model = SettingsModel(systemSettings: FixtureSystemSettingsGateway(), launchAtLogin: gateway)
    await model.setLaunchAtLogin(true)
    #expect(model.launchAtLoginEnabled == false)
    #expect(model.errorMessage != nil)
}
```

Create `Tests/MacSweepUITests/TestSupport/SettingsFixtures.swift`:

```swift
@testable import MacSweepPlatform

enum SettingsFixtureError: Error { case denied }

final class FixtureSystemSettingsGateway: SystemSettingsGateway {
    private(set) var openedPane: SettingsPane?
    func open(_ pane: SettingsPane) { openedPane = pane }
}

actor FixtureLaunchAtLoginGateway: LaunchAtLoginGateway {
    let error: Error?
    private var enabled = false
    init(error: Error? = nil) { self.error = error }
    func status() -> Bool { enabled }
    func setEnabled(_ enabled: Bool) throws {
        if let error { throw error }
        self.enabled = enabled
    }
}
```

- [ ] **Step 2: Run tests and verify RED**

Run: `swift test`

Expected: build fails because settings protocols and model are absent.

- [ ] **Step 3: Implement macOS settings gateways**

```swift
import AppKit
import Foundation

public enum SettingsPane: Equatable { case fullDiskAccess }

public protocol SystemSettingsGateway: AnyObject {
    func open(_ pane: SettingsPane)
}

public final class LocalSystemSettings: SystemSettingsGateway {
    public init() {}
    public func open(_ pane: SettingsPane) {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
        NSWorkspace.shared.open(url)
    }
}
```

```swift
import ServiceManagement

public protocol LaunchAtLoginGateway: Sendable {
    func status() async -> Bool
    func setEnabled(_ enabled: Bool) async throws
}

public actor LocalLaunchAtLogin: LaunchAtLoginGateway {
    public func status() -> Bool { SMAppService.mainApp.status == .enabled }
    public func setEnabled(_ enabled: Bool) throws {
        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}
```

```swift
@MainActor
public final class SettingsModel: ObservableObject {
    @Published public private(set) var launchAtLoginEnabled = false
    @Published public private(set) var errorMessage: String?
    private let systemSettings: any SystemSettingsGateway
    private let launchAtLogin: any LaunchAtLoginGateway

    public init(systemSettings: any SystemSettingsGateway, launchAtLogin: any LaunchAtLoginGateway) {
        self.systemSettings = systemSettings
        self.launchAtLogin = launchAtLogin
    }

    public func load() async { launchAtLoginEnabled = await launchAtLogin.status() }
    public func openFullDiskAccess() { systemSettings.open(.fullDiskAccess) }

    public func setLaunchAtLogin(_ enabled: Bool) async {
        let previous = launchAtLoginEnabled
        launchAtLoginEnabled = enabled
        do { try await launchAtLogin.setEnabled(enabled) }
        catch { launchAtLoginEnabled = previous; errorMessage = String(describing: error) }
    }
}
```

- [ ] **Step 4: Implement settings and history views**

`SettingsView` uses a toggle for launch at login, a status row and button for Full Disk Access, a button that opens the receipts directory through `NSWorkspace`, and an About section:

```swift
public struct SettingsView: View {
    @StateObject private var model: SettingsModel
    private let receiptsURL: URL

    public init(model: SettingsModel, receiptsURL: URL) {
        _model = StateObject(wrappedValue: model)
        self.receiptsURL = receiptsURL
    }

    public var body: some View {
        Form {
            Toggle("Launch MacSweep at login", isOn: Binding(get: { model.launchAtLoginEnabled }, set: { value in Task { await model.setLaunchAtLogin(value) } }))
            LabeledContent("Full Disk Access") { Button("Open Settings") { model.openFullDiskAccess() } }
            LabeledContent("Cleanup receipts") { Button("Open Folder") { NSWorkspace.shared.open(receiptsURL) } }
            LabeledContent("Version", value: "0.1.0")
            if let message = model.errorMessage { Text(message).foregroundStyle(.red) }
        }
        .formStyle(.grouped).frame(width: 520).task { await model.load() }
    }
}
```

`HistoryView` sorts receipts newest-first and shows succeeded, skipped, failed, permanent-delete, and move-to-Trash counts:

```swift
public struct HistoryView: View {
    let receipts: [CleanupReceipt]

    public var body: some View {
        List(receipts.sorted { $0.report.completedAt > $1.report.completedAt }) { receipt in
            let outcomes = receipt.report.outcomes
            VStack(alignment: .leading) {
                Text(receipt.report.completedAt.formatted()).font(.headline)
                Text("\(outcomes.filter { $0.status == .succeeded }.count) succeeded · \(outcomes.filter { $0.status == .skipped }.count) skipped · \(outcomes.filter { $0.status == .failed }.count) failed")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
```

In `CleanerWindowView`, replace the unconditional detail table with history-aware content:

```swift
Group {
    if section == .history {
        HistoryView(receipts: store.receipts).task { await store.loadHistory() }
    } else {
        CandidateTableView(store: store, section: section ?? .overview, searchText: searchText, selectedRisk: selectedRisk, inspectedCandidateID: $inspectedCandidateID)
            .searchable(text: $searchText)
    }
}
```

Use this immutable history summary:

```swift
public struct ReceiptSummary: Identifiable, Sendable {
    public let id: UUID
    public let completedAt: Date
    public let succeeded: Int
    public let skipped: Int
    public let failed: Int
    public let actualReclaimedBytes: Int64
}
```

- [ ] **Step 5: Add app activation behavior**

```swift
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
```

Attach it with `@NSApplicationDelegateAdaptor(AppDelegate.self)` in `MacSweepApp`.

Replace the temporary Settings scene from Task 9 with production dependencies:

```swift
Settings {
    SettingsView(
        model: SettingsModel(systemSettings: LocalSystemSettings(), launchAtLogin: LocalLaunchAtLogin()),
        receiptsURL: FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support/MacSweep/Receipts")
    )
}
```

- [ ] **Step 6: Verify settings/history and commit**

Run: `swift test`

Expected: permission routing, launch-at-login success, and rollback-on-error tests pass.

Run: `swift test`

Expected: corrupt receipt skip, newest-first sort, and summary aggregation tests pass.

```bash
git add Sources/MacSweepPlatform/Permissions Sources/MacSweepPlatform/Settings Sources/MacSweepUI/State/SettingsModel.swift Sources/MacSweepUI/Views/SettingsView.swift Sources/MacSweepUI/Views/HistoryView.swift Sources/MacSweepUI/Views/CleanerWindowView.swift Sources/MacSweepApp/AppDelegate.swift Sources/MacSweepApp/MacSweepApp.swift Tests/MacSweepUITests/SettingsModelTests.swift Tests/MacSweepUITests/TestSupport/SettingsFixtures.swift Tests/MacSweepPlatformTests/ReceiptHistoryTests.swift
git commit -m "feat: add permissions settings and cleanup history"
```

## Task 11: Package and Verify the DMG

**Files:**
- Create: `Resources/Info.plist`
- Create: `Scripts/generate-icon.swift`
- Create: `Scripts/build-app.sh`
- Create: `Scripts/create-dmg.sh`
- Create: `Scripts/verify-release.sh`
- Create: `Scripts/check-coverage.sh`
- Test: `Tests/ReleaseScriptsTests.sh`

- [ ] **Step 1: Write failing release-script contract tests**

```bash
#!/bin/zsh
set -euo pipefail

for script in Scripts/build-app.sh Scripts/create-dmg.sh Scripts/verify-release.sh Scripts/check-coverage.sh; do
  test -x "$script" || { print -u2 "$script must be executable"; exit 1; }
  zsh -n "$script"
done

plutil -lint Resources/Info.plist
test "$(/usr/libexec/PlistBuddy -c 'Print :LSUIElement' Resources/Info.plist)" = "true"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Resources/Info.plist)" = "dev.macsweep.app"
```

- [ ] **Step 2: Run the contract test and verify RED**

Run: `zsh Tests/ReleaseScriptsTests.sh`

Expected: fails because release scripts and `Info.plist` do not exist.

- [ ] **Step 3: Add menu bar bundle metadata**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MacSweep</string>
<key>CFBundleIdentifier</key><string>dev.macsweep.app</string>
<key>CFBundleName</key><string>MacSweep</string>
<key>CFBundleDisplayName</key><string>MacSweep</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
<key>NSHumanReadableCopyright</key><string>Copyright 2026 MacSweep</string>
<key>CFBundleIconFile</key><string>MacSweep.icns</string>
</dict></plist>
```

- [ ] **Step 4: Create raster icon generation and app assembly**

Create an original raster icon without SF Symbols or SVG:

```swift
#!/usr/bin/swift
import AppKit
import Foundation

guard CommandLine.arguments.count == 2 else { fatalError("usage: generate-icon.swift OUTPUT.icns") }
let output = URL(fileURLWithPath: CommandLine.arguments[1])
let iconset = FileManager.default.temporaryDirectory.appending(path: "MacSweep-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

func png(size: Int, name: String) throws {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    let scale = CGFloat(size) / 1024
    NSColor(calibratedRed: 0.04, green: 0.37, blue: 0.27, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: size, height: size), xRadius: 210 * scale, yRadius: 210 * scale).fill()
    let arc = NSBezierPath()
    arc.move(to: NSPoint(x: 230 * scale, y: 380 * scale))
    arc.curve(to: NSPoint(x: 790 * scale, y: 610 * scale), controlPoint1: NSPoint(x: 410 * scale, y: 250 * scale), controlPoint2: NSPoint(x: 650 * scale, y: 300 * scale))
    arc.lineWidth = 92 * scale
    arc.lineCapStyle = .round
    NSColor.white.setStroke()
    arc.stroke()
    NSColor(calibratedRed: 0.56, green: 0.92, blue: 0.76, alpha: 1).setFill()
    for point in [NSPoint(x: 690, y: 700), NSPoint(x: 790, y: 760), NSPoint(x: 840, y: 650)] {
        NSBezierPath(ovalIn: NSRect(x: point.x * scale, y: point.y * scale, width: 58 * scale, height: 58 * scale)).fill()
    }
    image.unlockFocus()
    guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff), let data = bitmap.representation(using: .png, properties: [:]) else { fatalError("cannot render icon") }
    try data.write(to: iconset.appending(path: name))
}

for (pixels, name) in [(16, "icon_16x16.png"), (32, "icon_16x16@2x.png"), (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"), (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"), (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"), (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png")] {
    try png(size: pixels, name: name)
}
try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else { fatalError("iconutil failed") }
```

`Scripts/build-app.sh` must execute these exact stages:

```bash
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
```

- [ ] **Step 5: Create DMG and release verification scripts**

```bash
#!/bin/zsh
# Scripts/create-dmg.sh
set -euo pipefail
ROOT="${0:A:h:h}"
STAGE="$ROOT/dist/dmg-root"
DMG="$ROOT/dist/MacSweep.dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$ROOT/dist/MacSweep.app" "$STAGE/MacSweep.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname MacSweep -srcfolder "$STAGE" -ov -format UDZO "$DMG"
```

```bash
#!/bin/zsh
# Scripts/verify-release.sh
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
```

- [ ] **Step 6: Add the 80 percent coverage gate**

```bash
#!/bin/zsh
# Scripts/check-coverage.sh
set -euo pipefail
swift test --enable-code-coverage
JSON="$(swift test --show-codecov-path)"
PERCENT="$(plutil -extract data.0.totals.lines.percent raw -o - "$JSON")"
awk -v value="$PERCENT" 'BEGIN { if (value + 0 < 80) { print "line coverage below 80%: " value "%"; exit 1 } }'
print "line coverage: $PERCENT%"
```

- [ ] **Step 7: Verify scripts, build, DMG, and mount**

Run: `chmod +x Scripts/*.sh Tests/ReleaseScriptsTests.sh`

Run: `zsh Tests/ReleaseScriptsTests.sh`

Expected: all scripts parse, plist is valid, menu bar flag and bundle identifier match.

Run: `Scripts/build-app.sh`

Expected: `dist/MacSweep.app` exists and passes strict code-sign verification.

Run: `Scripts/create-dmg.sh`

Expected: `dist/MacSweep.dmg` is created.

Run: `Scripts/verify-release.sh`

Expected: the DMG mounts, contains a valid app and Applications symlink, then detaches cleanly.

- [ ] **Step 8: Commit the release pipeline**

```bash
git add Resources Scripts Tests/ReleaseScriptsTests.sh
git commit -m "build: package MacSweep as a verified DMG"
```

## Task 12: Complete Acceptance Testing and User Documentation

**Files:**
- Create: `README.md`
- Create: `Sources/MacSweepPlatform/FileSystem/LocalFileSystem+Scanning.swift`
- Create: `Sources/MacSweepUI/State/AppEnvironment+Live.swift`
- Modify: `Sources/MacSweepApp/MacSweepApp.swift`
- Create: `Tests/MacSweepCoreTests/AcceptanceSafetyTests.swift`
- Create: `Tests/MacSweepUITests/AppFlowTests.swift`
- Modify: `.gitignore`

- [ ] **Step 1: Add failing end-to-end domain acceptance tests**

```swift
import Foundation
import Testing
@testable import MacSweepCore

@Test func mixedScanCanOnlyPlanExplicitSafeSelectionWithoutAcknowledgement() throws {
    let snapshot = AcceptanceFixture.mixedSnapshot
    let safeID = try #require(snapshot.candidates.first(where: { $0.risk == .safe })?.id)
    let plan = try CleanupPlanner().makePlan(snapshot: snapshot, selectedIDs: [safeID], riskAcknowledged: false)
    #expect(plan.operations.allSatisfy { $0.action == .permanentDelete })
    #expect(plan.requiresRiskAcknowledgement == false)
}

enum AcceptanceFixture {
    static let mixedSnapshot: ScanSnapshot = {
        func candidate(_ name: String, risk: RiskLevel, action: CleanupAction, selected: Bool) -> CleanupCandidate {
            let url = URL(fileURLWithPath: "/fixture/\(name)")
            return CleanupCandidate(id: UUID(), displayName: name, category: .cachesAndLogs, resourceKind: name, urls: [url], allowedRoots: [URL(fileURLWithPath: "/fixture")], logicalBytes: 10, allocatedBytes: 10, evidence: [], bundleIdentifier: nil, risk: risk, proposedAction: action, isSelectedByDefault: selected, fingerprints: [FileFingerprint(canonicalPath: url.path, resourceIdentifier: url.path, modificationDate: .distantPast, fileType: "directory")], permissionStatus: .available)
        }
        return ScanSnapshot(id: UUID(), startedAt: .distantPast, completedAt: Date(), candidates: [candidate("safe", risk: .safe, action: .permanentDelete, selected: true), candidate("review", risk: .review, action: .moveToTrash, selected: false), candidate("risky", risk: .risky, action: .moveToTrash, selected: false)], completedScannerIDs: ["acceptance"], failures: [])
    }()
}

@Test func protectedAndStalePathsNeverReachMutationGateway() async {
    let fixture = ExecutorFixture.protectedAndStale
    let report = await CleanupExecutor(fileSystem: fixture.fileSystem).execute(fixture.plan)
    #expect(report.outcomes.allSatisfy { $0.status != .succeeded })
    #expect(await fixture.fileSystem.removedPaths.isEmpty)
    #expect(await fixture.fileSystem.trashedPaths.isEmpty)
}
```

- [ ] **Step 2: Run acceptance tests and verify failures expose missing wiring**

Run: `swift test`

Expected: fails until live scanner roots and execution fingerprint validation are composed through `AppEnvironment.live()`.

- [ ] **Step 3: Wire production dependencies without weakening protocols**

`AppEnvironment.live()` constructs one filesystem, one workspace, explicit rule scanners, the application/orphan scanner, Trash scanner, coordinator, planner, executor, and receipt store. The environment injects filesystem roots once; views never construct paths.

```swift
// Sources/MacSweepPlatform/FileSystem/LocalFileSystem+Scanning.swift
import Foundation
import MacSweepCore

extension LocalFileSystem: ScanFileSystem {
    public func inspect(_ url: URL) throws -> ScanEntry? {
        let metadata: FileMetadata
        do { metadata = try metadata(at: url) }
        catch let error as CocoaError where error.code == .fileNoSuchFile { return nil }
        let size = metadata.type == .directory ? try recursiveSize(of: url) : (metadata.logicalBytes, metadata.allocatedBytes)
        return ScanEntry(fingerprint: metadata.fingerprint, logicalBytes: size.0, allocatedBytes: size.1, modificationDate: metadata.modificationDate)
    }
}
```

```swift
// Sources/MacSweepUI/State/AppEnvironment+Live.swift
import Foundation
import MacSweepCore
import MacSweepPlatform

extension AppEnvironment {
    public static func live() -> AppEnvironment {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let library = home.appending(path: "Library")
        let downloads = home.appending(path: "Downloads")
        let fileSystem = LocalFileSystem()
        let workspace = LocalWorkspace()
        let appRoots = [URL(fileURLWithPath: "/Applications"), home.appending(path: "Applications"), URL(fileURLWithPath: "/System/Applications"), URL(fileURLWithPath: "/System/Applications/Utilities"), URL(fileURLWithPath: "/System/Library/CoreServices")]
        let supportRoots = ["Application Support", "Caches", "Logs", "Preferences", "Saved Application State", "HTTPStorages", "WebKit", "Containers", "Group Containers"].map { library.appending(path: $0) }
        let developer = RuntimeAwareScanner(
            id: "developer",
            base: RuleScanner(id: "developer-rules", rules: DeveloperRuleCatalog.rules(home: home)),
            blockers: ["orbstack-data": "dev.orbstack", "docker-data": "com.docker.docker"],
            isRunning: { bundleID in await workspace.isApplicationRunning(bundleIdentifier: bundleID) }
        )
        let scanners: [any ResourceScanner] = [
            RuleScanner(id: "caches", rules: DefaultRuleCatalog.cacheRules(home: home, downloads: downloads)),
            developer,
            LiveApplicationResourceScanner(workspace: workspace, fileSystem: fileSystem, applicationRoots: appRoots, supportRoots: supportRoots),
            TrashScanner(trashURL: home.appending(path: ".Trash"))
        ]
        let coordinator = ScanCoordinator(scanners: scanners, maxConcurrent: 3)
        let executor = CleanupExecutor(fileSystem: fileSystem)
        let receipts = ReceiptStore(directory: library.appending(path: "Application Support/MacSweep/Receipts"))
        return AppEnvironment(
            scanEvents: { coordinator.events(context: ScanContext(fileSystem: fileSystem, now: Date())) },
            makePlan: { snapshot, ids, acknowledged in try CleanupPlanner().makePlan(snapshot: snapshot, selectedIDs: ids, riskAcknowledged: acknowledged) },
            execute: { plan in await executor.execute(plan) },
            writeReceipt: { snapshot, report in _ = try await receipts.write(CleanupReceipt(id: UUID(), appVersion: "0.1.0", snapshotID: snapshot.id, report: report)) },
            freeDiskBytes: { (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? 0 },
            loadReceipts: { await receipts.readAll() }
        )
    }
}
```

Replace the composition root's temporary environment:

```swift
@StateObject private var store = AppStore(environment: .live())
```

- [ ] **Step 4: Add app-flow state tests**

```swift
@MainActor @Test func scanConfirmCleanReceiptFlowReportsPartialSuccess() async {
    let writer = ReceiptWriterSpy()
    let environment = AppEnvironment.partialCleanupFixture(receiptWriter: writer)
    let store = AppStore(environment: environment)
    await store.scan()
    store.selectAllSafe()
    await store.confirmCleanup(riskAcknowledged: false)
    #expect(store.phase == .completed)
    #expect(store.cleanupReport?.outcomes.map(\.status) == [.succeeded, .failed])
    #expect(await writer.writeCount == 1)
}
```

Create the flow fixture in `Tests/MacSweepUITests/TestSupport/AppFlowFixtures.swift`:

```swift
import Foundation
@testable import MacSweepCore
@testable import MacSweepUI

actor ReceiptWriterSpy {
    private(set) var writeCount = 0
    func write() { writeCount += 1 }
}

extension AppEnvironment {
    static func partialCleanupFixture(receiptWriter: ReceiptWriterSpy) -> AppEnvironment {
        func safe(_ name: String) -> CleanupCandidate {
            let url = URL(fileURLWithPath: "/fixture/\(name)")
            return CleanupCandidate(id: UUID(), displayName: name, category: .cachesAndLogs, resourceKind: name, urls: [url], allowedRoots: [URL(fileURLWithPath: "/fixture")], logicalBytes: 10, allocatedBytes: 10, evidence: [], bundleIdentifier: nil, risk: .safe, proposedAction: .permanentDelete, isSelectedByDefault: true, fingerprints: [FileFingerprint(canonicalPath: url.path, resourceIdentifier: url.path, modificationDate: .distantPast, fileType: "directory")], permissionStatus: .available)
        }
        let snapshot = ScanSnapshot(id: UUID(), startedAt: .distantPast, completedAt: Date(), candidates: [safe("first"), safe("second")], completedScannerIDs: ["fixture"], failures: [])
        return AppEnvironment(
            scanEvents: { AsyncStream { stream in stream.yield(.finished(snapshot)); stream.finish() } },
            makePlan: { snapshot, ids, acknowledged in try CleanupPlanner().makePlan(snapshot: snapshot, selectedIDs: ids, riskAcknowledged: acknowledged) },
            execute: { plan in
                let outcomes = plan.operations.enumerated().map { index, operation in CleanupOutcome(operationID: operation.id, originalURL: operation.url, resultingTrashURL: nil, action: operation.action, estimatedBytes: operation.estimatedBytes, actualReclaimedBytes: index == 0 ? operation.estimatedBytes : 0, status: index == 0 ? .succeeded : .failed, error: index == 0 ? nil : CleanupErrorInfo(domain: "fixture", code: 1, message: "fixture failure")) }
                return CleanupReport(id: UUID(), planID: plan.id, startedAt: Date(), completedAt: Date(), outcomes: outcomes)
            },
            writeReceipt: { _, _ in await receiptWriter.write() },
            freeDiskBytes: { 1000 },
            loadReceipts: { [] }
        )
    }
}
```

Run: `swift test`

Expected: scan, selection, confirmation, sequential cleanup, partial result, and receipt transitions pass.

- [ ] **Step 5: Write user-facing documentation**

Create `README.md` with this operational content, extending the supported-scanner list only when its rule is tested:

````markdown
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

Supported scanners cover explicit browser/app caches, diagnostic logs, old grouped installers, Xcode DerivedData and archives, npm, SwiftPM, CocoaPods, Gradle, Go, Homebrew downloads, Docker Desktop, OrbStack, installed apps, exact bundle-ID orphans, and Trash.

## Recovery and Receipts

Restore apps and support data from Trash while present. Permanently deleted caches cannot be restored. Cleanup receipts are stored at `~/Library/Application Support/MacSweep/Receipts` and contain paths, actions, timestamps, byte estimates, outcomes, and structured errors, never file contents.

## Limitations

Scans and cleanup are manual. MacSweep does not force-quit apps, automatically empty Trash, bypass macOS permissions, or guarantee rollback.
````

Create `.gitignore`:

```gitignore
.build/
dist/
.DS_Store
.superpowers/
```

Preserve `work/cleanup_safe_resources.sh` as an untracked historical utility unless the user separately requests its removal or inclusion.

- [ ] **Step 6: Run the complete quality gate**

Run: `swift test`

Expected: all core, platform, UI-state, and acceptance tests pass.

Run: `Scripts/check-coverage.sh`

Expected: line coverage is at least 80 percent.

Run: `swift build -c release`

Expected: release build succeeds without warnings.

Run: `Scripts/build-app.sh && Scripts/create-dmg.sh && Scripts/verify-release.sh`

Expected: a signed app and mountable verified DMG are produced.

- [ ] **Step 7: Perform the manual read-only smoke test**

Run: `open dist/MacSweep.app`

Verify:

- Exactly one MacSweep icon appears in the menu bar and no Dock icon appears.
- The popover matches the approved compact summary and remains within 320 points width.
- A scan shows progress and does not mutate any discovered path.
- The detailed window opens with sidebar, table, filters, inspector, and disabled cleanup when nothing is selected.
- Safe items are selected by default; review and risky items are not.
- Permission-blocked categories show guidance rather than requesting shell elevation.
- Quit terminates the process cleanly.

- [ ] **Step 8: Review the final diff and commit the MVP**

Run: `git status --short`

Expected: only intended source, test, docs, resource, and script changes are present; `.superpowers/`, `.build/`, and `dist/` are ignored.

Run: `git diff --check`

Expected: no whitespace errors.

```bash
git add README.md .gitignore Sources Tests
git commit -m "feat: complete MacSweep cleanup MVP"
```

## Final Verification Checklist

- [ ] Every cleanup candidate has evidence, risk, action, allowed root, and fingerprint data.
- [ ] Only safe candidates are selected by default.
- [ ] Risky candidates require separate acknowledgement.
- [ ] Report-only candidates cannot enter a cleanup plan.
- [ ] Root, ancestor, escape, symlink, nested-path, stale-identity, and permission tests pass.
- [ ] Cleanup continues after independent item failures and records exact outcomes.
- [ ] Applications and user data use Trash; reproducible cache deletion is permanent.
- [ ] Trash emptying remains a standalone risky action.
- [ ] Scans and cleanup are manual and mutually exclusive.
- [ ] Local receipts contain no file contents and no data leaves the Mac.
- [ ] The menu bar popover and sidebar-table window match the approved design.
- [ ] Full Disk Access guidance and launch-at-login errors are user-visible.
- [ ] Core and platform line coverage is at least 80 percent.
- [ ] The release app builds, signs, launches, packages, mounts, and verifies from the DMG.
