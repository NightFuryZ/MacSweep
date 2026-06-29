import Foundation

public struct ScannerFailure: Codable, Hashable, Sendable {
    public let scannerID: String
    public let message: String

    public init(scannerID: String, message: String) {
        self.scannerID = scannerID
        self.message = message
    }
}

public struct ScanSnapshot: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let startedAt: Date
    public let completedAt: Date
    public let candidates: [CleanupCandidate]
    public let completedScannerIDs: Set<String>
    public let failures: [ScannerFailure]
    public var isPartial: Bool { failures.isEmpty == false }

    public init(
        id: UUID,
        startedAt: Date,
        completedAt: Date,
        candidates: [CleanupCandidate],
        completedScannerIDs: Set<String>,
        failures: [ScannerFailure]
    ) {
        self.id = id
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.candidates = candidates
        self.completedScannerIDs = completedScannerIDs
        self.failures = failures
    }
}
