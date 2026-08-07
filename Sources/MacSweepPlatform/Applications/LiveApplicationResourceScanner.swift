import Foundation
import MacSweepCore

public struct LiveApplicationResourceScanner: ResourceScanner {
    public let id = "applications-and-orphans"
    public let workspace: any WorkspaceGateway
    public let fileSystem: any FileSystemGateway
    public let applicationRoots: [URL]
    public let supportRoots: [URL]

    public init(
        workspace: any WorkspaceGateway,
        fileSystem: any FileSystemGateway,
        applicationRoots: [URL],
        supportRoots: [URL]
    ) {
        self.workspace = workspace
        self.fileSystem = fileSystem
        self.applicationRoots = applicationRoots
        self.supportRoots = supportRoots
    }

    public func scan(context: ScanContext) async -> ScannerResult {
        let applications = await workspace.installedApplications(in: applicationRoots)
        let installedBundleIDs = Set(applications.map(\.bundleIdentifier))
        let applicationIndex = ApplicationIndex(applications: applications)

        var ownedResourcesByBundleID: [String: [OwnedResource]] = [:]
        var orphanEvidence: [OrphanEvidence] = []
        var failures: [String] = []

        scanRoots: for root in supportRoots {
            if Task.isCancelled {
                break scanRoots
            }

            do {
                let children = try await fileSystem.children(of: root)
                for child in children {
                    if Task.isCancelled {
                        break scanRoots
                    }

                    do {
                        guard let entry = try await fileSystem.inspect(child),
                              entry.fingerprint.fileType != FileEntryType.symbolicLink.rawValue else {
                            continue
                        }

                        switch classify(
                            child: child,
                            root: root,
                            fingerprint: entry.fingerprint,
                            applicationIndex: applicationIndex,
                            allocatedBytes: entry.allocatedBytes
                        ) {
                        case .owned(let bundleID, let resource):
                            ownedResourcesByBundleID[bundleID, default: []].append(resource)
                        case .orphan(let evidence):
                            orphanEvidence.append(evidence)
                        case .ignored:
                            break
                        }
                    } catch {
                        failures.append(failureMessage(url: child, error: error))
                    }
                }
            } catch {
                failures.append(failureMessage(url: root, error: error))
            }
        }

        let candidates = ApplicationScanner(
            applications: applications,
            resourcesByBundleID: ownedResourcesByBundleID
        ).candidates() + OrphanScanner(
            installedBundleIDs: installedBundleIDs,
            evidence: orphanEvidence
        ).candidates()

        return ScannerResult(
            scannerID: id,
            candidates: candidates,
            failure: failures.isEmpty ? nil : ScannerFailure(
                scannerID: id,
                message: failures.joined(separator: "\n")
            )
        )
    }

    private enum Classification {
        case owned(bundleID: String, resource: OwnedResource)
        case orphan(OrphanEvidence)
        case ignored
    }

    private func classify(
        child: URL,
        root: URL,
        fingerprint: FileFingerprint,
        applicationIndex: ApplicationIndex,
        allocatedBytes: Int64
    ) -> Classification {
        let basename = child.deletingPathExtension().lastPathComponent
        if let owner = applicationIndex.bundleOwner(for: basename) {
            return .owned(
                bundleID: owner.bundleIdentifier,
                resource: OwnedResource(
                    url: child,
                    evidence: .exactBundleIdentifier,
                    allowedRoot: root,
                    fingerprint: fingerprint,
                    bytes: allocatedBytes
                )
            )
        }

        if let owner = applicationIndex.uniqueDisplayOwner(for: basename) {
            return .owned(
                bundleID: owner.bundleIdentifier,
                resource: OwnedResource(
                    url: child,
                    evidence: .exactDisplayName,
                    allowedRoot: root,
                    fingerprint: fingerprint,
                    bytes: allocatedBytes
                )
            )
        }

        if root.lastPathComponent == "Group Containers" {
            return .orphan(
                OrphanEvidence(
                    url: child,
                    bundleIdentifier: nil,
                    kind: .sharedOwnership,
                    allowedRoot: root,
                    fingerprint: fingerprint,
                    bytes: allocatedBytes
                )
            )
        }

        if isLikelyBundleIdentifier(basename) {
            return .orphan(
                OrphanEvidence(
                    url: child,
                    bundleIdentifier: basename,
                    kind: .exactBundleIdentifier,
                    allowedRoot: root,
                    fingerprint: fingerprint,
                    bytes: allocatedBytes
                )
            )
        }

        return .orphan(
            OrphanEvidence(
                url: child,
                bundleIdentifier: nil,
                kind: .nameSimilarity,
                allowedRoot: root,
                fingerprint: fingerprint,
                bytes: allocatedBytes
            )
        )
    }

    private func isLikelyBundleIdentifier(_ value: String) -> Bool {
        let parts = value.split(separator: ".")
        guard parts.count >= 2 else { return false }
        guard value == value.lowercased() else { return false }
        return parts.allSatisfy { part in
            part.isEmpty == false && part.allSatisfy { character in
                character.isLetter || character.isNumber || character == "-"
            }
        }
    }

    private func failureMessage(url: URL, error: Error) -> String {
        "\(url.path): \(error)"
    }

    private struct ApplicationIndex {
        private let bundleOwners: [String: InstalledApplication]
        private let displayOwners: [String: [InstalledApplication]]

        init(applications: [InstalledApplication]) {
            let bundleGroups = Dictionary(grouping: applications) {
                Self.normalized($0.bundleIdentifier)
            }
            bundleOwners = bundleGroups.compactMapValues { $0.first }
            displayOwners = Dictionary(grouping: applications) {
                Self.normalized($0.displayName)
            }
        }

        func bundleOwner(for value: String) -> InstalledApplication? {
            bundleOwners[Self.normalized(value)]
        }

        func uniqueDisplayOwner(for value: String) -> InstalledApplication? {
            let owners = displayOwners[Self.normalized(value), default: []]
            return owners.count == 1 ? owners[0] : nil
        }

        private static func normalized(_ value: String) -> String {
            value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
    }
}
