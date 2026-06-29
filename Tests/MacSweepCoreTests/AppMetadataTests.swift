import Testing
@testable import MacSweepCore

@Test func appMetadataUsesProductIdentity() {
    #expect(AppMetadata.name == "MacSweep")
    #expect(AppMetadata.minimumSystemVersion == "15.0")
}
