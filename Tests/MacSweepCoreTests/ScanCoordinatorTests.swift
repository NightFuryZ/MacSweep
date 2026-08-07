import Testing
@testable import MacSweepCore

@Test func coordinatorPublishesPartialSnapshotWithoutDroppingSuccesses() async throws {
    let coordinator = ScanCoordinator(
        scanners: [
            FixtureScanner.success("cache"),
            FixtureScanner.failure("apps")
        ],
        maxConcurrent: 2
    )

    var events: [ScanEvent] = []
    for await event in coordinator.events(context: .fixture) {
        events.append(event)
    }

    let snapshot = try #require(events.compactMap(\.snapshot).last)
    #expect(snapshot.candidates.count == 1)
    #expect(snapshot.failures.map(\.scannerID) == ["apps"])
    #expect(snapshot.isPartial)
}

@Test func coordinatorRefillsAvailableSlotAndStreamsProgressImmediately() async throws {
    let probe = CoordinatorProbe(blockedScannerIDs: ["slow"])
    let coordinator = ScanCoordinator(
        scanners: [
            ControlledScanner(id: "slow", probe: probe),
            ControlledScanner(id: "fast", probe: probe),
            ControlledScanner(id: "third", probe: probe)
        ],
        maxConcurrent: 2
    )
    let recorder = ScanEventRecorder()
    let collector = Task {
        for await event in coordinator.events(context: .fixture) {
            await recorder.record(event)
        }
    }

    await probe.waitUntilCompleted("fast")
    try? await Task.sleep(for: .milliseconds(20))

    #expect(await probe.hasStarted("third"))
    #expect(await recorder.completedScannerIDs().contains("fast"))

    await probe.release("slow")
    await collector.value
}

private struct ControlledScanner: ResourceScanner {
    let id: String
    let probe: CoordinatorProbe

    func scan(context: ScanContext) async -> ScannerResult {
        await probe.start(id)
        await probe.waitIfBlocked(id)
        await probe.complete(id)
        return ScannerResult(scannerID: id, candidates: [], failure: nil)
    }
}

private actor CoordinatorProbe {
    private let blockedScannerIDs: Set<String>
    private var startedScannerIDs: Set<String> = []
    private var completedScannerIDs: Set<String> = []
    private var continuations: [String: CheckedContinuation<Void, Never>] = [:]

    init(blockedScannerIDs: Set<String>) {
        self.blockedScannerIDs = blockedScannerIDs
    }

    func start(_ id: String) {
        startedScannerIDs.insert(id)
    }

    func waitIfBlocked(_ id: String) async {
        guard blockedScannerIDs.contains(id) else { return }
        await withCheckedContinuation { continuation in
            continuations[id] = continuation
        }
    }

    func complete(_ id: String) {
        completedScannerIDs.insert(id)
    }

    func waitUntilCompleted(_ id: String) async {
        while completedScannerIDs.contains(id) == false {
            await Task.yield()
        }
    }

    func hasStarted(_ id: String) -> Bool {
        startedScannerIDs.contains(id)
    }

    func release(_ id: String) {
        continuations.removeValue(forKey: id)?.resume()
    }
}

private actor ScanEventRecorder {
    private var events: [ScanEvent] = []

    func record(_ event: ScanEvent) {
        events.append(event)
    }

    func completedScannerIDs() -> [String] {
        events.compactMap { event in
            if case .scannerCompleted(let id, _, _) = event {
                return id
            }
            return nil
        }
    }
}
