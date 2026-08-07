import Foundation
import Testing
@testable import MacSweepCore

@Test func rejectsRootAndAllowlistRoot() throws {
    let validator = PathSafetyValidator(homeDirectory: URL(fileURLWithPath: "/Users/test"))

    #expect(throws: PathSafetyError.self) {
        try validator.validate(
            path: URL(fileURLWithPath: "/"),
            allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Caches"),
            metadata: .regularFile
        )
    }
    #expect(throws: PathSafetyError.self) {
        try validator.validate(
            path: URL(fileURLWithPath: "/Users/test/Library/Caches"),
            allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Caches"),
            metadata: .directory
        )
    }
}

@Test func allowsApplicationLeafUnderApplicationsRoot() throws {
    let validator = PathSafetyValidator(homeDirectory: URL(fileURLWithPath: "/Users/test"))

    #expect(throws: Never.self) {
        try validator.validate(
            path: URL(fileURLWithPath: "/Applications/Fixture.app"),
            allowedRoot: URL(fileURLWithPath: "/Applications"),
            metadata: .directory
        )
    }
}

@Test func applicationsRootRemainsProtectedFromDirectMutation() throws {
    let validator = PathSafetyValidator(homeDirectory: URL(fileURLWithPath: "/Users/test"))

    #expect(throws: PathSafetyError.protectedPath("/Applications")) {
        try validator.validate(
            path: URL(fileURLWithPath: "/Applications"),
            allowedRoot: URL(fileURLWithPath: "/Applications"),
            metadata: .directory
        )
    }
}

@Test func rejectsBroadHomeAndLibraryAllowedRoots() throws {
    let validator = PathSafetyValidator(homeDirectory: URL(fileURLWithPath: "/Users/test"))

    for root in ["/", "/Users/test", "/Users/test/Library"] {
        #expect(throws: PathSafetyError.self) {
            try validator.validate(
                path: URL(fileURLWithPath: root).appending(path: "payload"),
                allowedRoot: URL(fileURLWithPath: root),
                metadata: .regularFile
            )
        }
    }
}

@Test func rejectsEscapesAndSymlinks() throws {
    let validator = PathSafetyValidator(homeDirectory: URL(fileURLWithPath: "/Users/test"))

    #expect(throws: PathSafetyError.self) {
        try validator.validate(
            path: URL(fileURLWithPath: "/Users/test/Documents"),
            allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Caches"),
            metadata: .directory
        )
    }
    #expect(throws: PathSafetyError.self) {
        try validator.validate(
            path: URL(fileURLWithPath: "/Users/test/Library/Caches/link"),
            allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Caches"),
            metadata: .symbolicLink
        )
    }
}

@Test func rejectsPathThatOnlySharesAllowedRootPrefix() throws {
    let validator = PathSafetyValidator(homeDirectory: URL(fileURLWithPath: "/Users/test"))

    #expect(throws: PathSafetyError.self) {
        try validator.validate(
            path: URL(fileURLWithPath: "/Users/test/Library/CachesBackup/item"),
            allowedRoot: URL(fileURLWithPath: "/Users/test/Library/Caches"),
            metadata: .regularFile
        )
    }
}

@Test func rejectsIntermediateSymlinkEscape() throws {
    let fixtureRoot = try makeCanonicalTemporaryDirectory()
    let allowedRoot = fixtureRoot.appending(path: "allowed")
    let outsideRoot = fixtureRoot.appending(path: "outside")
    let candidate = allowedRoot.appending(path: "escape/payload")
    defer { try? FileManager.default.removeItem(at: fixtureRoot) }

    try FileManager.default.createDirectory(at: allowedRoot, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: outsideRoot, withIntermediateDirectories: true)
    try Data([1]).write(to: outsideRoot.appending(path: "payload"))
    try FileManager.default.createSymbolicLink(
        at: allowedRoot.appending(path: "escape"),
        withDestinationURL: outsideRoot
    )

    let validator = PathSafetyValidator(homeDirectory: fixtureRoot.appending(path: "home"))

    #expect(throws: PathSafetyError.self) {
        try validator.validate(path: candidate, allowedRoot: allowedRoot, metadata: .regularFile)
    }
    #expect(FileManager.default.fileExists(atPath: outsideRoot.appending(path: "payload").path))
}

@Test func rejectsSymlinkedAllowedRoot() throws {
    let fixtureRoot = try makeCanonicalTemporaryDirectory()
    let realRoot = fixtureRoot.appending(path: "real")
    let allowedRoot = fixtureRoot.appending(path: "allowed")
    defer { try? FileManager.default.removeItem(at: fixtureRoot) }

    try FileManager.default.createDirectory(at: realRoot, withIntermediateDirectories: true)
    try Data([1]).write(to: realRoot.appending(path: "payload"))
    try FileManager.default.createSymbolicLink(at: allowedRoot, withDestinationURL: realRoot)

    let validator = PathSafetyValidator(homeDirectory: fixtureRoot.appending(path: "home"))

    #expect(throws: PathSafetyError.self) {
        try validator.validate(
            path: allowedRoot.appending(path: "payload"),
            allowedRoot: allowedRoot,
            metadata: .regularFile
        )
    }
}

@Test func deduplicatesNestedOperations() {
    let urls = [
        URL(fileURLWithPath: "/tmp/root/a"),
        URL(fileURLWithPath: "/tmp/root/a/child"),
        URL(fileURLWithPath: "/tmp/root/b"),
        URL(fileURLWithPath: "/tmp/root/a")
    ]

    #expect(PathDeduplicator.leafOperations(from: urls).map(\.path) == [
        "/tmp/root/a",
        "/tmp/root/b"
    ])
}

@Test func deduplicationUsesPathComponentBoundaries() {
    let urls = [
        URL(fileURLWithPath: "/tmp/root/a"),
        URL(fileURLWithPath: "/tmp/root/a/child"),
        URL(fileURLWithPath: "/tmp/root/a2")
    ]

    #expect(PathDeduplicator.leafOperations(from: urls).map(\.path) == [
        "/tmp/root/a",
        "/tmp/root/a2"
    ])
}

private func makeCanonicalTemporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .resolvingSymlinksInPath()
        .appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
