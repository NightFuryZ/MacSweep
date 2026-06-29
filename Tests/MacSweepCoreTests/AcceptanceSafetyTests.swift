import Foundation
import Testing
@testable import MacSweepCore

@Test func mixedScanCanOnlyPlanExplicitSafeSelectionWithoutAcknowledgement() throws {
    let snapshot = AcceptanceFixture.mixedSnapshot
    let safeID = try #require(snapshot.candidates.first(where: { $0.risk == .safe })?.id)

    let plan = try CleanupPlanner().makePlan(
        snapshot: snapshot,
        selectedIDs: [safeID],
        riskAcknowledged: false
    )

    #expect(plan.operations.allSatisfy { $0.action == .permanentDelete })
    #expect(plan.requiresRiskAcknowledgement == false)
    #expect(plan.operations.map(\.url) == [snapshot.candidates[0].urls[0]])
}

@Test func protectedAndStalePathsNeverReachMutationGateway() async throws {
    let protected = AcceptanceFixture.operation("/fixture/protected", action: .permanentDelete)
    let stale = AcceptanceFixture.operation("/fixture/stale", action: .moveToTrash)
    let plan = CleanupPlan(
        id: UUID(),
        snapshotID: UUID(),
        createdAt: Date(),
        operations: [protected, stale],
        requiresRiskAcknowledgement: false
    )
    let fileSystem = FakeExecutionFileSystem(
        validation: [
            protected.url.path: .protected,
            stale.url.path: .stale
        ]
    )

    let report = await CleanupExecutor(fileSystem: fileSystem).execute(plan)
    let removedPaths = await fileSystem.removedPaths
    let trashedPaths = await fileSystem.trashedPaths

    #expect(report.outcomes.allSatisfy { $0.status != .succeeded })
    #expect(removedPaths.isEmpty)
    #expect(trashedPaths.isEmpty)
}

enum AcceptanceFixture {
    static let mixedSnapshot: ScanSnapshot = {
        func candidate(_ name: String, risk: RiskLevel, action: CleanupAction, selected: Bool) -> CleanupCandidate {
            let url = URL(fileURLWithPath: "/fixture/\(name)")
            return CleanupCandidate(
                id: UUID(),
                displayName: name,
                category: .cachesAndLogs,
                resourceKind: name,
                urls: [url],
                allowedRoots: [URL(fileURLWithPath: "/fixture")],
                logicalBytes: 10,
                allocatedBytes: 10,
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
                candidate("safe", risk: .safe, action: .permanentDelete, selected: true),
                candidate("review", risk: .review, action: .moveToTrash, selected: false),
                candidate("risky", risk: .risky, action: .moveToTrash, selected: false)
            ],
            completedScannerIDs: ["acceptance"],
            failures: []
        )
    }()

    static func operation(_ path: String, action: CleanupAction) -> CleanupOperation {
        let url = URL(fileURLWithPath: path)
        return CleanupOperation(
            id: UUID(),
            candidateID: UUID(),
            url: url,
            allowedRoot: URL(fileURLWithPath: "/fixture"),
            fingerprint: .fixture(path),
            action: action,
            estimatedBytes: 10
        )
    }
}
