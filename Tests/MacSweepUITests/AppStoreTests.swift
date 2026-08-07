import Foundation
import Synchronization
import Testing
@testable import MacSweepCore
@testable import MacSweepUI

@MainActor
@Test func appStoreStartsWithSafeDefaultsSelected() async {
    let environment = AppEnvironment.fixture(snapshot: .mixedRiskFixture)
    let store = AppStore(environment: environment)

    await store.scan()

    #expect(store.selectedCandidateIDs == Set([ScanSnapshot.mixedRiskFixture.candidates[0].id]))
    #expect(store.phase == .results)
}

@MainActor
@Test func appStoreReclaimableTotalsUseUniqueCleanablePaths() async {
    let cache = URL(fileURLWithPath: "/fixture/cache")
    let review = URL(fileURLWithPath: "/fixture/review")
    let snapshot = ScanSnapshot(
        id: UUID(),
        startedAt: .distantPast,
        completedAt: Date(),
        candidates: [
            candidate(
                path: cache.path,
                allocatedBytes: 500,
                risk: .safe,
                proposedAction: .permanentDelete
            ),
            candidate(
                path: cache.path,
                allocatedBytes: 500,
                risk: .safe,
                proposedAction: .permanentDelete
            ),
            candidate(
                path: cache.appending(path: "nested").path,
                allocatedBytes: 200,
                risk: .safe,
                proposedAction: .permanentDelete
            ),
            candidate(
                path: review.path,
                allocatedBytes: 300,
                risk: .review,
                proposedAction: .moveToTrash
            ),
            candidate(
                path: "/fixture/report-only",
                allocatedBytes: 900,
                risk: .risky,
                proposedAction: .reportOnly
            ),
            candidate(
                path: "/fixture/blocked",
                allocatedBytes: 700,
                risk: .risky,
                proposedAction: .moveToTrash,
                permissionStatus: .blocked
            )
        ],
        completedScannerIDs: ["fixture"],
        failures: []
    )
    let store = AppStore(environment: .fixture(snapshot: snapshot))

    await store.scan()

    #expect(store.reclaimableText == ByteCountFormatter.string(800))
    #expect(store.safeTotalText == ByteCountFormatter.string(500))
    #expect(store.reviewTotalText == ByteCountFormatter.string(300))
}

@MainActor
@Test func blockedAndReportOnlyCandidatesCannotBeSelected() async {
    let available = candidate(
        path: "/fixture/available",
        allocatedBytes: 10,
        risk: .review,
        proposedAction: .moveToTrash
    )
    let blocked = candidate(
        path: "/fixture/blocked",
        allocatedBytes: 10,
        risk: .review,
        proposedAction: .moveToTrash,
        permissionStatus: .blocked
    )
    let reportOnly = candidate(
        path: "/fixture/report-only",
        allocatedBytes: 10,
        risk: .risky,
        proposedAction: .reportOnly
    )
    let snapshot = ScanSnapshot(
        id: UUID(),
        startedAt: .distantPast,
        completedAt: Date(),
        candidates: [available, blocked, reportOnly],
        completedScannerIDs: ["fixture"],
        failures: []
    )
    let store = AppStore(environment: .fixture(snapshot: snapshot))
    await store.scan()

    store.setCandidateSelection(available.id, selected: true)
    store.setCandidateSelection(blocked.id, selected: true)
    store.setCandidateSelection(reportOnly.id, selected: true)

    #expect(store.selectedCandidateIDs == [available.id])
    #expect(store.canBeginCleanup)
}

@MainActor
@Test func scanFailuresExposeTheirActualDetails() async {
    let failure = ScannerFailure(
        scannerID: "applications-and-orphans",
        message: "/Users/test/Library/Containers: permission denied"
    )
    let snapshot = ScanSnapshot(
        id: UUID(),
        startedAt: .distantPast,
        completedAt: Date(),
        candidates: [],
        completedScannerIDs: [],
        failures: [failure]
    )
    let store = AppStore(environment: .fixture(snapshot: snapshot))

    await store.scan()

    #expect(store.scanFailures == [failure])
}

@MainActor
@Test func startScanCanBeCancelledBeforeCompletion() async {
    let environment = AppEnvironment(
        scanEvents: {
            AsyncStream { continuation in
                continuation.yield(.started(totalScanners: 1))
            }
        },
        makePlan: { _, _, _ in throw CleanupPlanningError.candidateMissing(UUID()) },
        execute: { _ in
            CleanupReport(
                id: UUID(),
                planID: UUID(),
                startedAt: Date(),
                completedAt: Date(),
                outcomes: []
            )
        },
        writeReceipt: { _, _ in },
        freeDiskBytes: { 1_000 },
        loadReceipts: { [] }
    )
    let store = AppStore(environment: environment)

    store.startScan()
    try? await Task.sleep(nanoseconds: 50_000_000)

    #expect(store.phase == .scanning)

    store.cancelCurrentOperation()

    #expect(store.phase == .idle)
}

@MainActor
@Test func cancellingReplacementScanCannotBeOrphanedByEarlierScan() async {
    let harness = ScanStreamHarness()
    let replacementSnapshot = ScanSnapshot(
        id: UUID(),
        startedAt: .distantPast,
        completedAt: Date(),
        candidates: [],
        completedScannerIDs: ["replacement"],
        failures: []
    )
    let environment = AppEnvironment(
        scanEvents: { harness.makeStream() },
        makePlan: { _, _, _ in throw CleanupPlanningError.candidateMissing(UUID()) },
        execute: { plan in
            CleanupReport(
                id: UUID(),
                planID: plan.id,
                startedAt: Date(),
                completedAt: Date(),
                outcomes: []
            )
        },
        writeReceipt: { _, _ in },
        freeDiskBytes: { 1_000 },
        loadReceipts: { [] }
    )
    let store = AppStore(environment: environment)

    store.startScan()
    await harness.waitForStreams(1)
    store.startScan()
    await harness.waitForStreams(2)
    try? await Task.sleep(for: .milliseconds(20))

    store.cancelCurrentOperation()
    harness.finishStream(at: 1, with: replacementSnapshot)
    try? await Task.sleep(for: .milliseconds(20))

    #expect(store.phase == .idle)
    #expect(store.snapshot == nil)
}

private func candidate(
    path: String,
    allocatedBytes: Int64,
    risk: RiskLevel,
    proposedAction: CleanupAction,
    permissionStatus: PermissionStatus = .available
) -> CleanupCandidate {
    let url = URL(fileURLWithPath: path)
    return CleanupCandidate(
        id: UUID(),
        displayName: url.lastPathComponent,
        category: .cachesAndLogs,
        resourceKind: url.lastPathComponent,
        urls: [url],
        allowedRoots: [URL(fileURLWithPath: "/fixture")],
        logicalBytes: allocatedBytes,
        allocatedBytes: allocatedBytes,
        evidence: [],
        bundleIdentifier: nil,
        risk: risk,
        proposedAction: proposedAction,
        isSelectedByDefault: risk == .safe && permissionStatus == .available,
        fingerprints: [
            FileFingerprint(
                canonicalPath: url.path,
                resourceIdentifier: url.path,
                modificationDate: .distantPast,
                fileType: "directory"
            )
        ],
        permissionStatus: permissionStatus
    )
}

private final class ScanStreamHarness: @unchecked Sendable {
    private let continuations = Mutex<[AsyncStream<ScanEvent>.Continuation]>([])

    func makeStream() -> AsyncStream<ScanEvent> {
        AsyncStream { continuation in
            continuations.withLock { $0.append(continuation) }
            continuation.yield(.started(totalScanners: 1))
        }
    }

    func waitForStreams(_ count: Int) async {
        while continuations.withLock({ $0.count }) < count {
            await Task.yield()
        }
    }

    func finishStream(at index: Int, with snapshot: ScanSnapshot) {
        let continuation = continuations.withLock { $0[index] }
        continuation.yield(.finished(snapshot))
        continuation.finish()
    }
}
