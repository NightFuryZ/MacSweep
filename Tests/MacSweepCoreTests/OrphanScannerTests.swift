import Foundation
import Testing
@testable import MacSweepCore

@Test func exactBundleIDWithoutInstalledOwnerIsReview() {
    let orphan = OrphanEvidence(
        url: URL(fileURLWithPath: "/Users/test/Library/Preferences/dev.kiro.desktop.plist"),
        bundleIdentifier: "dev.kiro.desktop",
        kind: .exactBundleIdentifier,
        allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Preferences"),
        fingerprint: .fixture("orphan"),
        bytes: 42
    )

    let candidate = OrphanScanner(installedBundleIDs: [], evidence: [orphan]).candidates()[0]

    #expect(candidate.risk == .review)
    #expect(candidate.proposedAction == .moveToTrash)
    #expect(candidate.permissionStatus == .available)
}

@Test func nameOnlyOrphanIsRiskyAndReportOnly() {
    let orphan = OrphanEvidence(
        url: URL(fileURLWithPath: "/Users/test/Library/Application Support/Kiro"),
        bundleIdentifier: nil,
        kind: .nameSimilarity,
        allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Application Support"),
        fingerprint: .fixture("name"),
        bytes: 42
    )

    let candidate = OrphanScanner(installedBundleIDs: [], evidence: [orphan]).candidates()[0]

    #expect(candidate.risk == .risky)
    #expect(candidate.proposedAction == .reportOnly)
    #expect(candidate.permissionStatus == .available)
}

@Test func sharedOwnershipOrphanStaysRisky() {
    let orphan = OrphanEvidence(
        url: URL(fileURLWithPath: "/Users/test/Library/Group Containers/group.shared"),
        bundleIdentifier: nil,
        kind: .sharedOwnership,
        allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Group Containers"),
        fingerprint: .fixture("shared"),
        bytes: 64
    )

    let candidate = OrphanScanner(installedBundleIDs: [], evidence: [orphan]).candidates()[0]

    #expect(candidate.risk == .risky)
    #expect(candidate.proposedAction == .reportOnly)
}
