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
    @Published public private(set) var errorMessage: String?

    private let environment: AppEnvironment
    private var operationTask: Task<Void, Never>?

    public init(environment: AppEnvironment) {
        self.environment = environment
    }

    public func startScan() {
        guard phase != .cleaning else { return }
        operationTask?.cancel()
        operationTask = Task(priority: .utility) { await scan() }
    }

    public func scan() async {
        defer { operationTask = nil }
        phase = .scanning
        freeDiskBytes = await environment.freeDiskBytes()
        receipts = await environment.loadReceipts()
        selectedCandidateIDs = []
        progressText = ""
        cleanupReport = nil

        for await event in environment.scanEvents() {
            if Task.isCancelled {
                break
            }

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
    }

    public func cancelCurrentOperation() {
        operationTask?.cancel()
        operationTask = nil
        if phase == .scanning {
            phase = snapshot == nil ? .idle : .results
        }
    }

    public var candidates: [CleanupCandidate] {
        snapshot?.candidates ?? []
    }

    public var selectedCandidates: [CleanupCandidate] {
        candidates.filter { selectedCandidateIDs.contains($0.id) }
    }

    public var reclaimableText: String {
        ByteCountFormatter.string(candidates.reduce(Int64(0)) { $0 + $1.allocatedBytes })
    }

    public var freeSpaceText: String {
        "\(ByteCountFormatter.string(freeDiskBytes)) free"
    }

    public var safeTotalText: String {
        ByteCountFormatter.string(
            candidates.filter { $0.risk == .safe }.reduce(Int64(0)) { $0 + $1.allocatedBytes }
        )
    }

    public var reviewTotalText: String {
        ByteCountFormatter.string(
            candidates.filter { $0.risk != .safe }.reduce(Int64(0)) { $0 + $1.allocatedBytes }
        )
    }

    public func selectAllSafe() {
        selectedCandidateIDs = Set(
            candidates
                .filter { $0.risk == .safe && $0.proposedAction != .reportOnly }
                .map(\.id)
        )
    }

    public func loadHistory() async {
        receipts = await environment.loadReceipts()
    }

    public func beginConfirmation() {
        guard selectedCandidateIDs.isEmpty == false else { return }
        phase = .confirming
    }

    public func confirmCleanup(riskAcknowledged: Bool) async {
        guard let snapshot else { return }
        do {
            let plan = try environment.makePlan(snapshot, selectedCandidateIDs, riskAcknowledged)
            phase = .cleaning
            let report = await environment.execute(plan)
            cleanupReport = report
            freeDiskBytes = await environment.freeDiskBytes()
            phase = .completed
            do {
                try await environment.writeReceipt(snapshot, report)
                receipts = await environment.loadReceipts()
                errorMessage = nil
            } catch {
                errorMessage = "Cleanup completed, but the receipt could not be saved: \(error)"
            }
        } catch {
            errorMessage = String(describing: error)
            phase = .results
        }
    }

    public func cancelConfirmation() {
        if phase == .confirming {
            phase = .results
        }
    }

    public func dismissCompletion() {
        if phase == .completed {
            phase = .results
        }
    }
}
