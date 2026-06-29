import Foundation
import MacSweepCore

extension LocalFileSystem: ScanFileSystem {
    public func inspect(_ url: URL) async throws -> ScanEntry? {
        do {
            let metadata = try metadata(at: url)
            let size = metadata.type == .directory
                ? try recursiveSize(of: url)
                : (metadata.logicalBytes, metadata.allocatedBytes)

            return ScanEntry(
                fingerprint: metadata.fingerprint,
                logicalBytes: size.0,
                allocatedBytes: size.1,
                modificationDate: metadata.modificationDate
            )
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return nil
        }
    }
}
