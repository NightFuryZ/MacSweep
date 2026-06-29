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
