import Foundation

public struct RuleScanner: ResourceScanner {
    public let id: String
    public let rules: [CleanupRule]

    public init(id: String, rules: [CleanupRule]) {
        self.id = id
        self.rules = rules
    }

    public func scan(context: ScanContext) async -> ScannerResult {
        var candidates: [CleanupCandidate] = []
        var failures: [String] = []

        for rule in rules {
            for relativePath in rule.relativePaths {
                let url = rule.root.appending(path: relativePath)
                let entry: ScanEntry

                do {
                    guard let inspected = try await context.fileSystem.inspect(url) else {
                        continue
                    }
                    entry = inspected
                } catch {
                    failures.append("\(url.path): \(error)")
                    continue
                }

                if let minimumAge = rule.minimumAge,
                   let modified = entry.modificationDate,
                   context.now.timeIntervalSince(modified) < minimumAge {
                    continue
                }

                let decision = CleanupPolicy.decision(
                    for: rule.risk,
                    proposedAction: rule.action
                )
                candidates.append(
                    CleanupCandidate(
                        id: UUID(),
                        displayName: rule.displayName,
                        category: rule.category,
                        resourceKind: rule.id,
                        urls: [url],
                        allowedRoots: [rule.root],
                        logicalBytes: entry.logicalBytes,
                        allocatedBytes: entry.allocatedBytes,
                        evidence: [
                            DiscoveryEvidence(
                                kind: .explicitRule,
                                detail: rule.explanation
                            )
                        ],
                        bundleIdentifier: nil,
                        risk: rule.risk,
                        proposedAction: decision.action,
                        isSelectedByDefault: decision.isSelectedByDefault,
                        fingerprints: [entry.fingerprint],
                        permissionStatus: .available
                    )
                )
            }
        }

        let failure = failures.isEmpty
            ? nil
            : ScannerFailure(scannerID: id, message: failures.joined(separator: "\n"))
        return ScannerResult(scannerID: id, candidates: candidates, failure: failure)
    }
}
