import Foundation
import Testing
@testable import MacSweepCore

@Test func plannerRejectsReportOnlyAndMissingAcknowledgement() throws {
    let fixture = CandidateFixture.riskyReportOnly

    #expect(throws: CleanupPlanningError.self) {
        try CleanupPlanner().makePlan(
            snapshot: fixture.snapshot,
            selectedIDs: [fixture.candidate.id],
            riskAcknowledged: false
        )
    }
}

@Test func plannerRequiresAcknowledgementForRiskySelection() throws {
    let fixture = CandidateFixture.riskySelectable

    #expect(throws: CleanupPlanningError.self) {
        try CleanupPlanner().makePlan(
            snapshot: fixture.snapshot,
            selectedIDs: [fixture.candidate.id],
            riskAcknowledged: false
        )
    }
}

@Test func plannerBuildsLeafPlanForAcknowledgedRiskySelection() throws {
    let fixture = CandidateFixture.riskySelectable
    let plan = try CleanupPlanner().makePlan(
        snapshot: fixture.snapshot,
        selectedIDs: [fixture.candidate.id],
        riskAcknowledged: true
    )

    #expect(plan.operations.count == 1)
    #expect(plan.requiresRiskAcknowledgement)
    #expect(plan.operations[0].url == fixture.candidate.urls[0])
}

@Test func plannerDropsNestedOperations() throws {
    let root = URL(fileURLWithPath: "/fixture/cache")
    let nested = root.appending(path: "child")
    let candidate = CleanupCandidate(
        id: UUID(),
        displayName: "Cache",
        category: .cachesAndLogs,
        resourceKind: "cache",
        urls: [root, nested],
        allowedRoots: [root, root],
        logicalBytes: 20,
        allocatedBytes: 20,
        evidence: [],
        bundleIdentifier: nil,
        risk: .safe,
        proposedAction: .permanentDelete,
        isSelectedByDefault: true,
        fingerprints: [FileFingerprint.fixture(root.path), FileFingerprint.fixture(nested.path)],
        permissionStatus: .available
    )
    let snapshot = ScanSnapshot(
        id: UUID(),
        startedAt: .distantPast,
        completedAt: Date(),
        candidates: [candidate],
        completedScannerIDs: ["cache"],
        failures: []
    )

    let plan = try CleanupPlanner().makePlan(
        snapshot: snapshot,
        selectedIDs: [candidate.id],
        riskAcknowledged: false
    )

    #expect(plan.operations.map(\.url) == [root])
}
