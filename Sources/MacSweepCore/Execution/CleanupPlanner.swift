import Foundation

public enum CleanupPlanningError: Error, Equatable, Sendable {
    case candidateMissing(UUID)
    case reportOnly(UUID)
    case riskAcknowledgementRequired
    case fingerprintCountMismatch(UUID)
    case unavailable(UUID)
}

public struct CleanupPlanner: Sendable {
    public init() {}

    public func makePlan(
        snapshot: ScanSnapshot,
        selectedIDs: Set<UUID>,
        riskAcknowledged: Bool
    ) throws -> CleanupPlan {
        let snapshotIDs = Set(snapshot.candidates.map(\.id))
        if let missingID = selectedIDs.subtracting(snapshotIDs).first {
            throw CleanupPlanningError.candidateMissing(missingID)
        }

        let selected = snapshot.candidates.filter { selectedIDs.contains($0.id) }
        for candidate in selected {
            guard candidate.proposedAction != .reportOnly else {
                throw CleanupPlanningError.reportOnly(candidate.id)
            }
            guard candidate.permissionStatus == .available else {
                throw CleanupPlanningError.unavailable(candidate.id)
            }
            guard candidate.urls.count == candidate.allowedRoots.count,
                  candidate.urls.count == candidate.fingerprints.count else {
                throw CleanupPlanningError.fingerprintCountMismatch(candidate.id)
            }
        }

        let needsRiskAcknowledgement = selected.contains { $0.risk == .risky }
        guard needsRiskAcknowledgement == false || riskAcknowledged else {
            throw CleanupPlanningError.riskAcknowledgementRequired
        }

        let rawOperations = selected.flatMap { candidate in
            let count = max(candidate.urls.count, 1)
            return candidate.urls.indices.map { index in
                CleanupOperation(
                    id: UUID(),
                    candidateID: candidate.id,
                    url: candidate.urls[index],
                    allowedRoot: candidate.allowedRoots[index],
                    fingerprint: candidate.fingerprints[index],
                    action: candidate.proposedAction,
                    estimatedBytes: candidate.allocatedBytes / Int64(count),
                    runtimeBundleIdentifier: candidate.runtimeBundleIdentifier
                )
            }
        }

        let acceptedPaths = Set(
            PathDeduplicator.leafOperations(from: rawOperations.map(\.url)).map {
                $0.standardizedFileURL.path
            }
        )
        var seen: Set<String> = []
        let operations = rawOperations.filter { operation in
            let path = operation.url.standardizedFileURL.path
            return acceptedPaths.contains(path) && seen.insert(path).inserted
        }

        return CleanupPlan(
            id: UUID(),
            snapshotID: snapshot.id,
            createdAt: Date(),
            operations: operations,
            requiresRiskAcknowledgement: needsRiskAcknowledgement
        )
    }
}
