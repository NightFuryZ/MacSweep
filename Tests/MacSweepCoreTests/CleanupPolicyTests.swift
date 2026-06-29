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
