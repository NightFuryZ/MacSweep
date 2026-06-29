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

@Test func executorContinuesAfterProtectedPathFailure() async {
    let fixture = ExecutorFixture.protectedAndValid
    let report = await CleanupExecutor(fileSystem: fixture.fileSystem).execute(fixture.plan)

    #expect(report.outcomes[0].status == .failed)
    #expect(report.outcomes[1].status == .succeeded)
    #expect(await fixture.fileSystem.removedPaths == ["/fixture/valid"])
}
