import Foundation

public protocol ScanFileSystem: Sendable {
    func inspect(_ url: URL) async throws -> ScanEntry?
    func inspectShallow(_ url: URL) async throws -> ScanEntry?
    func children(of url: URL) async throws -> [URL]
}

public extension ScanFileSystem {
    func inspectShallow(_ url: URL) async throws -> ScanEntry? {
        try await inspect(url)
    }
}

public struct ScanEntry: Sendable {
    public let fingerprint: FileFingerprint
    public let logicalBytes: Int64
    public let allocatedBytes: Int64
    public let modificationDate: Date?

    public init(
        fingerprint: FileFingerprint,
        logicalBytes: Int64,
        allocatedBytes: Int64,
        modificationDate: Date?
    ) {
        self.fingerprint = fingerprint
        self.logicalBytes = logicalBytes
        self.allocatedBytes = allocatedBytes
        self.modificationDate = modificationDate
    }
}

public struct ScanContext: Sendable {
    public let fileSystem: any ScanFileSystem
    public let now: Date

    public init(fileSystem: any ScanFileSystem, now: Date) {
        self.fileSystem = fileSystem
        self.now = now
    }
}

public struct ScannerResult: Sendable {
    public let scannerID: String
    public let candidates: [CleanupCandidate]
    public let failure: ScannerFailure?

    public init(
        scannerID: String,
        candidates: [CleanupCandidate],
        failure: ScannerFailure?
    ) {
        self.scannerID = scannerID
        self.candidates = candidates
        self.failure = failure
    }
}

public protocol ResourceScanner: Sendable {
    var id: String { get }
    func scan(context: ScanContext) async -> ScannerResult
}

public struct CleanupRule: Sendable {
    public let id: String
    public let displayName: String
    public let root: URL
    public let relativePaths: [String]
    public let category: ResourceCategory
    public let risk: RiskLevel
    public let action: CleanupAction
    public let minimumAge: TimeInterval?
    public let explanation: String

    public init(
        id: String,
        displayName: String,
        root: URL,
        relativePaths: [String],
        category: ResourceCategory,
        risk: RiskLevel,
        action: CleanupAction,
        minimumAge: TimeInterval?,
        explanation: String
    ) {
        self.id = id
        self.displayName = displayName
        self.root = root
        self.relativePaths = relativePaths
        self.category = category
        self.risk = risk
        self.action = action
        self.minimumAge = minimumAge
        self.explanation = explanation
    }
}
