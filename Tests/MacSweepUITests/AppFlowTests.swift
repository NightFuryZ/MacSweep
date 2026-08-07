import Foundation
import Testing
@testable import MacSweepCore
@testable import MacSweepUI

@MainActor
@Test func scanConfirmCleanReceiptFlowReportsPartialSuccess() async {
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

@MainActor
@Test func completedCleanupInvalidatesResultsAndDismissalStartsFreshScan() async {
    let writer = ReceiptWriterSpy()
    let freshSnapshot = ScanSnapshot(
        id: UUID(),
        startedAt: Date(),
        completedAt: Date(),
        candidates: [],
        completedScannerIDs: ["fixture"],
        failures: []
    )
    let environment = AppEnvironment.partialCleanupFixture(
        receiptWriter: writer,
        rescanSnapshot: freshSnapshot
    )
    let store = AppStore(environment: environment)

    await store.scan()
    store.selectAllSafe()
    await store.confirmCleanup(riskAcknowledged: false)

    #expect(store.phase == .completed)
    #expect(store.snapshot == nil)
    #expect(store.selectedCandidateIDs.isEmpty)

    store.dismissCompletion()
    #expect(store.phase == .scanning)

    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: .seconds(1))
    while store.phase != .results && clock.now < deadline {
        await Task.yield()
    }

    #expect(store.phase == .results)
    #expect(store.snapshot?.id == freshSnapshot.id)
    #expect(store.candidates.isEmpty)
}

@MainActor
@Test func cleanupKeepsCompletedReportWhenReceiptWriteFails() async {
    let snapshot = ScanSnapshot.mixedRiskFixture
    let environment = AppEnvironment(
        scanEvents: {
            AsyncStream { continuation in
                continuation.yield(.finished(snapshot))
                continuation.finish()
            }
        },
        makePlan: { snapshot, ids, acknowledged in
            try CleanupPlanner().makePlan(
                snapshot: snapshot,
                selectedIDs: ids,
                riskAcknowledged: acknowledged
            )
        },
        execute: { plan in
            CleanupReport(
                id: UUID(),
                planID: plan.id,
                startedAt: Date(),
                completedAt: Date(),
                outcomes: plan.operations.map { operation in
                    CleanupOutcome(
                        operationID: operation.id,
                        originalURL: operation.url,
                        resultingTrashURL: nil,
                        action: operation.action,
                        estimatedBytes: operation.estimatedBytes,
                        actualReclaimedBytes: operation.estimatedBytes,
                        status: .succeeded,
                        error: nil
                    )
                }
            )
        },
        writeReceipt: { _, _ in throw CocoaError(.fileWriteNoPermission) },
        freeDiskBytes: { 1_000 },
        loadReceipts: { [] }
    )
    let store = AppStore(environment: environment)

    await store.scan()
    store.selectAllSafe()
    await store.confirmCleanup(riskAcknowledged: false)

    #expect(store.phase == .completed)
    #expect(store.cleanupReport != nil)
    #expect(store.errorMessage?.contains("receipt could not be saved") == true)
}
