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

        scanRules: for rule in rules {
            for relativePath in rule.relativePaths {
                if Task.isCancelled {
                    break scanRules
                }

                let url = rule.root.appending(path: relativePath)
                do {
                    guard let inspected = try await context.fileSystem.inspect(url) else {
                        continue
                    }

                    if let minimumAge = rule.minimumAge,
                       inspected.modificationDate.map({ context.now.timeIntervalSince($0) < minimumAge }) == true {
                        continue
                    }

                    if inspected.fingerprint.fileType == "directory",
                       rule.minimumAge != nil {
                        var emittedChildCandidate = false
                        do {
                            let children = try await context.fileSystem.children(of: url)
                            for child in children {
                                if Task.isCancelled {
                                    break scanRules
                                }

                                do {
                                    guard let childEntry = try await context.fileSystem.inspect(child) else {
                                        continue
                                    }
                                    if let minimumAge = rule.minimumAge,
                                       childEntry.modificationDate.map({ context.now.timeIntervalSince($0) < minimumAge }) == true {
                                        continue
                                    }
                                    appendCandidate(
                                        url: child,
                                        entry: childEntry,
                                        rule: rule,
                                        displayName: child.deletingPathExtension().lastPathComponent,
                                        candidates: &candidates
                                    )
                                    emittedChildCandidate = true
                                } catch {
                                    failures.append("\(child.path): \(error)")
                                }
                            }
                            if emittedChildCandidate == false {
                                appendCandidate(
                                    url: url,
                                    entry: inspected,
                                    rule: rule,
                                    displayName: rule.displayName,
                                    candidates: &candidates
                                )
                            }
                        } catch {
                            failures.append("\(url.path): \(error)")
                        }
                        continue
                    }

                    appendCandidate(
                        url: url,
                        entry: inspected,
                        rule: rule,
                        displayName: rule.displayName,
                        candidates: &candidates
                    )
                } catch {
                    failures.append("\(url.path): \(error)")
                }
            }
        }

        let failure = failures.isEmpty
            ? nil
            : ScannerFailure(scannerID: id, message: failures.joined(separator: "\n"))
        return ScannerResult(scannerID: id, candidates: candidates, failure: failure)
    }

    private func appendCandidate(
        url: URL,
        entry: ScanEntry,
        rule: CleanupRule,
        displayName: String,
        candidates: inout [CleanupCandidate]
    ) {
        let decision = CleanupPolicy.decision(
            for: rule.risk,
            proposedAction: rule.action
        )
        candidates.append(
            CleanupCandidate(
                id: UUID(),
                displayName: displayName,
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
