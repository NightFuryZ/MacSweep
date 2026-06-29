import Foundation
import Testing
@testable import MacSweepCore
@testable import MacSweepPlatform

@Test func receiptStoreSkipsCorruptFilesAndSortsNewestFirst() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }

    let store = ReceiptStore(directory: directory)
    let olderReceipt = CleanupReceipt(
        id: UUID(),
        appVersion: "1.0",
        snapshotID: UUID(),
        report: CleanupReport(
            id: UUID(),
            planID: UUID(),
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            completedAt: Date(timeIntervalSince1970: 1_700_000_010),
            outcomes: []
        )
    )
    let newerReceipt = CleanupReceipt(
        id: UUID(),
        appVersion: "1.0",
        snapshotID: UUID(),
        report: CleanupReport(
            id: UUID(),
            planID: UUID(),
            startedAt: Date(timeIntervalSince1970: 1_700_000_100),
            completedAt: Date(timeIntervalSince1970: 1_700_000_110),
            outcomes: []
        )
    )

    _ = try await store.write(olderReceipt)
    _ = try await store.write(newerReceipt)

    let corrupt = directory.appending(path: "corrupt.json")
    try Data("not-json".utf8).write(to: corrupt)

    let receipts = await store.readAll()

    #expect(receipts.map(\.id) == [newerReceipt.id, olderReceipt.id])
}
