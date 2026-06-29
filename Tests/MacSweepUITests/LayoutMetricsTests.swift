import Testing
@testable import MacSweepUI

@Test func approvedPopoverWidthIsStable() { #expect(LayoutMetrics.popoverWidth == 320) }
