import Combine
import Foundation
import MacSweepCore

@MainActor
public final class AppStore: ObservableObject {
    public enum Phase: Equatable {
        case idle, scanning, results, confirming, cleaning, completed
    }

    @Published public private(set) var phase: Phase = .idle
    @Published public private(set) var snapshot: ScanSnapshot?
    @Published public var selectedCandidateIDs: Set<UUID> = []
    @Published public private(set) var progressText = ""
    @Published public private(set) var cleanupReport: CleanupReport?
    @Published public private(set) var freeDiskBytes: Int64 = 0
    @Published public private(set) var receipts: [CleanupReceipt] = []

    private let environment: AppEnvironment
    private var operationTask: Task<Void, Never>?

    public init(environment: AppEnvironment) {
        self.environment = environment
    }

    public func startScan() {
        guard phase != .cleaning else { return }
        operationTask?.cancel()
        operationTask = Task { await scan() }
    }

    public func scan() async {
        phase = .scanning
        freeDiskBytes = await environment.freeDiskBytes()
        receipts = await environment.loadReceipts()
        selectedCandidateIDs = []
        progressText = ""
        cleanupReport = nil

        for await event in environment.scanEvents() {
            switch event {
            case .started(let total):
                progressText = "Scanning 0 of \(total)"
            case .scannerCompleted(_, let completed, let total):
                progressText = "Scanning \(completed) of \(total)"
            case .finished(let value):
                snapshot = value
                selectedCandidateIDs = Set(
                    value.candidates.filter(\.isSelectedByDefault).map(\.id)
                )
                phase = .results
            }
        }

        operationTask = nil
    }

    public func cancelCurrentOperation() {
        operationTask?.cancel()
        operationTask = nil
        if phase == .scanning {
            phase = snapshot == nil ? .idle : .results
        }
    }
}
