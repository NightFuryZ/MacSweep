import Foundation
import MacSweepCore

extension LocalFileSystem: ScanFileSystem {
    public func inspect(_ url: URL) async throws -> ScanEntry? {
        guard let entry = try await inspectShallow(url) else {
            return nil
        }

        guard entry.fingerprint.fileType == "directory" else {
            return entry
        }

        let snapshot = try await recursiveSnapshot(of: url)
        return ScanEntry(
            fingerprint: snapshot.fingerprint,
            logicalBytes: snapshot.logicalBytes,
            allocatedBytes: snapshot.allocatedBytes,
            modificationDate: entry.modificationDate
        )
    }

    public func inspectShallow(_ url: URL) async throws -> ScanEntry? {
        do {
            let metadata = try metadata(at: url)
            return ScanEntry(
                fingerprint: metadata.fingerprint,
                logicalBytes: metadata.logicalBytes,
                allocatedBytes: metadata.allocatedBytes,
                modificationDate: metadata.modificationDate
            )
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return nil
        }
    }
}
