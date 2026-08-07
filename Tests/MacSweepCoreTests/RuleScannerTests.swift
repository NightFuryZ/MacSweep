import Foundation
import Testing
@testable import MacSweepCore

@Test func ruleScannerReturnsOnlyExplicitLeafPaths() async throws {
    let root = URL(fileURLWithPath: "/fixture/Caches")
    let fileSystem = ScannerFileSystem.fixture([
        "/fixture/Caches/browser": .directory(bytes: 400),
        "/fixture/Caches/keep": .directory(bytes: 900)
    ])
    let rule = CleanupRule(
        id: "browser-cache",
        displayName: "Browser caches",
        root: root,
        relativePaths: ["browser"],
        category: .cachesAndLogs,
        risk: .safe,
        action: .permanentDelete,
        minimumAge: nil,
        explanation: "Recreated by the browser"
    )

    let result = await RuleScanner(id: "cache", rules: [rule]).scan(
        context: ScanContext(fileSystem: fileSystem, now: Date())
    )

    #expect(result.candidates.count == 1)
    #expect(result.candidates[0].urls == [root.appending(path: "browser")])
    #expect(result.candidates[0].isSelectedByDefault)
    #expect(result.failure == nil)
}

@Test func ruleScannerFiltersEntriesNewerThanMinimumAge() async throws {
    let root = URL(fileURLWithPath: "/fixture/Logs")
    let now = Date(timeIntervalSince1970: 2_000_000_000)
    let day: TimeInterval = 86_400
    let fileSystem = ScannerFileSystem.fixture(
        [
            "/fixture/Logs/old": .directory(bytes: 800),
            "/fixture/Logs/recent": .directory(bytes: 300)
        ],
        modificationDates: [
            "/fixture/Logs/old": now.addingTimeInterval(-15 * day),
            "/fixture/Logs/recent": now.addingTimeInterval(-13 * day)
        ]
    )
    let rule = CleanupRule(
        id: "old-logs",
        displayName: "Old application logs",
        root: root,
        relativePaths: ["old", "recent"],
        category: .cachesAndLogs,
        risk: .safe,
        action: .permanentDelete,
        minimumAge: 14 * day,
        explanation: "Old diagnostic logs"
    )

    let result = await RuleScanner(id: "logs", rules: [rule]).scan(
        context: ScanContext(fileSystem: fileSystem, now: now)
    )

    #expect(result.candidates.map(\.urls) == [[root.appending(path: "old")]])
    #expect(result.failure == nil)
}

@Test func ruleScannerPreservesCandidatesWhenAnotherPathFails() async throws {
    let root = URL(fileURLWithPath: "/fixture/Caches")
    let denied = root.appending(path: "denied")
    let missing = root.appending(path: "missing")
    let fileSystem = ScannerFileSystem.fixture(
        [
            "/fixture/Caches/browser": .directory(bytes: 400),
            denied.path: .directory(bytes: 900)
        ],
        inspectionErrors: [denied.path: .denied]
    )
    let rule = CleanupRule(
        id: "browser-cache",
        displayName: "Browser caches",
        root: root,
        relativePaths: ["browser", "denied", "missing"],
        category: .cachesAndLogs,
        risk: .safe,
        action: .permanentDelete,
        minimumAge: nil,
        explanation: "Recreated by the browser"
    )

    let result = await RuleScanner(id: "cache", rules: [rule]).scan(
        context: ScanContext(fileSystem: fileSystem, now: Date())
    )

    #expect(result.candidates.map(\.urls) == [[root.appending(path: "browser")]])
    #expect(result.failure?.scannerID == "cache")
    #expect(result.failure?.message.contains(denied.path) == true)
    #expect(result.failure?.message.contains("denied") == true)
    #expect(result.failure?.message.contains(missing.path) == false)
}

@Test func ruleScannerExpandsOldDirectoriesIntoLeafCandidates() async throws {
    let root = URL(fileURLWithPath: "/fixture/Logs")
    let now = Date(timeIntervalSince1970: 2_000_000_000)
    let day: TimeInterval = 86_400
    let reportRoot = root.appending(path: "DiagnosticReports")
    let fileSystem = ScannerFileSystem.fixture(
        [
            reportRoot.path: .directory(bytes: 1_024),
            reportRoot.appending(path: "old.report").path: .file(bytes: 400),
            reportRoot.appending(path: "recent.report").path: .file(bytes: 200)
        ],
        modificationDates: [
            reportRoot.path: now.addingTimeInterval(-20 * day),
            reportRoot.appending(path: "old.report").path: now.addingTimeInterval(-20 * day),
            reportRoot.appending(path: "recent.report").path: now.addingTimeInterval(-2 * day)
        ]
    )
    let rule = CleanupRule(
        id: "old-logs",
        displayName: "Old application logs",
        root: root,
        relativePaths: ["DiagnosticReports"],
        category: .cachesAndLogs,
        risk: .safe,
        action: .permanentDelete,
        minimumAge: 14 * day,
        explanation: "Diagnostic logs older than fourteen days"
    )

    let result = await RuleScanner(id: "logs", rules: [rule]).scan(
        context: ScanContext(fileSystem: fileSystem, now: now)
    )

    #expect(result.candidates.count == 1)
    #expect(result.candidates[0].urls == [reportRoot.appending(path: "old.report")])
    #expect(result.candidates[0].displayName == "old")
    #expect(result.failure == nil)
}

@Test func ruleScannerDoesNotPromoteDirectoryWhenAllChildrenAreRecent() async throws {
    let root = URL(fileURLWithPath: "/fixture/Logs")
    let now = Date(timeIntervalSince1970: 2_000_000_000)
    let day: TimeInterval = 86_400
    let reportRoot = root.appending(path: "DiagnosticReports")
    let recentReport = reportRoot.appending(path: "recent.report")
    let fileSystem = ScannerFileSystem.fixture(
        [
            reportRoot.path: .directory(bytes: 1_024),
            recentReport.path: .file(bytes: 200)
        ],
        modificationDates: [
            reportRoot.path: now.addingTimeInterval(-20 * day),
            recentReport.path: now.addingTimeInterval(-2 * day)
        ]
    )
    let rule = CleanupRule(
        id: "old-logs",
        displayName: "Old application logs",
        root: root,
        relativePaths: ["DiagnosticReports"],
        category: .cachesAndLogs,
        risk: .safe,
        action: .permanentDelete,
        minimumAge: 14 * day,
        explanation: "Diagnostic logs older than fourteen days"
    )

    let result = await RuleScanner(id: "logs", rules: [rule]).scan(
        context: ScanContext(fileSystem: fileSystem, now: now)
    )

    #expect(result.candidates.isEmpty)
    #expect(result.failure == nil)
}

@Test func ruleScannerFindsOldLeavesInsideRecentlyModifiedDirectories() async throws {
    let root = URL(fileURLWithPath: "/fixture/Logs")
    let now = Date(timeIntervalSince1970: 2_000_000_000)
    let day: TimeInterval = 86_400
    let reportRoot = root.appending(path: "DiagnosticReports")
    let nestedDirectory = reportRoot.appending(path: "Archived")
    let oldReport = nestedDirectory.appending(path: "old.report")
    let recentReport = nestedDirectory.appending(path: "recent.report")
    let fileSystem = ScannerFileSystem.fixture(
        [
            reportRoot.path: .directory(bytes: 1_024),
            nestedDirectory.path: .directory(bytes: 800),
            oldReport.path: .file(bytes: 400),
            recentReport.path: .file(bytes: 200)
        ],
        modificationDates: [
            reportRoot.path: now.addingTimeInterval(-1 * day),
            nestedDirectory.path: now.addingTimeInterval(-1 * day),
            oldReport.path: now.addingTimeInterval(-20 * day),
            recentReport.path: now.addingTimeInterval(-2 * day)
        ]
    )
    let rule = CleanupRule(
        id: "old-logs",
        displayName: "Old application logs",
        root: root,
        relativePaths: ["DiagnosticReports"],
        category: .cachesAndLogs,
        risk: .safe,
        action: .permanentDelete,
        minimumAge: 14 * day,
        explanation: "Diagnostic logs older than fourteen days"
    )

    let result = await RuleScanner(id: "logs", rules: [rule]).scan(
        context: ScanContext(fileSystem: fileSystem, now: now)
    )

    #expect(result.candidates.map(\.urls) == [[oldReport]])
    #expect(result.failure == nil)
}

@Test func ruleScannerSkipsAgeGatedRootSymlink() async throws {
    let root = URL(fileURLWithPath: "/fixture/Logs")
    let linkedReports = root.appending(path: "DiagnosticReports")
    let fileSystem = ScannerFileSystem.fixture([
        linkedReports.path: .symbolicLink
    ])
    let rule = CleanupRule(
        id: "old-logs",
        displayName: "Old application logs",
        root: root,
        relativePaths: ["DiagnosticReports"],
        category: .cachesAndLogs,
        risk: .safe,
        action: .permanentDelete,
        minimumAge: 14 * 86_400,
        explanation: "Diagnostic logs older than fourteen days"
    )

    let result = await RuleScanner(id: "logs", rules: [rule]).scan(
        context: ScanContext(fileSystem: fileSystem, now: Date())
    )

    #expect(result.candidates.isEmpty)
    #expect(result.failure == nil)
}

@Test func defaultCacheRulesRemainExplicit() {
    let home = URL(fileURLWithPath: "/Users/fixture")
    let downloads = home.appending(path: "Downloads")

    let rules = DefaultRuleCatalog.cacheRules(home: home, downloads: downloads)

    #expect(rules.map(\.root) == [
        home.appending(path: "Library/Caches"),
        home.appending(path: "Library/Logs"),
        downloads
    ])
    #expect(rules.map(\.relativePaths) == [
        ["com.apple.Safari", "Google", "Microsoft Edge", "org.swift.swiftpm"],
        ["DiagnosticReports"],
        ["Installers"]
    ])
    #expect(rules.allSatisfy { $0.relativePaths.isEmpty == false })
}
