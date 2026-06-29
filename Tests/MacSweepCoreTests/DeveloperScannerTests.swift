import Foundation
import Testing
@testable import MacSweepCore

@Test(arguments: [
    ("xcode-derived-data", RiskLevel.safe, CleanupAction.permanentDelete),
    ("xcode-archives", RiskLevel.review, CleanupAction.moveToTrash),
    ("npm-cache", RiskLevel.safe, CleanupAction.permanentDelete),
    ("orbstack-data", RiskLevel.risky, CleanupAction.moveToTrash),
    ("docker-data", RiskLevel.risky, CleanupAction.moveToTrash),
    ("swiftpm-cache", RiskLevel.safe, CleanupAction.permanentDelete),
    ("cocoapods-cache", RiskLevel.safe, CleanupAction.permanentDelete),
    ("gradle-cache", RiskLevel.safe, CleanupAction.permanentDelete),
    ("go-build-cache", RiskLevel.safe, CleanupAction.permanentDelete),
    ("homebrew-downloads", RiskLevel.safe, CleanupAction.permanentDelete)
])
func developerRuleRisk(
    ruleID: String,
    risk: RiskLevel,
    action: CleanupAction
) {
    let rule = DeveloperRuleCatalog.rules(home: URL(fileURLWithPath: "/Users/test")).first {
        $0.id == ruleID
    }

    #expect(rule?.risk == risk)
    #expect(rule?.action == action)
}

@Test func activeRuntimeIsBlockedFromPlanning() async {
    let root = URL(fileURLWithPath: "/fixture/Group Containers")
    let rule = CleanupRule(
        id: "orbstack-data",
        displayName: "OrbStack data",
        root: root,
        relativePaths: ["HUAQ24HBR6.dev.orbstack"],
        category: .developerResources,
        risk: .risky,
        action: .moveToTrash,
        minimumAge: nil,
        explanation: "VM data"
    )
    let fileSystem = ScannerFileSystem.fixture([
        root.appending(path: "HUAQ24HBR6.dev.orbstack").path: .directory(bytes: 500)
    ])
    let scanner = RuntimeAwareScanner(
        id: "developer",
        base: RuleScanner(id: "rules", rules: [rule]),
        blockers: ["orbstack-data": "dev.orbstack"],
        isRunning: { _ in true }
    )

    let result = await scanner.scan(
        context: ScanContext(fileSystem: fileSystem, now: Date())
    )

    #expect(result.candidates[0].permissionStatus == .blocked)
    #expect(result.candidates[0].isSelectedByDefault == false)
}
