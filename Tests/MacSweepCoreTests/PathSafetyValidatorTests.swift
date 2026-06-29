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
