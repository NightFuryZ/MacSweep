import Foundation
import MacSweepCore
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

@Test func recursiveSizeIncludesRegularFileRoot() async throws {
    let fixture = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try Data(repeating: 1, count: 32).write(to: fixture)
    defer { try? FileManager.default.removeItem(at: fixture) }

    let fileSystem = LocalFileSystem()
    let metadata = try await fileSystem.metadata(at: fixture)
    let size = try await fileSystem.recursiveSize(of: fixture)

    #expect(size.logical == metadata.logicalBytes)
    #expect(size.allocated == metadata.allocatedBytes)
}

@Test func recursiveSizeTraversesPackageDirectory() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let package = root.appending(path: "Fixture.app")
    let contents = package.appending(path: "Contents")
    defer { try? FileManager.default.removeItem(at: root) }

    try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
    try Data(repeating: 1, count: 4_096).write(to: contents.appending(path: "payload"))

    let size = try await LocalFileSystem().recursiveSize(of: root)

    #expect(size.logical >= 4_096)
}

@Test func validateCurrentFingerprintReturnsRecursiveDirectorySize() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let folder = root.appending(path: "Fixture")
    let payload = folder.appending(path: "payload")
    defer { try? FileManager.default.removeItem(at: root) }

    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(repeating: 1, count: 2_048).write(to: payload)

    let fileSystem = LocalFileSystem()
    let fingerprint = try #require(await fileSystem.inspect(folder)).fingerprint
    let size = try await fileSystem.validateCurrentFingerprint(
        fingerprint,
        at: folder,
        allowedRoot: root
    )

    #expect(size >= 2_048)
}

@Test func inspectIncludesRecursiveDirectorySignature() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let folder = root.appending(path: "Fixture")
    defer { try? FileManager.default.removeItem(at: root) }

    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data([1, 2, 3]).write(to: folder.appending(path: "payload"))

    let entry = try #require(await LocalFileSystem().inspect(folder))

    #expect(entry.fingerprint.descendantSignature?.isEmpty == false)
}

@Test func guardedRemoveRejectsDescendantOnlyChange() async throws {
    let allowedRoot = try makeCanonicalTemporaryDirectory()
    let folder = allowedRoot.appending(path: "Fixture")
    let payload = folder.appending(path: "payload")
    defer { try? FileManager.default.removeItem(at: allowedRoot) }

    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data([1]).write(to: payload)

    let fileSystem = LocalFileSystem()
    let rootFingerprintBefore = try await fileSystem.metadata(at: folder).fingerprint
    let expected = try #require(await fileSystem.inspect(folder)).fingerprint

    try Data([2]).write(to: payload)
    try FileManager.default.setAttributes(
        [.modificationDate: Date(timeIntervalSince1970: 1_800_000_000)],
        ofItemAtPath: payload.path
    )

    let rootFingerprintAfter = try await fileSystem.metadata(at: folder).fingerprint
    let actual = try #require(await fileSystem.inspect(folder)).fingerprint
    #expect(rootFingerprintAfter == rootFingerprintBefore)
    #expect(actual != expected)

    await #expect(throws: StaleResourceError(path: folder.path)) {
        try await fileSystem.removeItem(
            at: folder,
            expectedFingerprint: expected,
            allowedRoot: allowedRoot
        )
    }
    #expect(FileManager.default.fileExists(atPath: payload.path))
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

@Test func childrenAreSortedByStandardizedPath() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }

    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try Data([1]).write(to: root.appending(path: "z-last"))
    try Data([1]).write(to: root.appending(path: "a-first"))

    let children = try await LocalFileSystem().children(of: root)

    #expect(children.map(\.lastPathComponent) == ["a-first", "z-last"])
}

@Test func guardedRemoveItemDeletesUnchangedInRootFixture() async throws {
    let allowedRoot = try makeCanonicalTemporaryDirectory()
    let fixture = allowedRoot.appending(path: "payload")
    defer { try? FileManager.default.removeItem(at: allowedRoot) }

    try Data(repeating: 1, count: 1).write(to: fixture)
    let fileSystem = LocalFileSystem()
    let fingerprint = try await fileSystem.metadata(at: fixture).fingerprint

    try await fileSystem.removeItem(
        at: fixture,
        expectedFingerprint: fingerprint,
        allowedRoot: allowedRoot
    )

    #expect(FileManager.default.fileExists(atPath: fixture.path) == false)
}

@Test func guardedRemoveItemDeletesUnchangedDirectory() async throws {
    let allowedRoot = try makeCanonicalTemporaryDirectory()
    let folder = allowedRoot.appending(path: "Fixture")
    defer { try? FileManager.default.removeItem(at: allowedRoot) }

    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data([1]).write(to: folder.appending(path: "payload"))
    let fileSystem = LocalFileSystem()
    let fingerprint = try #require(await fileSystem.inspect(folder)).fingerprint

    try await fileSystem.removeItem(
        at: folder,
        expectedFingerprint: fingerprint,
        allowedRoot: allowedRoot
    )

    #expect(FileManager.default.fileExists(atPath: folder.path) == false)
}

@Test func guardedRemoveRejectsStaleFingerprintWithoutDeleting() async throws {
    let allowedRoot = try makeCanonicalTemporaryDirectory()
    let fixture = allowedRoot.appending(path: "payload")
    defer { try? FileManager.default.removeItem(at: allowedRoot) }

    try Data(repeating: 1, count: 1).write(to: fixture)
    try FileManager.default.setAttributes(
        [.modificationDate: Date(timeIntervalSince1970: 1_700_000_000)],
        ofItemAtPath: fixture.path
    )
    let fileSystem = LocalFileSystem()
    let fingerprint = try await fileSystem.metadata(at: fixture).fingerprint
    try FileManager.default.setAttributes(
        [.modificationDate: Date(timeIntervalSince1970: 1_700_000_100)],
        ofItemAtPath: fixture.path
    )
    await #expect(throws: StaleResourceError(path: fixture.path)) {
        try await fileSystem.removeItem(
            at: fixture,
            expectedFingerprint: fingerprint,
            allowedRoot: allowedRoot
        )
    }
    #expect(FileManager.default.fileExists(atPath: fixture.path))
}

@Test func guardedRemoveRejectsSymlinkEscapeWithoutDeletingTarget() async throws {
    let fixtureRoot = try makeCanonicalTemporaryDirectory()
    let allowedRoot = fixtureRoot.appending(path: "allowed")
    let outsideRoot = fixtureRoot.appending(path: "outside")
    let escapedURL = allowedRoot.appending(path: "escape/payload")
    let target = outsideRoot.appending(path: "payload")
    defer { try? FileManager.default.removeItem(at: fixtureRoot) }

    try FileManager.default.createDirectory(at: allowedRoot, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: outsideRoot, withIntermediateDirectories: true)
    try Data([1]).write(to: target)
    try FileManager.default.createSymbolicLink(
        at: allowedRoot.appending(path: "escape"),
        withDestinationURL: outsideRoot
    )
    let fileSystem = LocalFileSystem()
    let fingerprint = try await fileSystem.metadata(at: escapedURL).fingerprint

    await #expect(throws: FileSystemMutationError.unsafePath(
        .outsideAllowedRoot(escapedURL.standardizedFileURL.path)
    )) {
        try await fileSystem.removeItem(
            at: escapedURL,
            expectedFingerprint: fingerprint,
            allowedRoot: allowedRoot
        )
    }
    #expect(FileManager.default.fileExists(atPath: target.path))
}

@Test func guardedTrashRejectsSymlinkEscapeWithoutMovingTarget() async throws {
    let fixtureRoot = try makeCanonicalTemporaryDirectory()
    let allowedRoot = fixtureRoot.appending(path: "allowed")
    let outsideRoot = fixtureRoot.appending(path: "outside")
    let escapedURL = allowedRoot.appending(path: "escape/payload")
    let target = outsideRoot.appending(path: "payload")
    defer { try? FileManager.default.removeItem(at: fixtureRoot) }

    try FileManager.default.createDirectory(at: allowedRoot, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: outsideRoot, withIntermediateDirectories: true)
    try Data([1]).write(to: target)
    try FileManager.default.createSymbolicLink(
        at: allowedRoot.appending(path: "escape"),
        withDestinationURL: outsideRoot
    )
    let fileSystem = LocalFileSystem()
    let fingerprint = try await fileSystem.metadata(at: escapedURL).fingerprint

    await #expect(throws: FileSystemMutationError.unsafePath(
        .outsideAllowedRoot(escapedURL.standardizedFileURL.path)
    )) {
        _ = try await fileSystem.trashItem(
            at: escapedURL,
            expectedFingerprint: fingerprint,
            allowedRoot: allowedRoot
        )
    }
    #expect(FileManager.default.fileExists(atPath: target.path))
}

private func makeCanonicalTemporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .resolvingSymlinksInPath()
        .appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
