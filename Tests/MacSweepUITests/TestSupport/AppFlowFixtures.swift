import Foundation
import Synchronization
@testable import MacSweepCore
@testable import MacSweepUI

actor ReceiptWriterSpy {
    private(set) var writeCount = 0

    func write() {
        writeCount += 1
    }
}

extension AppEnvironment {
    static func partialCleanupFixture(
        receiptWriter: ReceiptWriterSpy,
        rescanSnapshot: ScanSnapshot? = nil
    ) -> AppEnvironment {
        func safe(_ name: String) -> CleanupCandidate {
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
                risk: .safe,
                proposedAction: .permanentDelete,
                isSelectedByDefault: true,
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

        let snapshot = ScanSnapshot(
            id: UUID(),
            startedAt: .distantPast,
            completedAt: Date(),
            candidates: [safe("first"), safe("second")],
            completedScannerIDs: ["fixture"],
            failures: []
        )
        let scanIndex = Mutex(0)

        return AppEnvironment(
            scanEvents: {
                let currentSnapshot = scanIndex.withLock { index in
                    let current = index == 0 ? snapshot : (rescanSnapshot ?? snapshot)
                    index += 1
                    return current
                }
                return AsyncStream<ScanEvent> { stream in
                    stream.yield(.finished(currentSnapshot))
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
                let outcomes = plan.operations.enumerated().map { index, operation in
                    CleanupOutcome(
                        operationID: operation.id,
                        originalURL: operation.url,
                        resultingTrashURL: nil,
                        action: operation.action,
                        estimatedBytes: operation.estimatedBytes,
                        actualReclaimedBytes: index == 0 ? operation.estimatedBytes : 0,
                        status: index == 0 ? .succeeded : .failed,
                        error: index == 0
                            ? nil
                            : CleanupErrorInfo(
                                domain: "fixture",
                                code: 1,
                                message: "fixture failure"
                            )
                    )
                }

                return CleanupReport(
                    id: UUID(),
                    planID: plan.id,
                    startedAt: Date(),
                    completedAt: Date(),
                    outcomes: outcomes
                )
            },
            writeReceipt: { _, _ in
                await receiptWriter.write()
            },
            freeDiskBytes: { 1_000 },
            loadReceipts: { [] }
        )
    }
}
