import Foundation
@testable import MacSweepCore

actor FakeExecutionFileSystem: ExecutionFileSystem {
    enum Validation {
        case valid
        case stale
        case protected
    }

    let validation: [String: Validation]
    private(set) var removedPaths: [String] = []
    private(set) var trashedPaths: [String] = []

    init(validation: [String: Validation]) {
        self.validation = validation
    }

    func validateCurrentFingerprint(
        _ fingerprint: FileFingerprint,
        at url: URL,
        allowedRoot: URL
    ) async throws -> Int64 {
        switch validation[url.path, default: .valid] {
        case .valid:
            return 10
        case .stale:
            throw StaleResourceError(path: url.path)
        case .protected:
            throw PathSafetyError.protectedPath(url.path)
        }
    }

    func removeItem(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) async throws {
        removedPaths.append(url.path)
    }

    func trashItem(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) async throws -> URL? {
        trashedPaths.append(url.path)
        return URL(fileURLWithPath: "/Users/test/.Trash/\(url.lastPathComponent)")
    }
}

actor FakeExecutionRuntime: ExecutionRuntime {
    let runningBundleIdentifiers: Set<String>

    init(runningBundleIdentifiers: Set<String>) {
        self.runningBundleIdentifiers = runningBundleIdentifiers
    }

    func isApplicationRunning(bundleIdentifier: String) async -> Bool {
        runningBundleIdentifiers.contains(bundleIdentifier)
    }
}

enum CandidateFixture {
    static let riskyReportOnly: (snapshot: ScanSnapshot, candidate: CleanupCandidate) = {
        let url = URL(fileURLWithPath: "/fixture/ambiguous")
        let fingerprint = FileFingerprint.fixture(url.path)
        let candidate = CleanupCandidate(
            id: UUID(),
            displayName: "Ambiguous",
            category: .orphanedResources,
            resourceKind: "orphan",
            urls: [url],
            allowedRoots: [URL(fileURLWithPath: "/fixture")],
            logicalBytes: 10,
            allocatedBytes: 10,
            evidence: [],
            bundleIdentifier: nil,
            risk: .risky,
            proposedAction: .reportOnly,
            isSelectedByDefault: false,
            fingerprints: [fingerprint],
            permissionStatus: .available
        )
        let snapshot = ScanSnapshot(
            id: UUID(),
            startedAt: .distantPast,
            completedAt: Date(),
            candidates: [candidate],
            completedScannerIDs: ["orphan"],
            failures: []
        )
        return (snapshot, candidate)
    }()

    static let riskySelectable: (snapshot: ScanSnapshot, candidate: CleanupCandidate) = {
        let url = URL(fileURLWithPath: "/fixture/developer")
        let fingerprint = FileFingerprint.fixture(url.path)
        let candidate = CleanupCandidate(
            id: UUID(),
            displayName: "Developer Cache",
            category: .developerResources,
            resourceKind: "docker-data",
            urls: [url],
            allowedRoots: [URL(fileURLWithPath: "/fixture")],
            logicalBytes: 10,
            allocatedBytes: 10,
            evidence: [],
            bundleIdentifier: nil,
            risk: .risky,
            proposedAction: .moveToTrash,
            isSelectedByDefault: false,
            fingerprints: [fingerprint],
            permissionStatus: .available
        )
        let snapshot = ScanSnapshot(
            id: UUID(),
            startedAt: .distantPast,
            completedAt: Date(),
            candidates: [candidate],
            completedScannerIDs: ["developer"],
            failures: []
        )
        return (snapshot, candidate)
    }()
}

enum ExecutorFixture {
    static var staleThenValid: (fileSystem: FakeExecutionFileSystem, plan: CleanupPlan) {
        let stale = operation("/fixture/cache/stale", action: .permanentDelete)
        let valid = operation("/fixture/cache/valid", action: .permanentDelete)
        return (
            FakeExecutionFileSystem(validation: [stale.url.path: .stale]),
            plan([stale, valid])
        )
    }

    static var reviewItem: (fileSystem: FakeExecutionFileSystem, plan: CleanupPlan) {
        let item = operation("/fixture/support/app", action: .moveToTrash)
        return (FakeExecutionFileSystem(validation: [:]), plan([item]))
    }

    static var protectedAndValid: (fileSystem: FakeExecutionFileSystem, plan: CleanupPlan) {
        let protected = operation("/fixture/protected", action: .permanentDelete)
        let valid = operation("/fixture/valid", action: .permanentDelete)
        return (
            FakeExecutionFileSystem(validation: [protected.url.path: .protected]),
            plan([protected, valid])
        )
    }

    private static func operation(_ path: String, action: CleanupAction) -> CleanupOperation {
        let url = URL(fileURLWithPath: path)
        return CleanupOperation(
            id: UUID(),
            candidateID: UUID(),
            url: url,
            allowedRoot: URL(fileURLWithPath: "/fixture"),
            fingerprint: .fixture(path),
            action: action,
            estimatedBytes: 10
        )
    }

    private static func plan(_ operations: [CleanupOperation]) -> CleanupPlan {
        CleanupPlan(
            id: UUID(),
            snapshotID: UUID(),
            createdAt: Date(),
            operations: operations,
            requiresRiskAcknowledgement: false
        )
    }
}
