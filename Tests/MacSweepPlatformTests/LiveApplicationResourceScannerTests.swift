import Foundation
import Testing
@testable import MacSweepCore
@testable import MacSweepPlatform

@Test func liveScannerPreservesCandidatesWhenOneRootFails() async throws {
    let workspace = FakeWorkspace(
        applications: [
            InstalledApplication(
                url: URL(fileURLWithPath: "/Applications/Kiro.app"),
                displayName: "Kiro",
                bundleIdentifier: "dev.kiro.desktop",
                version: "1.0",
                isRunning: false,
                isRemovable: true,
                allowedRoot: URL(fileURLWithPath: "/Applications"),
                fingerprint: FileFingerprint(
                    canonicalPath: "/Applications/Kiro.app",
                    resourceIdentifier: nil,
                    modificationDate: nil,
                    fileType: "directory"
                ),
                bytes: 300
            )
        ]
    )
    let cachesRoot = URL(fileURLWithPath: "/Users/test/Library/Caches")
    let logsRoot = URL(fileURLWithPath: "/Users/test/Library/Logs")
    let fileSystem = FakeFileSystem(
        childrenByRoot: [
            cachesRoot.path: [cachesRoot.appending(path: "Kiro")]
        ],
        metadataByURL: [
            cachesRoot.appending(path: "Kiro").path: FileMetadata(
                canonicalURL: cachesRoot.appending(path: "Kiro"),
                type: .directory,
                logicalBytes: 512,
                allocatedBytes: 512,
                modificationDate: .distantPast,
                resourceIdentifier: "cache"
            )
        ],
        recursiveSizesByURL: [
            cachesRoot.appending(path: "Kiro").path: (logical: 512, allocated: 512)
        ],
        failingRoots: [logsRoot.path]
    )

    let scanner = LiveApplicationResourceScanner(
        workspace: workspace,
        fileSystem: fileSystem,
        applicationRoots: [URL(fileURLWithPath: "/Applications")],
        supportRoots: [cachesRoot, logsRoot]
    )

    let result = await scanner.scan(
        context: ScanContext(fileSystem: DummyScanFileSystem(), now: Date())
    )

    #expect(result.candidates.count == 1)
    #expect(result.candidates[0].displayName == "Kiro")
    #expect(result.candidates[0].risk == .review)
    #expect(result.failure != nil)
    #expect(result.failure?.message.contains(logsRoot.path) == true)
}

@Test func liveScannerTreatsPlainFolderNamesAsSimilarityNotBundleIdentifiers() async throws {
    let workspace = FakeWorkspace(applications: [])
    let cachesRoot = URL(fileURLWithPath: "/Users/test/Library/Application Support")
    let fileSystem = FakeFileSystem(
        childrenByRoot: [
            cachesRoot.path: [cachesRoot.appending(path: "Kiro")]
        ],
        metadataByURL: [
            cachesRoot.appending(path: "Kiro").path: FileMetadata(
                canonicalURL: cachesRoot.appending(path: "Kiro"),
                type: .directory,
                logicalBytes: 512,
                allocatedBytes: 512,
                modificationDate: .distantPast,
                resourceIdentifier: "kiro"
            )
        ],
        recursiveSizesByURL: [
            cachesRoot.appending(path: "Kiro").path: (logical: 512, allocated: 512)
        ],
        failingRoots: []
    )

    let scanner = LiveApplicationResourceScanner(
        workspace: workspace,
        fileSystem: fileSystem,
        applicationRoots: [URL(fileURLWithPath: "/Applications")],
        supportRoots: [cachesRoot]
    )

    let result = await scanner.scan(
        context: ScanContext(fileSystem: DummyScanFileSystem(), now: Date())
    )

    #expect(result.candidates.count == 1)
    #expect(result.candidates[0].risk == .risky)
    #expect(result.candidates[0].proposedAction == .reportOnly)
    #expect(result.candidates[0].evidence.first?.kind == .nameSimilarity)
}

@Test func liveScannerUsesAllocatedBytesForOwnedResources() async throws {
    let applicationRoot = URL(fileURLWithPath: "/Applications")
    let supportRoot = URL(fileURLWithPath: "/Users/test/Library/Caches")
    let resourceURL = supportRoot.appending(path: "Kiro")
    let workspace = FakeWorkspace(
        applications: [
            InstalledApplication(
                url: applicationRoot.appending(path: "Kiro.app"),
                displayName: "Kiro",
                bundleIdentifier: "dev.kiro.desktop",
                version: "1.0",
                isRunning: false,
                isRemovable: true,
                allowedRoot: applicationRoot,
                fingerprint: FileFingerprint(
                    canonicalPath: applicationRoot.appending(path: "Kiro.app").path,
                    resourceIdentifier: nil,
                    modificationDate: nil,
                    fileType: "directory"
                ),
                bytes: 300
            )
        ]
    )
    let fileSystem = FakeFileSystem(
        childrenByRoot: [
            supportRoot.path: [resourceURL]
        ],
        metadataByURL: [
            resourceURL.path: FileMetadata(
                canonicalURL: resourceURL,
                type: .directory,
                logicalBytes: 10_000,
                allocatedBytes: 1_000,
                modificationDate: .distantPast,
                resourceIdentifier: "cache"
            )
        ],
        recursiveSizesByURL: [
            resourceURL.path: (logical: 10_000, allocated: 1_000)
        ],
        failingRoots: []
    )

    let scanner = LiveApplicationResourceScanner(
        workspace: workspace,
        fileSystem: fileSystem,
        applicationRoots: [applicationRoot],
        supportRoots: [supportRoot]
    )

    let result = await scanner.scan(
        context: ScanContext(fileSystem: DummyScanFileSystem(), now: Date())
    )

    #expect(result.candidates.count == 1)
    #expect(result.candidates[0].allocatedBytes == 1_300)
}

@Test func liveScannerUsesAllocatedBytesForOrphans() async throws {
    let supportRoot = URL(fileURLWithPath: "/Users/test/Library/Containers")
    let orphanURL = supportRoot.appending(path: "com.example.leftover")
    let workspace = FakeWorkspace(applications: [])
    let fileSystem = FakeFileSystem(
        childrenByRoot: [
            supportRoot.path: [orphanURL]
        ],
        metadataByURL: [
            orphanURL.path: FileMetadata(
                canonicalURL: orphanURL,
                type: .directory,
                logicalBytes: 20_000,
                allocatedBytes: 2_000,
                modificationDate: .distantPast,
                resourceIdentifier: "orphan"
            )
        ],
        recursiveSizesByURL: [
            orphanURL.path: (logical: 20_000, allocated: 2_000)
        ],
        failingRoots: []
    )

    let scanner = LiveApplicationResourceScanner(
        workspace: workspace,
        fileSystem: fileSystem,
        applicationRoots: [URL(fileURLWithPath: "/Applications")],
        supportRoots: [supportRoot]
    )

    let result = await scanner.scan(
        context: ScanContext(fileSystem: DummyScanFileSystem(), now: Date())
    )

    #expect(result.candidates.count == 1)
    #expect(result.candidates[0].allocatedBytes == 2_000)
}

@Test func liveScannerSkipsUnsafeOwnedResourceAndSurfacesInspectionFailure() async throws {
    let applicationRoot = URL(fileURLWithPath: "/Applications")
    let appURL = applicationRoot.appending(path: "Kiro.app")
    let supportRoot = URL(fileURLWithPath: "/Users/test/Library/Caches")
    let resourceURL = supportRoot.appending(path: "Kiro")
    let workspace = FakeWorkspace(applications: [
        InstalledApplication(
            url: appURL,
            displayName: "Kiro",
            bundleIdentifier: "dev.kiro.desktop",
            version: "1.0",
            isRunning: false,
            isRemovable: true,
            allowedRoot: applicationRoot,
            fingerprint: FileFingerprint(
                canonicalPath: appURL.path,
                resourceIdentifier: "app",
                modificationDate: .distantPast,
                fileType: "directory",
                descendantSignature: "app-tree"
            ),
            bytes: 300
        )
    ])
    let fileSystem = FakeFileSystem(
        childrenByRoot: [supportRoot.path: [resourceURL]],
        metadataByURL: [
            resourceURL.path: FileMetadata(
                canonicalURL: resourceURL,
                type: .directory,
                logicalBytes: 512,
                allocatedBytes: 512,
                modificationDate: .distantPast,
                resourceIdentifier: "cache"
            )
        ],
        recursiveSizesByURL: [:],
        failingRoots: [],
        failingInspections: [resourceURL.path]
    )
    let scanner = LiveApplicationResourceScanner(
        workspace: workspace,
        fileSystem: fileSystem,
        applicationRoots: [applicationRoot],
        supportRoots: [supportRoot]
    )

    let result = await scanner.scan(
        context: ScanContext(fileSystem: DummyScanFileSystem(), now: Date())
    )

    #expect(result.candidates.count == 1)
    #expect(result.candidates[0].urls == [appURL])
    #expect(result.failure?.message.contains(resourceURL.path) == true)
}

private struct DummyScanFileSystem: ScanFileSystem {
    func inspect(_ url: URL) async throws -> ScanEntry? {
        nil
    }

    func children(of url: URL) async throws -> [URL] {
        []
    }
}

private struct FakeWorkspace: WorkspaceGateway {
    let applications: [InstalledApplication]

    func installedApplications(in roots: [URL]) async -> [InstalledApplication] {
        applications
    }

    func isApplicationRunning(bundleIdentifier: String) async -> Bool {
        applications.contains { $0.bundleIdentifier == bundleIdentifier && $0.isRunning }
    }
}

private struct FakeFileSystem: FileSystemGateway {
    let childrenByRoot: [String: [URL]]
    let metadataByURL: [String: FileMetadata]
    let recursiveSizesByURL: [String: (logical: Int64, allocated: Int64)]
    let failingRoots: Set<String>
    let failingInspections: Set<String>

    init(
        childrenByRoot: [String: [URL]],
        metadataByURL: [String: FileMetadata],
        recursiveSizesByURL: [String: (logical: Int64, allocated: Int64)],
        failingRoots: Set<String>,
        failingInspections: Set<String> = []
    ) {
        self.childrenByRoot = childrenByRoot
        self.metadataByURL = metadataByURL
        self.recursiveSizesByURL = recursiveSizesByURL
        self.failingRoots = failingRoots
        self.failingInspections = failingInspections
    }

    func metadata(at url: URL) async throws -> FileMetadata {
        guard let metadata = metadataByURL[url.path] else {
            throw CocoaError(.fileNoSuchFile)
        }
        return metadata
    }

    func children(of url: URL) async throws -> [URL] {
        if failingRoots.contains(url.path) {
            throw CocoaError(.fileReadNoPermission)
        }
        return childrenByRoot[url.path] ?? []
    }

    func recursiveSize(of url: URL) async throws -> (logical: Int64, allocated: Int64) {
        recursiveSizesByURL[url.path] ?? (0, 0)
    }

    func inspect(_ url: URL) async throws -> ScanEntry? {
        if failingInspections.contains(url.path) {
            throw CocoaError(.fileReadNoPermission)
        }
        guard let metadata = metadataByURL[url.path] else { return nil }
        let size = metadata.type == .directory
            ? recursiveSizesByURL[url.path] ?? (0, 0)
            : (metadata.logicalBytes, metadata.allocatedBytes)
        return ScanEntry(
            fingerprint: FileFingerprint(
                canonicalPath: metadata.canonicalURL.path,
                resourceIdentifier: metadata.resourceIdentifier,
                modificationDate: metadata.modificationDate,
                fileType: metadata.type.rawValue,
                descendantSignature: metadata.type == .directory ? "fixture-tree" : nil
            ),
            logicalBytes: size.0,
            allocatedBytes: size.1,
            modificationDate: metadata.modificationDate
        )
    }

    func removeItem(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) async throws {
        throw CocoaError(.fileWriteNoPermission)
    }

    func trashItem(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) async throws -> URL? {
        throw CocoaError(.fileWriteNoPermission)
    }
}
