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
    public let descendantSignature: String?

    public init(
        canonicalPath: String,
        resourceIdentifier: String?,
        modificationDate: Date?,
        fileType: String,
        descendantSignature: String? = nil
    ) {
        self.canonicalPath = canonicalPath
        self.resourceIdentifier = resourceIdentifier
        self.modificationDate = modificationDate
        self.fileType = fileType
        self.descendantSignature = descendantSignature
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
    public let runtimeBundleIdentifier: String?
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
        runtimeBundleIdentifier: String? = nil,
        risk: RiskLevel,
        proposedAction: CleanupAction,
        isSelectedByDefault: Bool,
        fingerprints: [FileFingerprint],
        permissionStatus: PermissionStatus
    ) {
        precondition(
            Self.hasAlignedLocations(
                urls: urls,
                allowedRoots: allowedRoots,
                fingerprints: fingerprints
            ),
            "CleanupCandidate urls, allowedRoots, and fingerprints must have equal counts"
        )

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
        self.runtimeBundleIdentifier = runtimeBundleIdentifier
        self.risk = risk
        self.proposedAction = proposedAction
        self.isSelectedByDefault = isSelectedByDefault
        self.fingerprints = fingerprints
        self.permissionStatus = permissionStatus
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let urls = try container.decode([URL].self, forKey: .urls)
        let allowedRoots = try container.decode([URL].self, forKey: .allowedRoots)
        let fingerprints = try container.decode([FileFingerprint].self, forKey: .fingerprints)

        guard Self.hasAlignedLocations(
            urls: urls,
            allowedRoots: allowedRoots,
            fingerprints: fingerprints
        ) else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "CleanupCandidate urls, allowedRoots, and fingerprints must have equal counts"
                )
            )
        }

        id = try container.decode(UUID.self, forKey: .id)
        displayName = try container.decode(String.self, forKey: .displayName)
        category = try container.decode(ResourceCategory.self, forKey: .category)
        resourceKind = try container.decode(String.self, forKey: .resourceKind)
        self.urls = urls
        self.allowedRoots = allowedRoots
        logicalBytes = try container.decode(Int64.self, forKey: .logicalBytes)
        allocatedBytes = try container.decode(Int64.self, forKey: .allocatedBytes)
        evidence = try container.decode([DiscoveryEvidence].self, forKey: .evidence)
        bundleIdentifier = try container.decodeIfPresent(String.self, forKey: .bundleIdentifier)
        runtimeBundleIdentifier = try container.decodeIfPresent(String.self, forKey: .runtimeBundleIdentifier)
        risk = try container.decode(RiskLevel.self, forKey: .risk)
        proposedAction = try container.decode(CleanupAction.self, forKey: .proposedAction)
        isSelectedByDefault = try container.decode(Bool.self, forKey: .isSelectedByDefault)
        self.fingerprints = fingerprints
        permissionStatus = try container.decode(PermissionStatus.self, forKey: .permissionStatus)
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
            runtimeBundleIdentifier: runtimeBundleIdentifier,
            risk: risk,
            proposedAction: proposedAction,
            isSelectedByDefault: status == .available
                ? CleanupPolicy.decision(for: risk, proposedAction: proposedAction).isSelectedByDefault
                : false,
            fingerprints: fingerprints,
            permissionStatus: status
        )
    }

    public func withRuntimeBundleIdentifier(_ runtimeBundleIdentifier: String?) -> CleanupCandidate {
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
            runtimeBundleIdentifier: runtimeBundleIdentifier,
            risk: risk,
            proposedAction: proposedAction,
            isSelectedByDefault: isSelectedByDefault,
            fingerprints: fingerprints,
            permissionStatus: permissionStatus
        )
    }

    private static func hasAlignedLocations(
        urls: [URL],
        allowedRoots: [URL],
        fingerprints: [FileFingerprint]
    ) -> Bool {
        urls.count == allowedRoots.count && urls.count == fingerprints.count
    }
}
