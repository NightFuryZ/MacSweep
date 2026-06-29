import Foundation
import Testing
@testable import MacSweepCore

@Test func installedAppGroupsExactOwnedResources() {
    let app = InstalledApplication(
        url: URL(fileURLWithPath: "/Applications/Kiro.app"),
        displayName: "Kiro",
        bundleIdentifier: "dev.kiro.desktop",
        version: "1.0",
        isRunning: false,
        isRemovable: true,
        allowedRoot: URL(fileURLWithPath: "/Applications"),
        fingerprint: .fixture("/Applications/Kiro.app"),
        bytes: 300
    )
    let owned = OwnedResource(
        url: URL(fileURLWithPath: "/Users/test/Library/Caches/dev.kiro.desktop"),
        evidence: .exactBundleIdentifier,
        allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Caches"),
        fingerprint: .fixture("cache"),
        bytes: 700
    )

    let result = ApplicationScanner(
        applications: [app],
        resourcesByBundleID: ["dev.kiro.desktop": [owned]]
    ).candidates()

    #expect(result.count == 1)
    #expect(result[0].urls == [app.url, owned.url])
    #expect(result[0].risk == .review)
    #expect(result[0].proposedAction == .moveToTrash)
    #expect(result[0].permissionStatus == .available)
}

@Test func runningInstalledAppBecomesRiskyAndBlocked() {
    let app = InstalledApplication(
        url: URL(fileURLWithPath: "/Applications/Kiro.app"),
        displayName: "Kiro",
        bundleIdentifier: "dev.kiro.desktop",
        version: "1.0",
        isRunning: true,
        isRemovable: true,
        allowedRoot: URL(fileURLWithPath: "/Applications"),
        fingerprint: .fixture("/Applications/Kiro.app"),
        bytes: 300
    )

    let candidate = ApplicationScanner(applications: [app], resourcesByBundleID: [:]).candidates()[0]

    #expect(candidate.risk == .risky)
    #expect(candidate.proposedAction == .moveToTrash)
    #expect(candidate.permissionStatus == .blocked)
}
