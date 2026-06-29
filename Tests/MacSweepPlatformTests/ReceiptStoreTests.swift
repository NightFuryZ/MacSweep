import Foundation
import Testing
@testable import MacSweepCore
@testable import MacSweepPlatform

@Test func receiptStoreRoundTripsReceiptsInReverseChronologicalOrder() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }

    let store = ReceiptStore(directory: directory)
    let oldReport = CleanupReport(
        id: UUID(),
        planID: UUID(),
        startedAt: Date(timeIntervalSince1970: 1_700_000_000),
        completedAt: Date(timeIntervalSince1970: 1_700_000_010),
        outcomes: []
    )
    let newReport = CleanupReport(
        id: UUID(),
        planID: UUID(),
        startedAt: Date(timeIntervalSince1970: 1_700_000_100),
        completedAt: Date(timeIntervalSince1970: 1_700_000_110),
        outcomes: []
    )

    let olderReceipt = CleanupReceipt(
        id: UUID(),
        appVersion: "1.0",
        snapshotID: UUID(),
        report: oldReport
    )
    let newerReceipt = CleanupReceipt(
        id: UUID(),
        appVersion: "1.0",
        snapshotID: UUID(),
        report: newReport
    )

    let olderURL = try await store.write(olderReceipt)
    let newerURL = try await store.write(newerReceipt)
    let receipts = await store.readAll()

    #expect(FileManager.default.fileExists(atPath: olderURL.path))
    #expect(FileManager.default.fileExists(atPath: newerURL.path))
    #expect(receipts.map(\.id) == [newerReceipt.id, olderReceipt.id])
    #expect(receipts.first?.report.completedAt == newReport.completedAt)
    #expect(receipts.last?.report.completedAt == oldReport.completedAt)
}
