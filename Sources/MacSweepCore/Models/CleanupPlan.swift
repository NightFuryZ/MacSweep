import Foundation

public struct CleanupOperation: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let candidateID: UUID
    public let url: URL
    public let allowedRoot: URL
    public let fingerprint: FileFingerprint
    public let action: CleanupAction
    public let estimatedBytes: Int64
    public let runtimeBundleIdentifier: String?

    public init(
        id: UUID,
        candidateID: UUID,
        url: URL,
        allowedRoot: URL,
        fingerprint: FileFingerprint,
        action: CleanupAction,
        estimatedBytes: Int64,
        runtimeBundleIdentifier: String? = nil
    ) {
        self.id = id
        self.candidateID = candidateID
        self.url = url
        self.allowedRoot = allowedRoot
        self.fingerprint = fingerprint
        self.action = action
        self.estimatedBytes = estimatedBytes
        self.runtimeBundleIdentifier = runtimeBundleIdentifier
    }
}

public struct CleanupPlan: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let snapshotID: UUID
    public let createdAt: Date
    public let operations: [CleanupOperation]
    public let requiresRiskAcknowledgement: Bool

    public init(
        id: UUID,
        snapshotID: UUID,
        createdAt: Date,
        operations: [CleanupOperation],
        requiresRiskAcknowledgement: Bool
    ) {
        self.id = id
        self.snapshotID = snapshotID
        self.createdAt = createdAt
        self.operations = operations
        self.requiresRiskAcknowledgement = requiresRiskAcknowledgement
    }
}
