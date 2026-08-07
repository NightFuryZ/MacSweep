import CryptoKit
import Foundation
import MacSweepCore

public actor LocalFileSystem: FileSystemGateway, ExecutionFileSystem {
    private let manager = FileManager.default
    private let pathSafetyValidator: PathSafetyValidator
    private let keys: Set<URLResourceKey> = [
        .isRegularFileKey,
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .fileSizeKey,
        .totalFileAllocatedSizeKey,
        .contentModificationDateKey,
        .fileResourceIdentifierKey
    ]

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        pathSafetyValidator = PathSafetyValidator(homeDirectory: homeDirectory)
    }

    public func metadata(at url: URL) throws -> FileMetadata {
        let canonicalURL = url.standardizedFileURL
        let values = try canonicalURL.resourceValues(forKeys: keys)
        let type: FileEntryType

        if values.isSymbolicLink == true {
            type = .symbolicLink
        } else if values.isDirectory == true {
            type = .directory
        } else if values.isRegularFile == true {
            type = .regularFile
        } else {
            type = .other
        }

        return FileMetadata(
            canonicalURL: canonicalURL,
            type: type,
            logicalBytes: Int64(values.fileSize ?? 0),
            allocatedBytes: Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0),
            modificationDate: values.contentModificationDate,
            resourceIdentifier: values.fileResourceIdentifier.map(String.init(describing:))
        )
    }

    public func children(of url: URL) throws -> [URL] {
        try manager.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: []
        ).sorted { $0.standardizedFileURL.path < $1.standardizedFileURL.path }
    }

    public func recursiveSize(of url: URL) async throws -> (logical: Int64, allocated: Int64) {
        let snapshot = try await recursiveSnapshot(of: url)
        return (snapshot.logicalBytes, snapshot.allocatedBytes)
    }

    public func recursiveSnapshot(of url: URL) async throws -> FileTreeSnapshot {
        let rootMetadata = try metadata(at: url)
        guard rootMetadata.type != .symbolicLink else {
            return FileTreeSnapshot(
                fingerprint: rootMetadata.fingerprint,
                logicalBytes: 0,
                allocatedBytes: 0
            )
        }
        guard rootMetadata.type == .directory else {
            return FileTreeSnapshot(
                fingerprint: rootMetadata.fingerprint,
                logicalBytes: rootMetadata.logicalBytes,
                allocatedBytes: rootMetadata.allocatedBytes
            )
        }

        var logicalBytes: Int64 = 0
        var allocatedBytes: Int64 = 0
        var hasher = SHA256()
        var pendingDirectories = [rootMetadata.canonicalURL]
        var directoryIndex = 0

        while directoryIndex < pendingDirectories.count {
            try Task.checkCancellation()
            let directory = pendingDirectories[directoryIndex]
            directoryIndex += 1

            for child in try children(of: directory) {
                try Task.checkCancellation()
                let childMetadata = try metadata(at: child)
                updateManifest(
                    hasher: &hasher,
                    root: rootMetadata.canonicalURL,
                    metadata: childMetadata
                )

                guard childMetadata.type != .symbolicLink else { continue }
                logicalBytes += childMetadata.logicalBytes
                allocatedBytes += childMetadata.allocatedBytes
                if childMetadata.type == .directory {
                    pendingDirectories.append(childMetadata.canonicalURL)
                }
            }
        }

        let signature = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        let fingerprint = FileFingerprint(
            canonicalPath: rootMetadata.fingerprint.canonicalPath,
            resourceIdentifier: rootMetadata.fingerprint.resourceIdentifier,
            modificationDate: rootMetadata.fingerprint.modificationDate,
            fileType: rootMetadata.fingerprint.fileType,
            descendantSignature: signature
        )
        return FileTreeSnapshot(
            fingerprint: fingerprint,
            logicalBytes: logicalBytes,
            allocatedBytes: allocatedBytes
        )
    }

    public func removeItem(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) async throws {
        _ = try await mutateItem(
            at: url,
            action: .permanentDelete,
            expectedFingerprint: expectedFingerprint,
            allowedRoot: allowedRoot
        )
    }

    public func trashItem(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) async throws -> URL? {
        let result = try await mutateItem(
            at: url,
            action: .moveToTrash,
            expectedFingerprint: expectedFingerprint,
            allowedRoot: allowedRoot
        )
        return result.resultingTrashURL
    }

    public func mutateItem(
        at url: URL,
        action: CleanupAction,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) async throws -> FileMutationResult {
        let currentEntry = try await validatedEntry(
            at: url,
            expectedFingerprint: expectedFingerprint,
            allowedRoot: allowedRoot
        )

        var resultingTrashURL: URL?
        switch action {
        case .permanentDelete:
            try manager.removeItem(at: url)
        case .moveToTrash:
            var resultingURL: NSURL?
            try manager.trashItem(at: url, resultingItemURL: &resultingURL)
            resultingTrashURL = resultingURL as URL?
        case .reportOnly:
            break
        }

        return FileMutationResult(
            validatedAllocatedBytes: currentEntry.allocatedBytes,
            resultingTrashURL: resultingTrashURL
        )
    }

    public func validateCurrentFingerprint(
        _ fingerprint: FileFingerprint,
        at url: URL,
        allowedRoot: URL
    ) async throws -> Int64 {
        let currentEntry = try await validatedEntry(
            at: url,
            expectedFingerprint: fingerprint,
            allowedRoot: allowedRoot
        )
        return currentEntry.allocatedBytes
    }

    private func validatedEntry(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) async throws -> (metadata: FileMetadata, allocatedBytes: Int64) {
        let currentMetadata = try metadata(at: url)

        do {
            try pathSafetyValidator.validate(
                path: url,
                allowedRoot: allowedRoot,
                metadata: currentMetadata.type.validatedEntryType
            )
        } catch let error as PathSafetyError {
            throw FileSystemMutationError.unsafePath(error)
        }

        let currentSnapshot = if currentMetadata.type == .directory {
            try await recursiveSnapshot(of: url)
        } else {
            FileTreeSnapshot(
                fingerprint: currentMetadata.fingerprint,
                logicalBytes: currentMetadata.logicalBytes,
                allocatedBytes: currentMetadata.allocatedBytes
            )
        }

        guard currentSnapshot.fingerprint == expectedFingerprint else {
            throw StaleResourceError(path: url.path)
        }

        return (currentMetadata, currentSnapshot.allocatedBytes)
    }

    private func updateManifest(
        hasher: inout SHA256,
        root: URL,
        metadata: FileMetadata
    ) {
        let relativePath = String(
            metadata.canonicalURL.path.dropFirst(root.path.count)
        )
        let fields = [
            relativePath,
            metadata.type.rawValue,
            metadata.resourceIdentifier ?? "",
            metadata.modificationDate.map { String($0.timeIntervalSinceReferenceDate.bitPattern) } ?? "",
            String(metadata.logicalBytes),
            String(metadata.allocatedBytes)
        ]
        for field in fields {
            let data = Data(field.utf8)
            var length = UInt64(data.count).bigEndian
            withUnsafeBytes(of: &length) { bytes in
                hasher.update(data: Data(bytes))
            }
            hasher.update(data: data)
        }
    }
}

private extension FileEntryType {
    var validatedEntryType: ValidatedEntryType {
        switch self {
        case .regularFile: .regularFile
        case .directory: .directory
        case .symbolicLink: .symbolicLink
        case .other: .other
        }
    }
}
