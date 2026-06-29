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
