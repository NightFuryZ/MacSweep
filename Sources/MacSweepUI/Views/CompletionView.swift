import SwiftUI
import MacSweepCore

public struct CompletionView: View {
    let report: CleanupReport

    public init(report: CleanupReport) {
        self.report = report
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(ByteCountFormatter.string(
                report.outcomes.reduce(0) { $0 + $1.actualReclaimedBytes }
            ))
            .font(.title.bold())

            Text("actually reclaimed")
                .foregroundStyle(.secondary)

            List(report.outcomes, id: \.operationID) { outcome in
                HStack {
                    Text(outcome.originalURL.lastPathComponent)
                    Spacer()
                    Text(outcome.status.rawValue.capitalized)
                }
            }
        }
        .navigationTitle(
            report.outcomes.contains(where: { $0.status != .succeeded })
                ? "Cleanup Partially Completed"
                : "Cleanup Completed"
        )
        .padding()
    }
}
