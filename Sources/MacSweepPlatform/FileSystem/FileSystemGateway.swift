import Foundation
import MacSweepCore

public enum FileEntryType: String, Codable, Sendable {
    case regularFile, directory, symbolicLink, other
}

public struct FileMetadata: Equatable, Sendable {
    public let canonicalURL: URL
    public let type: FileEntryType
    public let logicalBytes: Int64
    public let allocatedBytes: Int64
    public let modificationDate: Date?
    public let resourceIdentifier: String?

    public var fingerprint: FileFingerprint {
        FileFingerprint(
            canonicalPath: canonicalURL.path,
            resourceIdentifier: resourceIdentifier,
            modificationDate: modificationDate,
            fileType: type.rawValue
        )
    }
}

public struct FileTreeSnapshot: Equatable, Sendable {
    public let fingerprint: FileFingerprint
    public let logicalBytes: Int64
    public let allocatedBytes: Int64

    public init(
        fingerprint: FileFingerprint,
        logicalBytes: Int64,
        allocatedBytes: Int64
    ) {
        self.fingerprint = fingerprint
        self.logicalBytes = logicalBytes
        self.allocatedBytes = allocatedBytes
    }
}

public enum FileSystemMutationError: Error, Equatable, Sendable {
    case unsafePath(PathSafetyError)
}

public protocol FileSystemGateway: ScanFileSystem {
    func metadata(at url: URL) async throws -> FileMetadata
    func recursiveSize(of url: URL) async throws -> (logical: Int64, allocated: Int64)
    func recursiveSnapshot(of url: URL) async throws -> FileTreeSnapshot
}

public extension FileSystemGateway {
    func recursiveSnapshot(of url: URL) async throws -> FileTreeSnapshot {
        let metadata = try await metadata(at: url)
        let size = try await recursiveSize(of: url)
        return FileTreeSnapshot(
            fingerprint: metadata.fingerprint,
            logicalBytes: size.logical,
            allocatedBytes: size.allocated
        )
    }
}
