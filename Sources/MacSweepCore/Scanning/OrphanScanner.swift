import Foundation

public struct OrphanEvidence: Hashable, Sendable {
    public let url: URL
    public let bundleIdentifier: String?
    public let kind: EvidenceKind
    public let allowedRoot: URL
    public let fingerprint: FileFingerprint
    public let bytes: Int64

    public init(
        url: URL,
        bundleIdentifier: String?,
        kind: EvidenceKind,
        allowedRoot: URL,
        fingerprint: FileFingerprint,
        bytes: Int64
    ) {
        self.url = url
        self.bundleIdentifier = bundleIdentifier
        self.kind = kind
        self.allowedRoot = allowedRoot
        self.fingerprint = fingerprint
        self.bytes = bytes
    }
}

public struct OrphanScanner: Sendable {
    public let installedBundleIDs: Set<String>
    public let evidence: [OrphanEvidence]

    public init(
        installedBundleIDs: Set<String>,
        evidence: [OrphanEvidence]
    ) {
        self.installedBundleIDs = installedBundleIDs
        self.evidence = evidence
    }

    public func candidates() -> [CleanupCandidate] {
        evidence.compactMap { item in
            if let bundleIdentifier = item.bundleIdentifier,
               installedBundleIDs.contains(bundleIdentifier) {
                return nil
            }

            let risk: RiskLevel
            let proposedAction: CleanupAction

            switch item.kind {
            case .exactBundleIdentifier, .exactDisplayName:
                risk = .review
                proposedAction = .moveToTrash
            case .nameSimilarity, .sharedOwnership:
                risk = .risky
                proposedAction = .reportOnly
            case .explicitRule:
                risk = .review
                proposedAction = .moveToTrash
            }

            let decision = CleanupPolicy.decision(
                for: risk,
                proposedAction: proposedAction
            )

            return CleanupCandidate(
                id: UUID(),
                displayName: item.url.deletingPathExtension().lastPathComponent,
                category: .orphanedResources,
                resourceKind: "orphan",
                urls: [item.url],
                allowedRoots: [item.allowedRoot],
                logicalBytes: item.bytes,
                allocatedBytes: item.bytes,
                evidence: [
                    DiscoveryEvidence(
                        kind: item.kind,
                        detail: item.bundleIdentifier ?? item.url.lastPathComponent
                    )
                ],
                bundleIdentifier: item.bundleIdentifier,
                risk: risk,
                proposedAction: decision.action,
                isSelectedByDefault: decision.isSelectedByDefault,
                fingerprints: [item.fingerprint],
                permissionStatus: .available
            )
        }
    }
}
