import SwiftUI
import MacSweepCore

public struct CandidateTableView: View {
    @ObservedObject var store: AppStore
    let section: CleanerSection
    let searchText: String
    let selectedRisk: Set<RiskLevel>
    @Binding var inspectedCandidateID: UUID?

    public init(
        store: AppStore,
        section: CleanerSection,
        searchText: String,
        selectedRisk: Set<RiskLevel>,
        inspectedCandidateID: Binding<UUID?>
    ) {
        self.store = store
        self.section = section
        self.searchText = searchText
        self.selectedRisk = selectedRisk
        _inspectedCandidateID = inspectedCandidateID
    }

    private var rows: [CleanupCandidate] {
        let category: ResourceCategory? = switch section {
        case .caches:
            .cachesAndLogs
        case .applications:
            .applications
        case .orphans:
            .orphanedResources
        case .developer:
            .developerResources
        case .trash:
            .trash
        case .overview, .history:
            nil
        }

        return CandidateFilter(
            category: category,
            risks: selectedRisk,
            searchText: searchText
        )
        .apply(to: store.candidates)
        .sorted { $0.allocatedBytes > $1.allocatedBytes }
    }

    public var body: some View {
        HSplitView {
            if section == .history {
                historyPlaceholder
            } else {
                tableView
            }

            if let candidate = rows.first(where: { $0.id == inspectedCandidateID }) {
                CandidateInspectorView(candidate: candidate)
                    .frame(minWidth: 240, idealWidth: 280)
            }
        }
        .frame(minWidth: 620)
        .animation(.default, value: rows.map(\.id))
    }

    private var historyPlaceholder: some View {
        Group {
            if let report = store.cleanupReport {
                CompletionView(report: report)
            } else if store.receipts.isEmpty == false {
                List(store.receipts, id: \.id) { receipt in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(receipt.appVersion)
                        Text(receipt.report.completedAt, style: .date)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                ContentUnavailableView(
                    "No History Yet",
                    systemImage: "clock",
                    description: Text("Cleanup receipts will appear here after a run.")
                )
            }
        }
    }

    private var tableView: some View {
        Table(rows, selection: $inspectedCandidateID) {
            TableColumn("") { candidate in
                Toggle("", isOn: selection(candidate))
                    .labelsHidden()
                    .disabled(store.isCandidateSelectable(candidate) == false)
                    .help(selectionHelp(candidate))
            }
            .width(34)

            TableColumn("Name", value: \.displayName)

            TableColumn("Risk") { candidate in
                Text(candidate.risk.rawValue.capitalized)
            }
            .width(90)

            TableColumn("Size") { candidate in
                Text(ByteCountFormatter.string(candidate.allocatedBytes))
            }
            .width(90)
        }
    }

    private func selection(_ candidate: CleanupCandidate) -> Binding<Bool> {
        Binding(
            get: { store.selectedCandidateIDs.contains(candidate.id) },
            set: { selected in
                store.setCandidateSelection(candidate.id, selected: selected)
            }
        )
    }

    private func selectionHelp(_ candidate: CleanupCandidate) -> String {
        if candidate.permissionStatus != .available {
            return "This item is unavailable until the required permission or runtime condition is resolved."
        }
        if candidate.proposedAction == .reportOnly {
            return "This item is informational and cannot be cleaned automatically."
        }
        return "Include this item in the next cleanup."
    }
}

public struct CandidateInspectorView: View {
    let candidate: CleanupCandidate

    public var body: some View {
        Form {
            LabeledContent("Risk", value: candidate.risk.rawValue.capitalized)
            LabeledContent("Action", value: candidate.proposedAction.rawValue)
            LabeledContent("Size", value: ByteCountFormatter.string(candidate.allocatedBytes))

            Section("Evidence") {
                ForEach(candidate.evidence, id: \.self) { evidence in
                    Text(evidence.detail)
                }
            }

            Section("Paths") {
                ForEach(candidate.urls, id: \.self) { url in
                    Text(url.path)
                        .textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.trailing, 12)
    }
}
