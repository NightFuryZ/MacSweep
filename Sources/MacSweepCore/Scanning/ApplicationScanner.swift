import Foundation

public struct InstalledApplication: Hashable, Sendable {
    public let url: URL
    public let displayName: String
    public let bundleIdentifier: String
    public let version: String?
    public let isRunning: Bool
    public let isRemovable: Bool
    public let allowedRoot: URL
    public let fingerprint: FileFingerprint
    public let bytes: Int64

    public init(
        url: URL,
        displayName: String,
        bundleIdentifier: String,
        version: String?,
        isRunning: Bool,
        isRemovable: Bool,
        allowedRoot: URL,
        fingerprint: FileFingerprint,
        bytes: Int64
    ) {
        self.url = url
        self.displayName = displayName
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.isRunning = isRunning
        self.isRemovable = isRemovable
        self.allowedRoot = allowedRoot
        self.fingerprint = fingerprint
        self.bytes = bytes
    }
}

public struct OwnedResource: Hashable, Sendable {
    public let url: URL
    public let evidence: EvidenceKind
    public let allowedRoot: URL
    public let fingerprint: FileFingerprint
    public let bytes: Int64

    public init(
        url: URL,
        evidence: EvidenceKind,
        allowedRoot: URL,
        fingerprint: FileFingerprint,
        bytes: Int64
    ) {
        self.url = url
        self.evidence = evidence
        self.allowedRoot = allowedRoot
        self.fingerprint = fingerprint
        self.bytes = bytes
    }
}

public struct ApplicationScanner: Sendable {
    public let applications: [InstalledApplication]
    public let resourcesByBundleID: [String: [OwnedResource]]

    public init(
        applications: [InstalledApplication],
        resourcesByBundleID: [String: [OwnedResource]]
    ) {
        self.applications = applications
        self.resourcesByBundleID = resourcesByBundleID
    }

    public func candidates() -> [CleanupCandidate] {
        applications.compactMap { app in
            guard app.isRemovable else { return nil }

            let resources = resourcesByBundleID[app.bundleIdentifier, default: []]
            let urls = [app.url] + resources.map(\.url)
            let allowedRoots = [app.allowedRoot] + resources.map(\.allowedRoot)
            let fingerprints = [app.fingerprint] + resources.map(\.fingerprint)
            let bytes = app.bytes + resources.reduce(0) { $0 + $1.bytes }
            let evidence = [
                DiscoveryEvidence(kind: .exactBundleIdentifier, detail: app.bundleIdentifier)
            ] + resources.map { resource in
                DiscoveryEvidence(kind: resource.evidence, detail: resource.url.path)
            }

            let risk: RiskLevel = app.isRunning ? .risky : .review
            let decision = CleanupPolicy.decision(
                for: risk,
                proposedAction: .moveToTrash
            )

            return CleanupCandidate(
                id: UUID(),
                displayName: app.displayName,
                category: .applications,
                resourceKind: "application",
                urls: urls,
                allowedRoots: allowedRoots,
                logicalBytes: bytes,
                allocatedBytes: bytes,
                evidence: evidence,
                bundleIdentifier: app.bundleIdentifier,
                runtimeBundleIdentifier: app.bundleIdentifier,
                risk: risk,
                proposedAction: decision.action,
                isSelectedByDefault: decision.isSelectedByDefault,
                fingerprints: fingerprints,
                permissionStatus: app.isRunning ? .blocked : .available
            )
        }
    }
}
