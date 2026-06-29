import Foundation

public struct TrashScanner: ResourceScanner {
    public let id = "trash"
    public let trashURL: URL

    public init(trashURL: URL) {
        self.trashURL = trashURL
    }

    public func scan(context: ScanContext) async -> ScannerResult {
        do {
            let children = try await context.fileSystem.children(of: trashURL)
            var entries: [(URL, ScanEntry)] = []
            var failures: [String] = []

            for child in children {
                do {
                    guard let entry = try await context.fileSystem.inspect(child) else {
                        continue
                    }
                    entries.append((child, entry))
                } catch {
                    failures.append("\(child.path): \(error)")
                }
            }

            let candidates = entries.isEmpty
                ? []
                : [Self.candidate(children: entries, trashURL: trashURL)]
            let failure = failures.isEmpty
                ? nil
                : ScannerFailure(scannerID: id, message: failures.joined(separator: "\n"))

            return ScannerResult(
                scannerID: id,
                candidates: candidates,
                failure: failure
            )
        } catch {
            return ScannerResult(
                scannerID: id,
                candidates: [],
                failure: ScannerFailure(scannerID: id, message: String(describing: error))
            )
        }
    }

    public static func candidate(
        children: [(URL, ScanEntry)],
        trashURL: URL
    ) -> CleanupCandidate {
        CleanupCandidate(
            id: UUID(),
            displayName: "Trash",
            category: .trash,
            resourceKind: "trash",
            urls: children.map(\.0),
            allowedRoots: Array(repeating: trashURL, count: children.count),
            logicalBytes: children.reduce(0) { $0 + $1.1.logicalBytes },
            allocatedBytes: children.reduce(0) { $0 + $1.1.allocatedBytes },
            evidence: [
                DiscoveryEvidence(
                    kind: .explicitRule,
                    detail: "Standalone Trash contents"
                )
            ],
            bundleIdentifier: nil,
            risk: .risky,
            proposedAction: .permanentDelete,
            isSelectedByDefault: false,
            fingerprints: children.map(\.1.fingerprint),
            permissionStatus: .available
        )
    }
}
