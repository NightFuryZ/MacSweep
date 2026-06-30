import Foundation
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
