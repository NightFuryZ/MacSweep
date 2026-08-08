import Testing
@testable import MacSweepUI

@Test func approvedPopoverWidthIsStable() { #expect(LayoutMetrics.popoverWidth == 320) }

@Test func popoverActionsUseBalancedVerticalPadding() {
    #expect(LayoutMetrics.popoverActionVerticalPadding == 12)
}
