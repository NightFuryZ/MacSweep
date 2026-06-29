import SwiftUI
import MacSweepCore

public struct CleanerWindowView: View {
    @ObservedObject var store: AppStore
    @State private var section: CleanerSection? = .overview
    @State private var searchText = ""
    @State private var selectedRisk: Set<RiskLevel> = []
    @State private var inspectedCandidateID: UUID?

    public init(store: AppStore) {
        self.store = store
    }

    public var body: some View {
        NavigationSplitView {
            List(CleanerSection.allCases, selection: $section) { item in
                Text(item.rawValue)
                    .tag(item)
            }
            .navigationTitle("MacSweep")
        } detail: {
            Group {
                if section == .history {
                    HistoryView(receipts: store.receipts)
                        .task {
                            await store.loadHistory()
                        }
                } else {
                    VStack(spacing: 0) {
                        if store.snapshot?.isPartial == true {
                            Label(
                                "Some categories could not be scanned. Open the inspector for details.",
                                systemImage: "exclamationmark.triangle"
                            )
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.yellow.opacity(0.15))
                        }

                        CandidateTableView(
                            store: store,
                            section: section ?? .overview,
                            searchText: searchText,
                            selectedRisk: selectedRisk,
                            inspectedCandidateID: $inspectedCandidateID
                        )
                    }
                    .searchable(text: $searchText)
                }
            }
            .toolbar {
                Button {
                    store.startScan()
                } label: {
                    Label("Scan Again", systemImage: "arrow.clockwise")
                }

                if store.phase == .scanning {
                    Button {
                        store.cancelCurrentOperation()
                    } label: {
                        Label("Cancel", systemImage: "xmark.circle")
                    }
                }

                Button {
                    store.selectAllSafe()
                } label: {
                    Label("Select Safe", systemImage: "checkmark.circle")
                }

                Menu("Risk") {
                    ForEach(RiskLevel.allCases, id: \.self) { risk in
                        Toggle(
                            risk.rawValue.capitalized,
                            isOn: Binding(
                                get: { selectedRisk.contains(risk) },
                                set: { enabled in
                                    if enabled {
                                        selectedRisk.insert(risk)
                                    } else {
                                        selectedRisk.remove(risk)
                                    }
                                }
                            )
                        )
                    }
                }

                Button {
                    store.beginConfirmation()
                } label: {
                    Label("Clean Selected", systemImage: "checkmark.seal")
                }
                .disabled(canClean == false)
            }
        }
        .frame(minWidth: 860, minHeight: 560)
        .task {
            if store.phase == .idle {
                store.startScan()
            }
        }
        .sheet(
            isPresented: Binding(
                get: { store.phase == .confirming },
                set: { presented in
                    if presented == false {
                        store.cancelConfirmation()
                    }
                }
            )
        ) {
            ConfirmationSheet(store: store)
        }
        .sheet(
            item: Binding(
                get: { store.phase == .completed ? store.cleanupReport : nil },
                set: { _ in store.dismissCompletion() }
            )
        ) { report in
            CompletionView(report: report)
        }
    }

    private var canClean: Bool {
        store.phase == .results &&
        store.selectedCandidateIDs.isEmpty == false &&
        store.selectedCandidates.allSatisfy { $0.proposedAction != .reportOnly }
    }
}
