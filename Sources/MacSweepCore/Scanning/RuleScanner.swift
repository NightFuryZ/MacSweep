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
                    let inspected = if rule.minimumAge == nil {
                        try await context.fileSystem.inspect(url)
                    } else {
                        try await context.fileSystem.inspectShallow(url)
                    }
                    guard let inspected,
                          inspected.fingerprint.fileType != "symbolicLink" else {
                        continue
                    }

                    if let minimumAge = rule.minimumAge {
                        if inspected.fingerprint.fileType == "directory" {
                            let aged = await agedLeafCandidates(
                                in: url,
                                rootEntry: inspected,
                                rule: rule,
                                minimumAge: minimumAge,
                                context: context
                            )
                            candidates.append(contentsOf: aged.candidates)
                            failures.append(contentsOf: aged.failures)
                        } else if isOldEnough(
                            inspected.modificationDate,
                            minimumAge: minimumAge,
                            now: context.now
                        ) {
                            appendCandidate(
                                url: url,
                                entry: inspected,
                                rule: rule,
                                displayName: rule.displayName,
                                candidates: &candidates
                            )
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

    private func agedLeafCandidates(
        in root: URL,
        rootEntry: ScanEntry,
        rule: CleanupRule,
        minimumAge: TimeInterval,
        context: ScanContext
    ) async -> (candidates: [CleanupCandidate], failures: [String]) {
        var candidates: [CleanupCandidate] = []
        var failures: [String] = []
        var pendingDirectories = [(url: root, entry: rootEntry, isRoot: true)]
        var directoryIndex = 0

        while directoryIndex < pendingDirectories.count && Task.isCancelled == false {
            let directory = pendingDirectories[directoryIndex]
            directoryIndex += 1

            do {
                let children = try await context.fileSystem.children(of: directory.url)
                if children.isEmpty {
                    if isOldEnough(
                        directory.entry.modificationDate,
                        minimumAge: minimumAge,
                        now: context.now
                    ) {
                        appendCandidate(
                            url: directory.url,
                            entry: directory.entry,
                            rule: rule,
                            displayName: directory.isRoot
                                ? rule.displayName
                                : directory.url.deletingPathExtension().lastPathComponent,
                            candidates: &candidates
                        )
                    }
                    continue
                }

                for child in children {
                    guard Task.isCancelled == false else { break }

                    do {
                        guard let childEntry = try await context.fileSystem.inspectShallow(child),
                              childEntry.fingerprint.fileType != "symbolicLink" else {
                            continue
                        }

                        if childEntry.fingerprint.fileType == "directory" {
                            pendingDirectories.append((child, childEntry, false))
                        } else if isOldEnough(
                            childEntry.modificationDate,
                            minimumAge: minimumAge,
                            now: context.now
                        ) {
                            appendCandidate(
                                url: child,
                                entry: childEntry,
                                rule: rule,
                                displayName: child.deletingPathExtension().lastPathComponent,
                                candidates: &candidates
                            )
                        }
                    } catch {
                        failures.append("\(child.path): \(error)")
                    }
                }
            } catch {
                failures.append("\(directory.url.path): \(error)")
            }
        }

        return (candidates, failures)
    }

    private func isOldEnough(
        _ modificationDate: Date?,
        minimumAge: TimeInterval,
        now: Date
    ) -> Bool {
        guard let modificationDate else { return false }
        return now.timeIntervalSince(modificationDate) >= minimumAge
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
