import Testing
@testable import MacSweepPlatform

@Test func platformIsLocalOnly() { #expect(PlatformSupport.usesNetwork == false) }
