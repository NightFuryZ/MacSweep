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

public enum FileSystemMutationError: Error, Equatable, Sendable {
    case unsafePath(PathSafetyError)
    case staleFingerprint(expected: FileFingerprint, actual: FileFingerprint)
}

public protocol FileSystemGateway: Sendable {
    func metadata(at url: URL) async throws -> FileMetadata
    func children(of url: URL) async throws -> [URL]
    func recursiveSize(of url: URL) async throws -> (logical: Int64, allocated: Int64)
    func removeItem(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) async throws
    func trashItem(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) async throws -> URL?
}
