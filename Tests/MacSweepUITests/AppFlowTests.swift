import Foundation
import Testing
@testable import MacSweepCore
@testable import MacSweepUI

@MainActor
@Test func scanConfirmCleanReceiptFlowReportsPartialSuccess() async {
    let writer = ReceiptWriterSpy()
    let environment = AppEnvironment.partialCleanupFixture(receiptWriter: writer)
    let store = AppStore(environment: environment)

    await store.scan()
    store.selectAllSafe()
    await store.confirmCleanup(riskAcknowledged: false)

    #expect(store.phase == .completed)
    #expect(store.cleanupReport?.outcomes.map(\.status) == [.succeeded, .failed])
    #expect(await writer.writeCount == 1)
}
