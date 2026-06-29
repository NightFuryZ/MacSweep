import Foundation
import MacSweepCore

public actor LocalFileSystem: FileSystemGateway, ExecutionFileSystem {
    private let manager = FileManager.default
    private let pathSafetyValidator: PathSafetyValidator
    private struct SizeCacheKey: Hashable {
        let path: String
        let resourceIdentifier: String?
        let modificationDate: Date?
    }

    private var sizeCache: [SizeCacheKey: (logical: Int64, allocated: Int64)] = [:]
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

    public func recursiveSize(of url: URL) throws -> (logical: Int64, allocated: Int64) {
        let rootMetadata = try metadata(at: url)
        guard rootMetadata.type != .symbolicLink else {
            return (0, 0)
        }
        guard rootMetadata.type == .directory else {
            return (rootMetadata.logicalBytes, rootMetadata.allocatedBytes)
        }

        let cacheKey = SizeCacheKey(
            path: rootMetadata.canonicalURL.path,
            resourceIdentifier: rootMetadata.resourceIdentifier,
            modificationDate: rootMetadata.modificationDate
        )
        if let cached = sizeCache[cacheKey] {
            return cached
        }

        var enumerationError: Error?
        guard let enumerator = manager.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [],
            errorHandler: { _, error in
                enumerationError = error
                return false
            }
        ) else {
            throw CocoaError(
                .fileReadUnknown,
                userInfo: [NSFilePathErrorKey: url.path]
            )
        }

        var logicalBytes: Int64 = 0
        var allocatedBytes: Int64 = 0

        for case let child as URL in enumerator {
            if Task.isCancelled {
                break
            }

            let values = try child.resourceValues(forKeys: keys)
            if values.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }

            logicalBytes += Int64(values.fileSize ?? 0)
            allocatedBytes += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }

        if let enumerationError {
            throw enumerationError
        }

        let size = (logical: logicalBytes, allocated: allocatedBytes)
        sizeCache[cacheKey] = size
        return size
    }

    public func removeItem(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) throws {
        _ = try validatedMetadata(
            at: url,
            expectedFingerprint: expectedFingerprint,
            allowedRoot: allowedRoot
        )
        try manager.removeItem(at: url)
    }

    public func trashItem(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) throws -> URL? {
        _ = try validatedMetadata(
            at: url,
            expectedFingerprint: expectedFingerprint,
            allowedRoot: allowedRoot
        )
        var resultingURL: NSURL?
        try manager.trashItem(at: url, resultingItemURL: &resultingURL)
        return resultingURL as URL?
    }

    public func validateCurrentFingerprint(
        _ fingerprint: FileFingerprint,
        at url: URL,
        allowedRoot: URL
    ) throws -> Int64 {
        let currentMetadata = try validatedMetadata(
            at: url,
            expectedFingerprint: fingerprint,
            allowedRoot: allowedRoot
        )

        if currentMetadata.type == .directory {
            return try recursiveSize(of: url).allocated
        }

        return currentMetadata.allocatedBytes
    }

    private func validatedMetadata(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) throws -> FileMetadata {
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

        guard currentMetadata.fingerprint == expectedFingerprint else {
            throw FileSystemMutationError.staleFingerprint(
                expected: expectedFingerprint,
                actual: currentMetadata.fingerprint
            )
        }

        return currentMetadata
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
