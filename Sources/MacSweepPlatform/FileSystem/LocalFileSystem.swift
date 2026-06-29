import Foundation

public actor LocalFileSystem: FileSystemGateway {
    private let manager = FileManager.default
    private let keys: Set<URLResourceKey> = [
        .isRegularFileKey,
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .fileSizeKey,
        .totalFileAllocatedSizeKey,
        .contentModificationDateKey,
        .fileResourceIdentifierKey
    ]

    public init() {}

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
        )
    }

    public func recursiveSize(of url: URL) throws -> (logical: Int64, allocated: Int64) {
        guard try metadata(at: url).type != .symbolicLink else {
            return (0, 0)
        }

        var enumerationError: Error?
        guard let enumerator = manager.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsPackageDescendants],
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

        return (logicalBytes, allocatedBytes)
    }

    public func removeItem(at url: URL) throws {
        try manager.removeItem(at: url)
    }

    public func trashItem(at url: URL) throws -> URL? {
        var resultingURL: NSURL?
        try manager.trashItem(at: url, resultingItemURL: &resultingURL)
        return resultingURL as URL?
    }
}
