import Foundation
import Testing
@testable import MacSweepCore
@testable import MacSweepUI

@Test func tableFilterCombinesCategoryRiskAndSearch() {
    let candidates = ScanSnapshot.mixedRiskFixture.candidates
    let filter = CandidateFilter(
        category: .orphanedResources,
        risks: [.review],
        searchText: "Kiro"
    )

    #expect(filter.apply(to: candidates).map(\.displayName) == ["Kiro leftovers"])
}

@Test func confirmationSummarySeparatesActions() {
    let summary = ConfirmationSummary(candidates: ScanSnapshot.mixedRiskFixture.candidates)

    #expect(summary.permanentDelete.count == 1)
    #expect(summary.moveToTrash.count == 2)
    #expect(summary.risky.count == 1)
}

@Test func receiptSummaryCountsOutcomes() {
    let report = CleanupReport(
        id: UUID(),
        planID: UUID(),
        startedAt: Date(timeIntervalSince1970: 1_700_000_000),
        completedAt: Date(timeIntervalSince1970: 1_700_000_010),
        outcomes: [
            CleanupOutcome(
                operationID: UUID(),
                originalURL: URL(fileURLWithPath: "/fixture/a"),
                resultingTrashURL: nil,
                action: .permanentDelete,
                estimatedBytes: 100,
                actualReclaimedBytes: 100,
                status: .succeeded,
                error: nil
            ),
            CleanupOutcome(
                operationID: UUID(),
                originalURL: URL(fileURLWithPath: "/fixture/b"),
                resultingTrashURL: nil,
                action: .moveToTrash,
                estimatedBytes: 50,
                actualReclaimedBytes: 0,
                status: .skipped,
                error: nil
            ),
            CleanupOutcome(
                operationID: UUID(),
                originalURL: URL(fileURLWithPath: "/fixture/c"),
                resultingTrashURL: nil,
                action: .moveToTrash,
                estimatedBytes: 25,
                actualReclaimedBytes: 0,
                status: .failed,
                error: nil
            )
        ]
    )
    let receipt = CleanupReceipt(
        id: UUID(),
        appVersion: "1.0",
        snapshotID: UUID(),
        report: report
    )

    let summary = ReceiptSummary(receipt: receipt)

    #expect(summary.succeeded == 1)
    #expect(summary.skipped == 1)
    #expect(summary.failed == 1)
    #expect(summary.actualReclaimedBytes == 100)
}
