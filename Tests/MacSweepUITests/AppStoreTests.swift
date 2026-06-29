import Foundation
import Testing
@testable import MacSweepCore
@testable import MacSweepUI

@MainActor
@Test func appStoreStartsWithSafeDefaultsSelected() async {
    let environment = AppEnvironment.fixture(snapshot: .mixedRiskFixture)
    let store = AppStore(environment: environment)

    await store.scan()

    #expect(store.selectedCandidateIDs == Set([ScanSnapshot.mixedRiskFixture.candidates[0].id]))
    #expect(store.phase == .results)
}
