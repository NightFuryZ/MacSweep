import SwiftUI
import MacSweepCore

public struct ReceiptSummary: Identifiable, Sendable {
    public let id: UUID
    public let completedAt: Date
    public let succeeded: Int
    public let skipped: Int
    public let failed: Int
    public let actualReclaimedBytes: Int64

    public init(receipt: CleanupReceipt) {
        id = receipt.id
        completedAt = receipt.report.completedAt
        succeeded = receipt.report.outcomes.filter { $0.status == .succeeded }.count
        skipped = receipt.report.outcomes.filter { $0.status == .skipped }.count
        failed = receipt.report.outcomes.filter { $0.status == .failed }.count
        actualReclaimedBytes = receipt.report.outcomes.reduce(Int64(0)) {
            $0 + $1.actualReclaimedBytes
        }
    }
}

public struct HistoryView: View {
    let receipts: [CleanupReceipt]

    public init(receipts: [CleanupReceipt]) {
        self.receipts = receipts
    }

    public var body: some View {
        let summaries = receipts
            .map(ReceiptSummary.init(receipt:))
            .sorted { $0.completedAt > $1.completedAt }

        Group {
            if summaries.isEmpty {
                ContentUnavailableView(
                    "No History Yet",
                    systemImage: "clock",
                    description: Text("Cleanup receipts will appear here after a run.")
                )
            } else {
                List(summaries) { summary in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(summary.completedAt.formatted())
                            .font(.headline)
                        Text("\(summary.succeeded) succeeded · \(summary.skipped) skipped · \(summary.failed) failed")
                            .foregroundStyle(.secondary)
                        Text(ByteCountFormatter.string(summary.actualReclaimedBytes))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
