import Foundation
@testable import MacSweepCore

struct FixtureScanner: ResourceScanner {
    let id: String
    let result: ScannerResult

    static func success(_ id: String) -> FixtureScanner {
        let url = URL(fileURLWithPath: "/fixture/\(id)")
        let candidate = CleanupCandidate(
            id: UUID(),
            displayName: id,
            category: .cachesAndLogs,
            resourceKind: id,
            urls: [url],
            allowedRoots: [URL(fileURLWithPath: "/fixture")],
            logicalBytes: 10,
            allocatedBytes: 10,
            evidence: [],
            bundleIdentifier: nil,
            risk: .safe,
            proposedAction: .permanentDelete,
            isSelectedByDefault: true,
            fingerprints: [FileFingerprint.fixture(url.path)],
            permissionStatus: .available
        )
        return FixtureScanner(
            id: id,
            result: ScannerResult(
                scannerID: id,
                candidates: [candidate],
                failure: nil
            )
        )
    }

    static func failure(_ id: String) -> FixtureScanner {
        FixtureScanner(
            id: id,
            result: ScannerResult(
                scannerID: id,
                candidates: [],
                failure: ScannerFailure(scannerID: id, message: "denied")
            )
        )
    }

    func scan(context: ScanContext) async -> ScannerResult {
        result
    }
}

extension ScanContext {
    static var fixture: ScanContext {
        ScanContext(fileSystem: ScannerFileSystem.fixture([:]), now: Date())
    }
}
