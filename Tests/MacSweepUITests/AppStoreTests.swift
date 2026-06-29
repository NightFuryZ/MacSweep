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
