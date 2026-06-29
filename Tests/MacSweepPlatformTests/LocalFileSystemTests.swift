import Foundation
import Testing
@testable import MacSweepPlatform

@Test func recursiveSizeDoesNotFollowSymlink() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let outside = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let outsideFile = outside.appending(path: "payload")

    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
    try Data(repeating: 1, count: 32).write(to: outsideFile)
    try FileManager.default.createSymbolicLink(
        at: root.appending(path: "link"),
        withDestinationURL: outside
    )
    defer {
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.removeItem(at: outside)
    }

    let size = try await LocalFileSystem().recursiveSize(of: root)

    #expect(size.logical == 0)
}

@Test func recursiveSizeDoesNotTraverseSymlinkRoot() async throws {
    let outside = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
    try Data(repeating: 1, count: 32).write(to: outside.appending(path: "payload"))
    try FileManager.default.createSymbolicLink(at: root, withDestinationURL: outside)
    defer {
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.removeItem(at: outside)
    }

    let size = try await LocalFileSystem().recursiveSize(of: root)

    #expect(size.logical == 0)
}

@Test func recursiveSizeRejectsMissingRoot() async {
    let missingRoot = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    do {
        _ = try await LocalFileSystem().recursiveSize(of: missingRoot)
        Issue.record("Expected recursive sizing to reject a missing root")
    } catch {
        // Expected filesystem failures to propagate instead of appearing empty.
    }
}

@Test func metadataAndChildrenDescribeTemporaryFixture() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let file = root.appending(path: "payload")
    let modificationDate = Date(timeIntervalSince1970: 1_700_000_000)

    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try Data(repeating: 1, count: 16).write(to: file)
    try FileManager.default.setAttributes(
        [.modificationDate: modificationDate],
        ofItemAtPath: file.path
    )
    defer { try? FileManager.default.removeItem(at: root) }

    let fileSystem = LocalFileSystem()
    let metadata = try await fileSystem.metadata(at: file)
    let children = try await fileSystem.children(of: root)

    #expect(metadata.canonicalURL == file.standardizedFileURL)
    #expect(metadata.type == .regularFile)
    #expect(metadata.logicalBytes == 16)
    #expect(metadata.modificationDate == modificationDate)
    #expect(metadata.fingerprint.canonicalPath == file.standardizedFileURL.path)
    #expect(metadata.fingerprint.fileType == FileEntryType.regularFile.rawValue)
    #expect(children.map(\.lastPathComponent) == ["payload"])
}

@Test func removeItemDeletesTemporaryFixture() async throws {
    let fixture = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try Data(repeating: 1, count: 1).write(to: fixture)
    defer { try? FileManager.default.removeItem(at: fixture) }

    try await LocalFileSystem().removeItem(at: fixture)

    #expect(FileManager.default.fileExists(atPath: fixture.path) == false)
}
