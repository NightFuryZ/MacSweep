import Foundation

public enum ResourceCategory: String, Codable, CaseIterable, Sendable {
    case cachesAndLogs, applications, orphanedResources, developerResources, trash
}

public enum RiskLevel: String, Codable, CaseIterable, Sendable {
    case safe, review, risky
}

public enum CleanupAction: String, Codable, Sendable {
    case permanentDelete, moveToTrash, reportOnly
}

public enum PermissionStatus: String, Codable, Sendable {
    case available, blocked, missing
}

public enum EvidenceKind: String, Codable, Sendable {
    case explicitRule, exactBundleIdentifier, exactDisplayName, nameSimilarity, sharedOwnership
}

public struct DiscoveryEvidence: Codable, Hashable, Sendable {
    public let kind: EvidenceKind
    public let detail: String

    public init(kind: EvidenceKind, detail: String) {
        self.kind = kind
        self.detail = detail
    }
}

public struct FileFingerprint: Codable, Hashable, Sendable {
    public let canonicalPath: String
    public let resourceIdentifier: String?
    public let modificationDate: Date?
    public let fileType: String

    public init(
        canonicalPath: String,
        resourceIdentifier: String?,
        modificationDate: Date?,
        fileType: String
    ) {
        self.canonicalPath = canonicalPath
        self.resourceIdentifier = resourceIdentifier
        self.modificationDate = modificationDate
        self.fileType = fileType
    }
}

public struct CleanupCandidate: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let displayName: String
    public let category: ResourceCategory
    public let resourceKind: String
    public let urls: [URL]
    public let allowedRoots: [URL]
    public let logicalBytes: Int64
    public let allocatedBytes: Int64
    public let evidence: [DiscoveryEvidence]
    public let bundleIdentifier: String?
    public let risk: RiskLevel
    public let proposedAction: CleanupAction
    public let isSelectedByDefault: Bool
    public let fingerprints: [FileFingerprint]
    public let permissionStatus: PermissionStatus

    public init(
        id: UUID,
        displayName: String,
        category: ResourceCategory,
        resourceKind: String,
        urls: [URL],
        allowedRoots: [URL],
        logicalBytes: Int64,
        allocatedBytes: Int64,
        evidence: [DiscoveryEvidence],
        bundleIdentifier: String?,
        risk: RiskLevel,
        proposedAction: CleanupAction,
        isSelectedByDefault: Bool,
        fingerprints: [FileFingerprint],
        permissionStatus: PermissionStatus
    ) {
        self.id = id
        self.displayName = displayName
        self.category = category
        self.resourceKind = resourceKind
        self.urls = urls
        self.allowedRoots = allowedRoots
        self.logicalBytes = logicalBytes
        self.allocatedBytes = allocatedBytes
        self.evidence = evidence
        self.bundleIdentifier = bundleIdentifier
        self.risk = risk
        self.proposedAction = proposedAction
        self.isSelectedByDefault = isSelectedByDefault
        self.fingerprints = fingerprints
        self.permissionStatus = permissionStatus
    }

    public func withPermissionStatus(_ status: PermissionStatus) -> CleanupCandidate {
        CleanupCandidate(
            id: id,
            displayName: displayName,
            category: category,
            resourceKind: resourceKind,
            urls: urls,
            allowedRoots: allowedRoots,
            logicalBytes: logicalBytes,
            allocatedBytes: allocatedBytes,
            evidence: evidence,
            bundleIdentifier: bundleIdentifier,
            risk: risk,
            proposedAction: proposedAction,
            isSelectedByDefault: status == .available ? isSelectedByDefault : false,
            fingerprints: fingerprints,
            permissionStatus: status
        )
    }
}
