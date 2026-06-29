import Foundation
@testable import MacSweepCore
@testable import MacSweepUI

extension ScanSnapshot {
    static let mixedRiskFixture: ScanSnapshot = {
        func candidate(
            _ name: String,
            category: ResourceCategory,
            risk: RiskLevel,
            action: CleanupAction,
            selected: Bool
        ) -> CleanupCandidate {
            let url = URL(fileURLWithPath: "/fixture/\(name.replacingOccurrences(of: " ", with: "-"))")
            return CleanupCandidate(
                id: UUID(),
                displayName: name,
                category: category,
                resourceKind: name,
                urls: [url],
                allowedRoots: [URL(fileURLWithPath: "/fixture")],
                logicalBytes: 100,
                allocatedBytes: 100,
                evidence: [],
                bundleIdentifier: nil,
                risk: risk,
                proposedAction: action,
                isSelectedByDefault: selected,
                fingerprints: [
                    FileFingerprint(
                        canonicalPath: url.path,
                        resourceIdentifier: url.path,
                        modificationDate: .distantPast,
                        fileType: "directory"
                    )
                ],
                permissionStatus: .available
            )
        }

        return ScanSnapshot(
            id: UUID(),
            startedAt: .distantPast,
            completedAt: Date(),
            candidates: [
                candidate(
                    "Browser caches",
                    category: .cachesAndLogs,
                    risk: .safe,
                    action: .permanentDelete,
                    selected: true
                ),
                candidate(
                    "Kiro leftovers",
                    category: .orphanedResources,
                    risk: .review,
                    action: .moveToTrash,
                    selected: false
                ),
                candidate(
                    "OrbStack data",
                    category: .developerResources,
                    risk: .risky,
                    action: .moveToTrash,
                    selected: false
                )
            ],
            completedScannerIDs: ["fixture"],
            failures: []
        )
    }()
}

extension AppEnvironment {
    static func fixture(snapshot: ScanSnapshot) -> AppEnvironment {
        AppEnvironment(
            scanEvents: {
                AsyncStream { stream in
                    stream.yield(.finished(snapshot))
                    stream.finish()
                }
            },
            makePlan: { snapshot, ids, acknowledged in
                try CleanupPlanner().makePlan(
                    snapshot: snapshot,
                    selectedIDs: ids,
                    riskAcknowledged: acknowledged
                )
            },
            execute: { plan in
                CleanupReport(
                    id: UUID(),
                    planID: plan.id,
                    startedAt: Date(),
                    completedAt: Date(),
                    outcomes: []
                )
            },
            writeReceipt: { _, _ in },
            freeDiskBytes: { 1_000 },
            loadReceipts: { [] }
        )
    }
}
