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
                        let metadata = try await fileSystem.metadata(at: child)
                        guard metadata.type != .symbolicLink else { continue }

                        var size = (logical: metadata.logicalBytes, allocated: metadata.allocatedBytes)
                        if metadata.type == .directory {
                            do {
                                size = try await fileSystem.recursiveSize(of: child)
                            } catch {
                                failures.append(failureMessage(url: child, error: error))
                            }
                        }

                        switch classify(
                            child: child,
                            root: root,
                            metadata: metadata,
                            applications: applications,
                            size: size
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
        metadata: FileMetadata,
        applications: [InstalledApplication],
        size: (logical: Int64, allocated: Int64)
    ) -> Classification {
        let basename = child.deletingPathExtension().lastPathComponent
        let exactBundleOwners = applications.filter { $0.bundleIdentifier.caseInsensitiveCompare(basename) == .orderedSame }
        if let owner = exactBundleOwners.first {
            return .owned(
                bundleID: owner.bundleIdentifier,
                resource: OwnedResource(
                    url: child,
                    evidence: .exactBundleIdentifier,
                    allowedRoot: root,
                    fingerprint: metadata.fingerprint,
                    bytes: size.allocated
                )
            )
        }

        let exactDisplayOwners = applications.filter { normalized($0.displayName) == normalized(basename) }
        if let owner = exactDisplayOwners.first, exactDisplayOwners.count == 1 {
            return .owned(
                bundleID: owner.bundleIdentifier,
                resource: OwnedResource(
                    url: child,
                    evidence: .exactDisplayName,
                    allowedRoot: root,
                    fingerprint: metadata.fingerprint,
                    bytes: size.allocated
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
                    fingerprint: metadata.fingerprint,
                    bytes: size.allocated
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
                    fingerprint: metadata.fingerprint,
                    bytes: size.allocated
                )
            )
        }

        return .orphan(
            OrphanEvidence(
                url: child,
                bundleIdentifier: nil,
                kind: .nameSimilarity,
                allowedRoot: root,
                fingerprint: metadata.fingerprint,
                bytes: size.allocated
            )
        )
    }

    private func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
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
}
