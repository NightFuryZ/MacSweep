public struct PolicyDecision: Codable, Hashable, Sendable {
    public let action: CleanupAction
    public let isSelectedByDefault: Bool
    public let requiresRiskAcknowledgement: Bool

    public init(
        action: CleanupAction,
        isSelectedByDefault: Bool,
        requiresRiskAcknowledgement: Bool
    ) {
        self.action = action
        self.isSelectedByDefault = isSelectedByDefault
        self.requiresRiskAcknowledgement = requiresRiskAcknowledgement
    }
}

public enum CleanupPolicy {
    public static func decision(for risk: RiskLevel, proposedAction: CleanupAction) -> PolicyDecision {
        switch (risk, proposedAction) {
        case (.safe, .permanentDelete):
            PolicyDecision(
                action: .permanentDelete,
                isSelectedByDefault: true,
                requiresRiskAcknowledgement: false
            )
        case (.risky, let action):
            PolicyDecision(
                action: action,
                isSelectedByDefault: false,
                requiresRiskAcknowledgement: true
            )
        case (_, let action):
            PolicyDecision(
                action: action,
                isSelectedByDefault: false,
                requiresRiskAcknowledgement: false
            )
        }
    }
}
