import Foundation
import Testing
@testable import MacSweepCore

@Test func trashCandidateTargetsChildrenNotTrashRoot() {
    let trash = URL(fileURLWithPath: "/Users/test/.Trash")
    let child = trash.appending(path: "old.dmg")

    let candidate = TrashScanner.candidate(
        children: [(child, .fixture(bytes: 500))],
        trashURL: trash
    )

    #expect(candidate.risk == .risky)
    #expect(candidate.proposedAction == .permanentDelete)
    #expect(candidate.isSelectedByDefault == false)
    #expect(candidate.urls == [child])
    #expect(candidate.allowedRoots == [trash])
}
