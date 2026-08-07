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
        ByteCountFormatter.string(reclaimableEntries.reduce(Int64(0)) { $0 + $1.bytes })
    }

    public var freeSpaceText: String {
        "\(ByteCountFormatter.string(freeDiskBytes)) free"
    }

    public var safeTotalText: String {
        ByteCountFormatter.string(
            reclaimableEntries
                .filter { $0.risk == .safe }
                .reduce(Int64(0)) { $0 + $1.bytes }
        )
    }

    public var reviewTotalText: String {
        ByteCountFormatter.string(
            reclaimableEntries
                .filter { $0.risk != .safe }
                .reduce(Int64(0)) { $0 + $1.bytes }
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
            self.snapshot = nil
            selectedCandidateIDs = []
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
            phase = .scanning
            startScan()
        }
    }

    private var reclaimableEntries: [ReclaimableEntry] {
        let entries = candidates.flatMap(ReclaimableEntry.entries(for:))
        let acceptedPaths = Set(
            PathDeduplicator.leafOperations(from: entries.map(\.url)).map {
                $0.standardizedFileURL.path
            }
        )

        let acceptedEntries = entries.filter { acceptedPaths.contains($0.path) }
        return Dictionary(grouping: acceptedEntries, by: \.path)
            .compactMap { _, entries in entries.max { $0.bytes < $1.bytes } }
    }
}

private struct ReclaimableEntry {
    let url: URL
    let path: String
    let risk: RiskLevel
    let bytes: Int64

    static func entries(for candidate: CleanupCandidate) -> [ReclaimableEntry] {
        guard candidate.permissionStatus == .available,
              candidate.proposedAction != .reportOnly,
              candidate.urls.isEmpty == false else {
            return []
        }

        let count = Int64(candidate.urls.count)
        let baseBytes = candidate.allocatedBytes / count
        let remainder = candidate.allocatedBytes % count

        return candidate.urls.indices.map { index in
            let url = candidate.urls[index]
            return ReclaimableEntry(
                url: url,
                path: url.standardizedFileURL.path,
                risk: candidate.risk,
                bytes: baseBytes + (index == 0 ? remainder : 0)
            )
        }
    }
}
