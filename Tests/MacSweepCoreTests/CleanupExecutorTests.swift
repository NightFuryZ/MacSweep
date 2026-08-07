import Foundation
import Testing
@testable import MacSweepCore

@Test func executorSkipsStaleFingerprintAndContinues() async {
    let fixture = ExecutorFixture.staleThenValid
    let report = await CleanupExecutor(fileSystem: fixture.fileSystem).execute(fixture.plan)

    #expect(report.outcomes[0].status == .skipped)
    #expect(report.outcomes[1].status == .succeeded)
    #expect(await fixture.fileSystem.removedPaths == ["/fixture/cache/valid"])
}

@Test func executorMovesReviewDataToTrash() async {
    let fixture = ExecutorFixture.reviewItem
    let report = await CleanupExecutor(fileSystem: fixture.fileSystem).execute(fixture.plan)

    #expect(report.outcomes[0].action == .moveToTrash)
    #expect(report.outcomes[0].resultingTrashURL?.lastPathComponent == "app")
    #expect(await fixture.fileSystem.trashedPaths == ["/fixture/support/app"])
}

@Test func executorUsesOneMutationWithoutSeparatePrevalidation() async {
    let fixture = ExecutorFixture.reviewItem

    _ = await CleanupExecutor(fileSystem: fixture.fileSystem).execute(fixture.plan)

    #expect(await fixture.fileSystem.validationCount == 0)
    #expect(await fixture.fileSystem.mutationCount == 1)
}

@Test func executorContinuesAfterProtectedPathFailure() async {
    let fixture = ExecutorFixture.protectedAndValid
    let report = await CleanupExecutor(fileSystem: fixture.fileSystem).execute(fixture.plan)

    #expect(report.outcomes[0].status == .failed)
    #expect(report.outcomes[1].status == .succeeded)
    #expect(await fixture.fileSystem.removedPaths == ["/fixture/valid"])
}

@Test func executorSkipsResourcesThatStartRunningAfterScan() async {
    let operation = CleanupOperation(
        id: UUID(),
        candidateID: UUID(),
        url: URL(fileURLWithPath: "/Applications/Kiro.app"),
        allowedRoot: URL(fileURLWithPath: "/Applications"),
        fingerprint: .fixture("/Applications/Kiro.app"),
        action: .moveToTrash,
        estimatedBytes: 10,
        runtimeBundleIdentifier: "dev.kiro.desktop"
    )
    let plan = CleanupPlan(
        id: UUID(),
        snapshotID: UUID(),
        createdAt: Date(),
        operations: [operation],
        requiresRiskAcknowledgement: false
    )
    let fileSystem = FakeExecutionFileSystem(validation: [:])
    let runtime = FakeExecutionRuntime(runningBundleIdentifiers: ["dev.kiro.desktop"])

    let report = await CleanupExecutor(fileSystem: fileSystem, runtime: runtime).execute(plan)

    #expect(report.outcomes[0].status == .skipped)
    #expect(report.outcomes[0].error?.message.contains("still in use") == true)
    #expect(await fileSystem.removedPaths.isEmpty)
    #expect(await fileSystem.trashedPaths.isEmpty)
}
