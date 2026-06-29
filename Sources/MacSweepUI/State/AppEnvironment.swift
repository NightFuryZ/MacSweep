import Foundation
import MacSweepCore

public struct AppEnvironment: Sendable {
    public let scanEvents: @Sendable () -> AsyncStream<ScanEvent>
    public let makePlan: @Sendable (ScanSnapshot, Set<UUID>, Bool) throws -> CleanupPlan
    public let execute: @Sendable (CleanupPlan) async -> CleanupReport
    public let writeReceipt: @Sendable (ScanSnapshot, CleanupReport) async throws -> Void
    public let freeDiskBytes: @Sendable () async -> Int64
    public let loadReceipts: @Sendable () async -> [CleanupReceipt]

    public init(
        scanEvents: @escaping @Sendable () -> AsyncStream<ScanEvent>,
        makePlan: @escaping @Sendable (ScanSnapshot, Set<UUID>, Bool) throws -> CleanupPlan,
        execute: @escaping @Sendable (CleanupPlan) async -> CleanupReport,
        writeReceipt: @escaping @Sendable (ScanSnapshot, CleanupReport) async throws -> Void,
        freeDiskBytes: @escaping @Sendable () async -> Int64,
        loadReceipts: @escaping @Sendable () async -> [CleanupReceipt]
    ) {
        self.scanEvents = scanEvents
        self.makePlan = makePlan
        self.execute = execute
        self.writeReceipt = writeReceipt
        self.freeDiskBytes = freeDiskBytes
        self.loadReceipts = loadReceipts
    }

    public static func empty() -> AppEnvironment {
        AppEnvironment(
            scanEvents: {
                AsyncStream { continuation in
                    continuation.yield(
                        .finished(
                            ScanSnapshot(
                                id: UUID(),
                                startedAt: Date(),
                                completedAt: Date(),
                                candidates: [],
                                completedScannerIDs: [],
                                failures: []
                            )
                        )
                    )
                    continuation.finish()
                }
            },
            makePlan: { _, _, _ in throw CleanupPlanningError.candidateMissing(UUID()) },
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
            freeDiskBytes: { 0 },
            loadReceipts: { [] }
        )
    }
}
