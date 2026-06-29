import Foundation
import MacSweepCore

public struct CandidateFilter: Sendable {
    public let category: ResourceCategory?
    public let risks: Set<RiskLevel>
    public let searchText: String

    public init(category: ResourceCategory?, risks: Set<RiskLevel>, searchText: String) {
        self.category = category
        self.risks = risks
        self.searchText = searchText
    }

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

public enum CleanerSection: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case caches = "Caches & Logs"
    case applications = "Applications"
    case orphans = "Orphaned Resources"
    case developer = "Developer Resources"
    case trash = "Trash"
    case history = "Cleanup History"

    public var id: String { rawValue }
}
