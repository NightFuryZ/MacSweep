import SwiftUI
import MacSweepCore

public struct ConfirmationSheet: View {
    @ObservedObject var store: AppStore
    @State private var riskAcknowledged = false

    public init(store: AppStore) {
        self.store = store
    }

    public var body: some View {
        let summary = ConfirmationSummary(candidates: store.selectedCandidates)

        VStack(alignment: .leading, spacing: 16) {
            Text("Confirm Cleanup")
                .font(.title2.bold())

            if summary.permanentDelete.isEmpty == false {
                Label(
                    "Permanently delete \(summary.permanentDelete.count) cache or log items",
                    systemImage: "trash.slash"
                )
            }

            if summary.moveToTrash.isEmpty == false {
                Label(
                    "Move \(summary.moveToTrash.count) items to Trash",
                    systemImage: "trash"
                )
            }

            if summary.risky.isEmpty == false {
                Toggle(
                    "I understand the selected risky resources may contain user data",
                    isOn: $riskAcknowledged
                )
            }

            HStack {
                Button("Cancel") {
                    store.cancelConfirmation()
                }

                Spacer()

                Button("Clean Selected") {
                    Task {
                        await store.confirmCleanup(riskAcknowledged: riskAcknowledged)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(summary.risky.isEmpty == false && riskAcknowledged == false)
            }
        }
        .padding(22)
        .frame(width: 480)
    }
}
